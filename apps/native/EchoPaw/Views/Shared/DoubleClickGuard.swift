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
/// sample line, starts the microphone or dismisses a safety notice runs its action here, and the guard ignores a click
/// that was not aimed at it:
///
/// - The second click of a double click, in either direction, so a double click is one press.
/// - A third or later click of the same burst, unless the press turns something off. Mashing a control after a
///   mistaken click always ends with it off: muted, hidden, not listening.
/// - Any click made before the last guarded action ran, however old. That click was aimed at what the window showed
///   before the change. When the app stalls, a real double click reaches the app late, so its age alone says nothing.
///
/// Keyboard, VoiceOver, Voice Control and Full Keyboard Access presses act at once: each one is its own choice on a
/// control whose new title was just shown or spoken. VoiceOver and Voice Control leave the last real click as the
/// current event, so a click that an earlier guarded press already saw, or a burst older than the double-click
/// interval, is a leftover and does not hold the press back. Emergency stop never goes through here, so it is never
/// delayed and never needs a second press.
@MainActor
final class DoubleClickGuard {
    /// The guard every control in the app shares, so a click that pressed one control is known to the next.
    static let shared = DoubleClickGuard()

    /// The parts of a mouse event that tell one click from another.
    struct Click: Equatable, Sendable {
        /// The only events that carry a click count. Reading `clickCount` on any other event raises an exception.
        private static let types: Set<NSEvent.EventType> = [
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
        ]

        let type: NSEvent.EventType
        /// When the click happened, on the system uptime clock. Not when the app handled it.
        let timestamp: TimeInterval
        let count: Int

        /// Nil for anything but a mouse click, such as a key press or no event at all.
        init?(_ event: NSEvent?) {
            guard let event, Self.types.contains(event.type) else { return nil }
            type = event.type
            timestamp = event.timestamp
            count = event.clickCount
        }
    }

    private let currentEvent: () -> NSEvent?
    private let now: () -> TimeInterval
    private let doubleClickInterval: () -> TimeInterval
    /// When a guarded action last ran, on the clock of `NSEvent.timestamp`.
    private var lastAction: TimeInterval?
    /// The click the last guarded press saw. One click presses one control, so a later press that sees the same click
    /// came from somewhere else, such as VoiceOver.
    private var lastClick: Click?

    /// The event, the clock and the interval are read at each press, so a change to the system double-click speed
    /// applies at once. Tests pass their own.
    init(currentEvent: @escaping () -> NSEvent? = { NSApp.currentEvent },
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         doubleClickInterval: @escaping () -> TimeInterval = { NSEvent.doubleClickInterval }) {
        self.currentEvent = currentEvent
        self.now = now
        self.doubleClickInterval = doubleClickInterval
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
        return !Self.ignores(click, turnsOff: turnsOff, now: now(), doubleClickInterval: doubleClickInterval(),
                             lastAction: lastAction)
    }

    /// True when `click` was not aimed at the control being pressed. `now` and `lastAction` use the clock of
    /// `NSEvent.timestamp`, the system uptime.
    nonisolated static func ignores(_ click: Click, turnsOff: Bool, now: TimeInterval,
                                    doubleClickInterval: TimeInterval, lastAction: TimeInterval?) -> Bool {
        if let lastAction, click.timestamp < lastAction { return true }
        guard click.count > 1, now - click.timestamp <= doubleClickInterval else { return false }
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
