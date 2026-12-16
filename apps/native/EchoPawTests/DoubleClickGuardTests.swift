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

/// The guard that keeps the second click of a double click from resuming, unmuting, showing the mascot window,
/// starting the microphone or dismissing the still-off row. Times are injected: no test sleeps to make a click stale.
@MainActor
@Suite("Double click guard", .serialized)
struct DoubleClickGuardTests {
    private static let interval: TimeInterval = 0.5
    private static let now: TimeInterval = 1_000

    @Test("The second and later clicks of a multi-click count, and a single click does not")
    func repeatClicks() throws {
        for type in [NSEvent.EventType.leftMouseUp, .leftMouseDown, .rightMouseUp, .otherMouseUp] {
            #expect(!isRepeat(try click(type, count: 1, at: Self.now)), "\(type.rawValue) single click")
            #expect(isRepeat(try click(type, count: 2, at: Self.now)), "\(type.rawValue) second click")
            #expect(isRepeat(try click(type, count: 3, at: Self.now)), "\(type.rawValue) third click")
        }
        // Mashing keeps counting up while each click follows the last within the interval, so a fourth click well
        // after the first change still counts.
        #expect(isRepeat(try click(count: 4, at: Self.now)))
    }

    @Test("Keyboard, VoiceOver and leftover events never count as a repeat click")
    func otherPressesAct() throws {
        let space = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                  timestamp: Self.now, windowNumber: 0, context: nil,
                                                  characters: " ", charactersIgnoringModifiers: " ",
                                                  isARepeat: false, keyCode: UInt16(kVK_Space)))
        #expect(!isRepeat(space), "Space on a focused button")
        #expect(!isRepeat(nil), "A press with no event, such as an accessibility press before any click")
        let moved = try #require(NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [],
                                                    timestamp: Self.now, windowNumber: 0, context: nil,
                                                    eventNumber: 0, clickCount: 0, pressure: 0))
        #expect(!isRepeat(moved), "An event with no click count is never read for one")

        // A VoiceOver or Voice Control press leaves the last real click as the current event. Once that click is
        // older than the double-click interval it is a leftover and does not hold the press back.
        #expect(isRepeat(try click(count: 2, at: Self.now - Self.interval)), "Still inside the interval")
        #expect(!isRepeat(try click(count: 2, at: Self.now - Self.interval - 0.01)), "Just past the interval")
        #expect(!isRepeat(try click(count: 2, at: Self.now - 30)), "A double click from long ago")
    }

    @Test("The interval follows the double-click speed set on this Mac")
    func followsSystemInterval() throws {
        let slow = try click(count: 2, at: Self.now - 1.5)
        #expect(!DoubleClickGuard.isRepeatClick(slow, now: Self.now, doubleClickInterval: 0.5))
        #expect(DoubleClickGuard.isRepeatClick(slow, now: Self.now, doubleClickInterval: 2))
    }

    @Test("A guarded action runs on a single click or a key press and never on a repeat click")
    func guardedActionRunsOnce() throws {
        var event: NSEvent?
        var runs = 0
        let press = DoubleClickGuard.guarded({ runs += 1 }, currentEvent: { event }, now: { Self.now },
                                            doubleClickInterval: { Self.interval })

        event = try click(count: 1, at: Self.now)
        press()
        #expect(runs == 1, "The first click acts at once")
        event = try click(count: 2, at: Self.now)
        press()
        #expect(runs == 1, "The second click of the double click is ignored")
        event = try click(count: 3, at: Self.now)
        press()
        #expect(runs == 1, "So is a third")
        event = nil
        press()
        #expect(runs == 2, "An accessibility press acts at once")
        event = try click(count: 1, at: Self.now)
        press()
        #expect(runs == 3, "A later single click acts")
    }

    @Test("A guarded action reads the app's current event when pressed")
    func readsCurrentEvent() throws {
        var runs = 0
        let press = DoubleClickGuard.guarded { runs += 1 }
        let uptime = ProcessInfo.processInfo.systemUptime

        try makeCurrent(click(count: 2, at: uptime))
        press()
        #expect(runs == 0, "A fresh second click from AppKit's event queue is ignored")
        try makeCurrent(click(count: 1, at: uptime))
        press()
        #expect(runs == 1)
    }

    /// The still-off row's Dismiss is a borderless button, which SwiftUI backs with an AppKit control, so a test can
    /// press it with the current event set. SwiftUI draws the row's other buttons itself, and no synthetic event
    /// pressed those in an offscreen window (probe, 2026-12-16), so the UI tests double-click Resume on CI instead.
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
        // Wait for SwiftUI to lay out its AppKit control. Without a microphone the row offers no listening button.
        var controls = [NSControl]()
        for _ in 0..<100 where controls.isEmpty {
            content.layoutSubtreeIfNeeded()
            controls = Self.controls(in: content)
            if controls.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        }
        let dismiss = try #require(controls.count == 1 ? controls.first : nil, "Dismiss is the row's only AppKit control")

        let uptime = ProcessInfo.processInfo.systemUptime
        try makeCurrent(click(count: 2, at: uptime))
        dismiss.performClick(nil)
        #expect(!session.stillOffAfterResume.isEmpty, "The second click of a double click leaves the row")
        try makeCurrent(click(count: 1, at: uptime))
        dismiss.performClick(nil)
        #expect(session.stillOffAfterResume.isEmpty, "A single click dismisses it")
        #expect(session.isMuted && !session.isCaptureVisible, "Dismiss turns nothing back on")
    }

    private func isRepeat(_ event: NSEvent?) -> Bool {
        DoubleClickGuard.isRepeatClick(event, now: Self.now, doubleClickInterval: Self.interval)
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
        try #require(dequeued?.type == event.type && NSApp.currentEvent?.clickCount == event.clickCount)
    }

    private static func controls(in view: NSView) -> [NSControl] {
        (view as? NSControl).map { [$0] } ?? view.subviews.flatMap(controls(in:))
    }
}
