//
//  DoubleClickGuard.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit

/// Keeps a click aimed at one control from pressing the control that takes its place.
///
/// Many controls change under the pointer when pressed: Resume becomes the still-off row or Unmute speech, Mute speech
/// becomes Unmute speech, Show mascot window becomes Hide and back. On 2026-12-16 a double click on Resume on
/// Character, with the inspector shown, also pressed Show mascot window in the still-off row and put the character
/// back in OBS right after an Emergency stop. A control that resumes, unmutes, shows the mascot window, plays the
/// sample line, starts the microphone, shows the Twitch sign-in code or dismisses a safety notice runs its action here,
/// and the guard ignores a click that was not aimed at it:
///
/// - The second click of a double click, in either direction, so a double click is one press.
/// - A third or later click of the same burst, unless the press turns something off. Mashing a control after a
///   mistaken click always ends with it off: muted, hidden, not listening, code masked.
/// - Any click made before the last guarded action ran, however late the app handles it. That click was aimed at what
///   the window showed before the change.
///
/// A repeat click is judged by when the app began handling it, never by when it was made. A busy main thread can hold
/// the second click of a real double click until long after it was made: on 2026-12-16 a standalone probe took up to
/// 2.3 seconds to list the audio inputs, which Microphone then did on the main thread as it opened. The shared guard
/// notes when the app dispatches each mouse down and up, so a live click counts as a repeat however late it arrives.
///
/// Keyboard, VoiceOver, Voice Control and Full Keyboard Access presses act at once: each one is its own choice on a
/// control whose new title was just shown or spoken. VoiceOver and Voice Control leave the last real click as the
/// current event, so a click that an earlier guarded press already saw, or one the app handled more than a
/// double-click interval ago, is a leftover and does not hold the press back. An AppKit control takes its mouse up in
/// its own tracking loop, which no event monitor sees, so for that click the handling time is unknown. Then the guard
/// treats it as live and holds a repeat click back. That can cost a VoiceOver or Voice Control user one extra press,
/// since the guard has seen the leftover click by the next one, while calling it a leftover could turn something on
/// by a click the streamer did not mean. Emergency stop never goes through here, so it is never delayed and never
/// needs a second press.
@MainActor
final class DoubleClickGuard {
    /// The guard every control in the app shares, so a click that pressed one control is known to the next. It
    /// watches clicks from the moment it exists, and the app delegate creates it at launch.
    static let shared: DoubleClickGuard = {
        let shared = DoubleClickGuard()
        shared.watchClicks()
        return shared
    }()

    /// The parts of a mouse event that tell one click from another.
    struct Click: Equatable, Sendable {
        /// The only events that carry a click count. Reading `clickCount` on any other event raises an exception.
        static let types: NSEvent.EventTypeMask = [
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
        ]

        let type: NSEvent.EventType
        /// When the click happened, on the system uptime clock. Not when the app handled it.
        let timestamp: TimeInterval
        let count: Int

        /// Nil for anything but a mouse click, such as a key press or no event at all.
        init?(_ event: NSEvent?) {
            guard let event, Self.types.contains(NSEvent.EventTypeMask(type: event.type)) else { return nil }
            type = event.type
            timestamp = event.timestamp
            count = event.clickCount
        }
    }

    /// How many handled clicks the guard remembers. The current event is almost always the last one, and a few more
    /// cover a mouse down and up that arrive together.
    private static let handledLimit = 8

    private let currentEvent: () -> NSEvent?
    private let now: () -> TimeInterval
    private let doubleClickInterval: () -> TimeInterval
    /// When a guarded action last ran, on the clock of `NSEvent.timestamp`.
    private var lastAction: TimeInterval?
    /// The click the last guarded press saw. One click presses one control, so a later press that sees the same click
    /// came from somewhere else, such as VoiceOver.
    private var lastClick: Click?
    /// The latest clicks the app dispatched, each with the time it began handling it.
    private var handled: [(click: Click, at: TimeInterval)] = []

    /// The event, the clock and the interval are read at each press, so a change to the system double-click speed
    /// applies at once. Tests pass their own.
    init(currentEvent: @escaping () -> NSEvent? = { NSApp.currentEvent },
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         doubleClickInterval: @escaping () -> TimeInterval = { NSEvent.doubleClickInterval }) {
        self.currentEvent = currentEvent
        self.now = now
        self.doubleClickInterval = doubleClickInterval
    }

    /// Notes that the app began handling `event` now. The shared guard's event monitor calls this for each mouse down
    /// and up before the app dispatches it. Tests call it to say when a click reached the app.
    func noteHandled(_ event: NSEvent) {
        guard let click = Click(event) else { return }
        handled.append((click, now()))
        if handled.count > Self.handledLimit { handled.removeFirst() }
    }

    /// Notes every click the app dispatches from now on. Local monitors run on the main thread just before
    /// `NSApplication.sendEvent(_:)`, and never for an event that a control's own tracking loop takes (AppKit header,
    /// and a standalone probe on macOS 27.0.1, 2026-12-16). Returns the monitor so a test can remove it.
    @discardableResult
    func watchClicks() -> Any? {
        NSEvent.addLocalMonitorForEvents(matching: Click.types) { [weak self] event in
            self?.noteHandled(event)
            return event
        }
    }

    /// Runs `action` unless the press is a click that was not aimed at the control. `turnsOff` is true when this press
    /// would turn something off, such as Mute speech or Hide mascot window, so mashing can still reach it.
    func run(turnsOff: Bool = false, _ action: () -> Void) {
        guard allows(turnsOff: turnsOff) else { return }
        action()
        lastAction = now()
    }

    private func allows(turnsOff: Bool) -> Bool {
        guard let click = Click(currentEvent()) else { return true }
        defer { lastClick = click }
        if click == lastClick { return true }
        let handledAt = handled.last { $0.click == click }?.at
        return !Self.ignores(click, turnsOff: turnsOff, now: now(), handledAt: handledAt,
                             doubleClickInterval: doubleClickInterval(), lastAction: lastAction)
    }

    /// True when `click` was not aimed at the control being pressed. `handledAt` is when the app began handling the
    /// click, or nil when that is unknown. `now`, `handledAt` and `lastAction` use the clock of `NSEvent.timestamp`,
    /// the system uptime.
    nonisolated static func ignores(_ click: Click, turnsOff: Bool, now: TimeInterval, handledAt: TimeInterval?,
                                    doubleClickInterval: TimeInterval, lastAction: TimeInterval?) -> Bool {
        // A click presses a control while the app handles it, so one handled more than an interval ago is a leftover
        // current event, and this press came from elsewhere. With no handling time the click counts as live.
        if let handledAt, now - handledAt > doubleClickInterval { return false }
        if let lastAction, click.timestamp < lastAction { return true }
        guard click.count > 1 else { return false }
        return click.count == 2 || !turnsOff
    }

    /// A button action that runs `action` through the shared guard. `turnsOff` is read at the press, so it matches
    /// what the press will do even before the title redraws.
    static func guarded(turnsOff: @autoclosure @escaping () -> Bool = false, _ action: @escaping () -> Void)
        -> () -> Void {
        { shared.run(turnsOff: turnsOff(), action) }
    }

    /// A menu command action that ignores a held key. On 2026-12-16 a standalone AppKit probe saw NSMenu run a
    /// shortcut's item once for the key press and once more for each key repeat, so a held Shift-Command-M would mute
    /// and unmute until the key came up. The SwiftUI menu was not measured. The toggling commands use this, so how long
    /// a key is held never decides the result. Emergency Stop does not need it: stopping twice is stopping once.
    static func ignoringKeyRepeat(_ action: @escaping () -> Void,
                                  currentEvent: @escaping () -> NSEvent? = { NSApp.currentEvent }) -> () -> Void {
        {
            if let event = currentEvent(), event.type == .keyDown, event.isARepeat { return }
            action()
        }
    }
}
