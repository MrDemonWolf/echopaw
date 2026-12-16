//
//  DoubleClickGuardTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing
@testable import EchoPaw

/// The guard that keeps a click aimed at one control from resuming, unmuting, showing the mascot window, starting the
/// microphone or dismissing the still-off row through the control that takes its place. Times are injected: no test
/// sleeps to make a click stale or to stall the app.
@MainActor
@Suite("Double click guard", .serialized)
struct DoubleClickGuardTests {
    private static let interval: TimeInterval = 0.5
    private static let now: TimeInterval = 1_000

    @Test("The second click is ignored either way, and later clicks only when they would turn something on")
    func repeatClicks() throws {
        for type in [NSEvent.EventType.leftMouseUp, .leftMouseDown, .rightMouseUp, .otherMouseUp] {
            for turnsOff in [false, true] {
                let label = "\(type.rawValue), turns off: \(turnsOff)"
                #expect(!ignores(try click(type, count: 1, at: Self.now), turnsOff: turnsOff), "\(label), single")
                #expect(ignores(try click(type, count: 2, at: Self.now), turnsOff: turnsOff), "\(label), second")
                // Mashing keeps counting up while each click follows the last within the interval, so a third or
                // fourth click can come well after the first change. It may still turn something off.
                #expect(ignores(try click(type, count: 3, at: Self.now), turnsOff: turnsOff) == !turnsOff,
                        "\(label), third")
                #expect(ignores(try click(type, count: 4, at: Self.now), turnsOff: turnsOff) == !turnsOff,
                        "\(label), fourth")
            }
        }
    }

    @Test("Keyboard, VoiceOver and leftover events never count as a repeat click")
    func otherPressesAct() throws {
        let space = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                  timestamp: Self.now, windowNumber: 0, context: nil,
                                                  characters: " ", charactersIgnoringModifiers: " ",
                                                  isARepeat: false, keyCode: UInt16(kVK_Space)))
        #expect(DoubleClickGuard.Click(space) == nil, "Space on a focused button")
        #expect(DoubleClickGuard.Click(nil) == nil, "A press with no event, such as an accessibility press")
        let moved = try #require(NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [],
                                                    timestamp: Self.now, windowNumber: 0, context: nil,
                                                    eventNumber: 0, clickCount: 0, pressure: 0))
        #expect(DoubleClickGuard.Click(moved) == nil, "An event with no click count is never read for one")

        // A VoiceOver or Voice Control press leaves the last real click as the current event. Once that click is
        // older than the double-click interval it is a leftover and does not hold the press back.
        #expect(ignores(try click(count: 2, at: Self.now - Self.interval)), "Still inside the interval")
        #expect(!ignores(try click(count: 2, at: Self.now - Self.interval - 0.01)), "Just past the interval")
        #expect(!ignores(try click(count: 3, at: Self.now - 30)), "A burst from long ago")
    }

    @Test("The interval follows the double-click speed set on this Mac")
    func followsSystemInterval() throws {
        let slow = try #require(DoubleClickGuard.Click(try click(count: 2, at: Self.now - 1.5)))
        #expect(!DoubleClickGuard.ignores(slow, turnsOff: false, now: Self.now, doubleClickInterval: 0.5,
                                          lastAction: nil))
        #expect(DoubleClickGuard.ignores(slow, turnsOff: false, now: Self.now, doubleClickInterval: 2,
                                         lastAction: nil))
    }

    @Test("A guarded action runs on a single click or a key press and never on the second click")
    func guardedActionRunsOnce() throws {
        let clock = TestClock()
        let clickGuard = clock.makeGuard()
        var runs = 0

        clock.event = try click(count: 1, at: clock.now)
        clickGuard.run { runs += 1 }
        #expect(runs == 1, "The first click acts at once")
        clock.advance(0.2)
        clock.event = try click(count: 2, at: clock.now)
        clickGuard.run { runs += 1 }
        #expect(runs == 1, "The second click of the double click is ignored")
        clock.advance(0.2)
        clock.event = try click(count: 3, at: clock.now)
        clickGuard.run { runs += 1 }
        #expect(runs == 1, "So is a third that would turn something on")
        clock.event = nil
        clickGuard.run { runs += 1 }
        #expect(runs == 2, "An accessibility press acts at once")
        clock.advance(1)
        clock.event = try click(count: 1, at: clock.now)
        clickGuard.run { runs += 1 }
        #expect(runs == 3, "A later single click acts")
    }

    /// The mistaken first click turns the control on: Unmute speech, Show mascot window or Start listening. Every fast
    /// click after it lands on the same spot, now Mute, Hide or Stop, then on the turn-on title again, and so on.
    @Test("Mashing a control after a mistaken click always ends with it off", arguments: 3...8)
    func mashingEndsOff(clicks: Int) throws {
        let clock = TestClock()
        let clickGuard = clock.makeGuard()
        var isOn = false
        for count in 1...clicks {
            clock.event = try click(count: count, at: clock.now)
            clickGuard.run(turnsOff: isOn) { isOn.toggle() }
            clock.advance(0.3)
        }
        #expect(!isOn, "\(clicks) fast clicks leave it off")
    }

    @Test("Mashing Mute speech after a mistaken Unmute speech leaves speech muted", arguments: 3...6)
    func mashingMutes(clicks: Int) throws {
        let preferences = try TestPreferences()
        defer { preferences.remove() }
        let session = PreviewSession(preferences: preferences.defaults,
                                     characterStorage: preferences.folder.appending(path: "Characters"))
        session.toggleMute()
        try #require(session.isMuted)

        let clock = TestClock()
        let clickGuard = clock.makeGuard()
        for count in 1...clicks {
            clock.event = try click(count: count, at: clock.now)
            clickGuard.run(turnsOff: !session.isMuted, session.toggleMute)
            clock.advance(0.3)
        }
        #expect(session.isMuted)
    }

    /// The main thread was busy for longer than the double-click interval, so both clicks of a double click on Resume
    /// waited in the queue. The second one is old by the time it is handled, which once made it look like a leftover.
    @Test("A double click that waited out a stall acts once")
    func queuedDoubleClick() throws {
        let clock = TestClock()
        let clickGuard = clock.makeGuard()
        var resumes = 0
        var shows = 0
        let first = try click(count: 1, at: clock.now)
        let second = try click(count: 2, at: clock.now + 0.2)

        clock.advance(0.7)
        clock.event = first
        clickGuard.run { resumes += 1 }
        clock.advance(0.01)
        clock.event = second
        clickGuard.run { shows += 1 }
        #expect(resumes == 1)
        #expect(shows == 0, "The second click was made before Resume ran, so it was aimed at Resume")
    }

    @Test("A second single click made during a stall does not press what the first one put there")
    func queuedSecondSingleClick() throws {
        let clock = TestClock()
        let clickGuard = clock.makeGuard()
        var runs = 0
        let first = try click(count: 1, at: clock.now)
        // Past the double-click interval, so AppKit counts it as a new single click.
        let second = try click(count: 1, at: clock.now + 0.8)

        clock.advance(1)
        clock.event = first
        clickGuard.run { runs += 1 }
        clock.advance(0.01)
        clock.event = second
        clickGuard.run { runs += 1 }
        #expect(runs == 1, "The second click was made while the window still showed the old control")

        clock.advance(0.6)
        clock.event = try click(count: 1, at: clock.now)
        clickGuard.run { runs += 1 }
        #expect(runs == 2, "A click made after the change acts")
        // VoiceOver then presses with that click still current. The click already pressed a control, so this press
        // came from somewhere else and acts at once.
        clock.advance(0.1)
        clickGuard.run { runs += 1 }
        #expect(runs == 3)
    }

    @Test("An accessibility press acts even when the leftover click was one the guard ignored")
    func leftoverIgnoredClick() throws {
        let clock = TestClock()
        let clickGuard = clock.makeGuard()
        var runs = 0
        let first = try click(count: 1, at: clock.now)
        let second = try click(count: 2, at: clock.now + 0.2)
        clock.advance(0.7)
        clock.event = first
        clickGuard.run { runs += 1 }
        clock.event = second
        clickGuard.run { runs += 1 }
        try #require(runs == 1)

        // No event came after the ignored click, so a Voice Control press sees it again.
        clock.advance(5)
        clickGuard.run { runs += 1 }
        #expect(runs == 2)
    }

    @Test("Hold to Talk never starts a turn on a repeat click, and a release always ends the turn")
    func holdToTalk() throws {
        let clock = TestClock()
        let clickGuard = clock.makeGuard()
        var turn: UUID?
        var begun = 0
        var ended = [UUID]()
        let begin = { () -> UUID? in
            begun += 1
            return UUID()
        }

        // The second click of a double click on Try Talk… lands on Hold to Talk once Microphone opens.
        clock.event = try click(.leftMouseDown, count: 2, at: clock.now)
        MicrophonePreferences.holdChanged(true, turn: &turn, clickGuard: clickGuard, begin: begin) { ended.append($0) }
        #expect(begun == 0 && turn == nil, "A repeat click starts no turn")
        clock.event = try click(.leftMouseUp, count: 2, at: clock.now + 0.05)
        MicrophonePreferences.holdChanged(false, turn: &turn, clickGuard: clickGuard, begin: begin) { ended.append($0) }
        #expect(ended.isEmpty)

        clock.advance(1)
        clock.event = try click(.leftMouseDown, count: 1, at: clock.now)
        MicrophonePreferences.holdChanged(true, turn: &turn, clickGuard: clickGuard, begin: begin) { ended.append($0) }
        let held = try #require(turn, "A deliberate press starts a turn")
        #expect(begun == 1)
        // A release that AppKit counts as part of a burst still ends the turn.
        clock.event = try click(.leftMouseUp, count: 3, at: clock.now + 0.4)
        MicrophonePreferences.holdChanged(false, turn: &turn, clickGuard: clickGuard, begin: begin) { ended.append($0) }
        #expect(ended == [held])
        #expect(turn == nil)
    }

    @Test("A guarded action reads the app's current event when pressed")
    func readsCurrentEvent() throws {
        var runs = 0
        let clickGuard = DoubleClickGuard()
        let uptime = ProcessInfo.processInfo.systemUptime

        try makeCurrent(click(count: 2, at: uptime))
        clickGuard.run { runs += 1 }
        #expect(runs == 0, "A fresh second click from AppKit's event queue is ignored")
        try makeCurrent(click(count: 1, at: ProcessInfo.processInfo.systemUptime))
        clickGuard.run { runs += 1 }
        #expect(runs == 1)
    }

    @Test("A held menu shortcut toggles once, however long the key is held")
    func heldShortcutTogglesOnce() throws {
        var toggles = 0
        let target = MenuTarget(DoubleClickGuard.ignoringKeyRepeat { toggles += 1 })
        let menu = NSMenu()
        let item = NSMenuItem(title: "Mute Speech", action: #selector(MenuTarget.fire), keyEquivalent: "m")
        item.keyEquivalentModifierMask = [.command, .shift]
        item.target = target
        menu.addItem(item)

        // One key press, then five repeats, as AppKit sends them while the chord is held.
        for isARepeat in [false, true, true, true, true, true] {
            let press = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil, characters: "m",
                charactersIgnoringModifiers: "m", isARepeat: isARepeat, keyCode: UInt16(kVK_ANSI_M)
            ))
            try makeCurrent(press)
            #expect(menu.performKeyEquivalent(with: press), "The menu handles every press, repeat or not")
        }
        #expect(toggles == 1)

        // A fresh press is a new choice.
        let again = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.command, .shift],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil, characters: "m",
            charactersIgnoringModifiers: "m", isARepeat: false, keyCode: UInt16(kVK_ANSI_M)
        ))
        try makeCurrent(again)
        #expect(menu.performKeyEquivalent(with: again))
        #expect(toggles == 2)
    }

    /// The still-off row's Dismiss is a borderless button, which SwiftUI backed with an AppKit control on macOS
    /// 27.0.1, so a test can press it with the current event set. SwiftUI draws the row's other buttons itself there,
    /// and no synthetic event pressed those in an offscreen window (probe, 2026-12-16). The hosted runner is on
    /// macOS 26, where the bordered buttons may be AppKit controls too, so Dismiss is picked by its place, not by count.
    @Test("A double click that lands on the still-off row's Dismiss leaves the row")
    func dismissIgnoresSecondClick() async throws {
        let preferences = try TestPreferences()
        defer { preferences.remove() }
        preferences.defaults.set(true, forKey: "useSampleCharacter")
        let session = PreviewSession(preferences: preferences.defaults,
                                     characterStorage: preferences.folder.appending(path: "Characters"))
        session.emergencyStop()
        session.resume()
        try #require(!session.stillOffAfterResume.isEmpty)

        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 640, height: 240), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.close()
        }
        window.contentView = NSHostingView(rootView: StillOffRow(session: session)
            .defaultAppStorage(preferences.defaults)
            .frame(width: 640))
        let content = try #require(window.contentView)
        // Wait for SwiftUI to lay out its AppKit controls. Without a microphone the row offers no listening button.
        var controls = [NSControl]()
        for _ in 0..<100 where controls.isEmpty {
            content.layoutSubtreeIfNeeded()
            controls = Self.controls(in: content)
            if controls.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        }
        guard let dismiss = Self.dismiss(among: controls, in: content) else {
            withKnownIssue("SwiftUI drew Dismiss itself on this macOS, so no AppKit control can be pressed") {
                Issue.record("No AppKit control at the row's trailing top")
            }
            return
        }

        let uptime = ProcessInfo.processInfo.systemUptime
        try makeCurrent(click(count: 2, at: uptime))
        dismiss.performClick(nil)
        #expect(!session.stillOffAfterResume.isEmpty, "The second click of a double click leaves the row")
        try makeCurrent(click(count: 1, at: ProcessInfo.processInfo.systemUptime))
        dismiss.performClick(nil)
        #expect(session.stillOffAfterResume.isEmpty, "A single click dismisses it")
        #expect(session.isMuted && !session.isCaptureVisible, "Dismiss turns nothing back on")
    }

    private func ignores(_ event: NSEvent, turnsOff: Bool = false) -> Bool {
        guard let click = DoubleClickGuard.Click(event) else { return false }
        return DoubleClickGuard.ignores(click, turnsOff: turnsOff, now: Self.now, doubleClickInterval: Self.interval,
                                        lastAction: nil)
    }

    private func click(_ type: NSEvent.EventType = .leftMouseUp, count: Int, at timestamp: TimeInterval) throws
        -> NSEvent {
        try #require(NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: [], timestamp: timestamp,
                                        windowNumber: 0, context: nil, eventNumber: 0, clickCount: count,
                                        pressure: 0))
    }

    /// Puts `event` through AppKit's queue, so `NSApp.currentEvent` holds it as it would during a real click.
    private func makeCurrent(_ event: NSEvent) throws {
        NSApp.postEvent(event, atStart: true)
        let dequeued = NSApp.nextEvent(matching: .any, until: .distantPast, inMode: .default, dequeue: true)
        // The queue can round an event time in its last digits: 6e-11 seconds off in a probe on 2026-12-16.
        let current = try #require(NSApp.currentEvent)
        try #require(dequeued?.type == event.type && abs(current.timestamp - event.timestamp) < 0.001)
    }

    private static func controls(in view: NSView) -> [NSControl] {
        (view as? NSControl).map { [$0] } ?? view.subviews.flatMap(controls(in:))
    }

    /// Dismiss sits alone at the trailing end of the heading line. Every part's button is on a line below it, so the
    /// control that reaches furthest to the trailing side, among those on the top line, is Dismiss.
    private static func dismiss(among controls: [NSControl], in content: NSView) -> NSControl? {
        let frames = controls.map { content.convert($0.bounds, from: $0) }
        let top: (CGRect) -> CGFloat = { content.isFlipped ? $0.minY : content.bounds.height - $0.maxY }
        guard let highest = frames.map(top).min() else { return nil }
        return zip(controls, frames)
            .filter { top($0.1) < highest + 8 }
            .max { $0.1.maxX < $1.1.maxX }?.0
    }
}

/// A test clock and current event for a guard of its own, so no test touches the guard the app's buttons share.
@MainActor
private final class TestClock {
    var now: TimeInterval = 1_000
    var event: NSEvent?

    func advance(_ seconds: TimeInterval) { now += seconds }

    func makeGuard() -> DoubleClickGuard {
        DoubleClickGuard(currentEvent: { [unowned self] in event }, now: { [unowned self] in now },
                         doubleClickInterval: { 0.5 })
    }
}

/// An NSMenuItem target that runs a closure, as SwiftUI's menu commands do.
@MainActor
private final class MenuTarget: NSObject {
    private let action: () -> Void

    init(_ action: @escaping () -> Void) { self.action = action }

    @objc func fire() { action() }
}
