//
//  VoiceOverAnnouncer.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit

/// Speaks short outcomes to VoiceOver. Every announcement in the app goes through here (design review round 2, B7).
///
/// - `announce` speaks the result of something the streamer just did, such as Code copied.
/// - `update` speaks a state once per change. A state that is set again with the same text, such as a device list
///   refreshed with the same output still missing, is not spoken again. Once a topic clears, its text is spoken again
///   the next time it comes back.
///
/// AppKit asks for announcements on the application element, so they need no window: a stop from the menu bar or the
/// Dock with the workspace closed is still spoken. Reasoned from the AppKit header, not measured: no accessibility
/// probe ran for this change, and whether VoiceOver speaks one while EchoPaw is in the background is unchecked. Words
/// from a Talk turn are never announced, because VoiceOver speech can reach a captured track (design review round 2,
/// C18), and nothing is announced per meter tick.
@MainActor
final class VoiceOverAnnouncer {
    enum Priority: Sendable, Equatable {
        /// Waits for what VoiceOver is saying now.
        case medium
        /// Spoken at once. Only Stopped uses it.
        case high

        var level: NSAccessibilityPriorityLevel { self == .high ? .high : .medium }
    }

    /// A state that is announced once per change.
    enum Topic: Hashable, Sendable {
        case session, output, microphone
        case twitch(TwitchRole)
    }

    typealias Poster = @MainActor (String, Priority) -> Void

    static let shared = VoiceOverAnnouncer()

    private let post: Poster
    /// What each topic last said, or nil once it cleared.
    private var spoken: [Topic: String] = [:]

    /// Tests pass their own poster.
    init(post: @escaping Poster = VoiceOverAnnouncer.postToAssistiveApps) {
        self.post = post
    }

    /// Speaks `text` now.
    func announce(_ text: String, priority: Priority = .medium) {
        post(text, priority)
    }

    /// Speaks `text` when it differs from what `topic` last said. Nil means the topic has nothing to say now, so the
    /// same text is spoken again when it returns.
    func update(_ topic: Topic, to text: String?, priority: Priority = .medium) {
        guard spoken[topic] != text else { return }
        spoken[topic] = text
        if let text { post(text, priority) }
    }

    /// Records what `topic` says now without speaking it, for a state the window already shows at launch.
    func settle(_ topic: Topic, at text: String?) {
        spoken[topic] = text
    }

    /// The AppKit header for `NSAccessibilityAnnouncementRequestedNotification` asks for the application element and a
    /// priority on every announcement (macOS 27.3 SDK, read 2026-12-16).
    static func postToAssistiveApps(_ text: String, priority: Priority) {
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: text,
            .priority: priority.level.rawValue,
        ])
    }
}
