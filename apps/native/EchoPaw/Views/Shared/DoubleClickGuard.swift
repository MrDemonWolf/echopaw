//
//  DoubleClickGuard.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit

/// Keeps the second click of a double click from pressing a control that turns something back on.
///
/// Many controls change under the pointer when pressed: Resume becomes the still-off row or Unmute speech, Mute speech
/// becomes Unmute speech, Show mascot window becomes Hide and back. On 2026-12-16 a double click on Resume on
/// Character, with the inspector shown, also pressed Show mascot window in the still-off row and put the character
/// back in OBS right after an Emergency stop. A control that resumes, unmutes, shows the mascot window, starts the
/// microphone or dismisses a safety notice wraps its action here, so it acts on the first click of a double click
/// and ignores the clicks after it.
///
/// It reads the click count AppKit gives the event, so it holds whatever the first click was on: the old control, a
/// menu item that closed above the window, or a page that changed. A deliberate single click acts at once. Keyboard,
/// VoiceOver, Voice Control and Full Keyboard Access presses carry no click count, so they act at once too: each of
/// those presses is its own choice on a control whose new title was just shown or spoken, not a pointer habit.
/// Emergency stop never goes through here, so it is never delayed and never needs a second press.
enum DoubleClickGuard {
    /// The only events that carry a click count. Reading `clickCount` on any other event raises an exception.
    private static let clickTypes: Set<NSEvent.EventType> = [
        .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
    ]

    /// True when `event` is the second or a later click of a multi-click that just happened. An event older than the
    /// double-click interval is a leftover, such as the last real click before a VoiceOver press, and does not count.
    /// `now` uses the clock of `NSEvent.timestamp`, the system uptime.
    static func isRepeatClick(_ event: NSEvent?, now: TimeInterval, doubleClickInterval: TimeInterval) -> Bool {
        guard let event, clickTypes.contains(event.type), event.clickCount > 1 else { return false }
        return now - event.timestamp <= doubleClickInterval
    }

    /// `action`, run only when the press is not the second or a later click of a double click. The event, the clock
    /// and the interval are read at press time, so a change to the system double-click speed applies at once.
    @MainActor
    static func guarded(_ action: @escaping () -> Void,
                        currentEvent: @escaping () -> NSEvent? = { NSApp.currentEvent },
                        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                        doubleClickInterval: @escaping () -> TimeInterval = { NSEvent.doubleClickInterval })
        -> () -> Void {
        {
            guard !isRepeatClick(currentEvent(), now: now(), doubleClickInterval: doubleClickInterval()) else { return }
            action()
        }
    }
}
