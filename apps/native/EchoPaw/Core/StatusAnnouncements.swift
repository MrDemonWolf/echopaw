//
//  StatusAnnouncements.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Observation

/// Tells VoiceOver when the session changes, for as long as EchoPaw runs, so the outcome is heard with the workspace
/// window closed too (design review round 2, B7): Stop and Resume, a lost output, a microphone message that blocks,
/// and a Twitch account that connects or needs attention. Each is spoken once per change through `VoiceOverAnnouncer`.
/// What the window already shows at launch is not spoken. Before, Stop and Resume were announced from the workspace
/// view, so with that window closed they were silent. That is reasoned from the view's lifetime, not measured.
///
/// It reads no input level and no Talk words, so nothing is spoken per meter tick and no transcript reaches VoiceOver.
/// It never changes the session: Emergency stop runs first and is never delayed by an announcement.
@MainActor
final class StatusAnnouncements {
    /// What the announcements read, in one value.
    struct Status: Equatable {
        var isStopped = false
        var outputError: String?
        /// The text of a microphone message that blocks. Notes are not announced.
        var microphoneBlocker: String?
        var twitch: [TwitchRole: TwitchConnectionState] = [:]
    }

    static let stopped = "Stopped. Resume when you are ready."

    static func twitchConnected(_ role: TwitchRole, login: String) -> String {
        "Twitch \(role.rawValue) account connected as \(login)."
    }

    static func twitchNeedsAttention(_ role: TwitchRole, _ message: String) -> String {
        "Twitch \(role.rawValue) account needs attention. \(message)"
    }

    /// What a settled Twitch state says. Not connected and a sign-in in progress say nothing and clear the topic, so a
    /// new sign-in that fails the same way is heard again.
    static func twitchAnnouncement(_ state: TwitchConnectionState, role: TwitchRole) -> String? {
        switch state {
        case .connected(let login): twitchConnected(role, login: login)
        case .problem(let message): twitchNeedsAttention(role, message)
        case .disconnected, .checking, .requestingCode, .waiting: nil
        }
    }

    private let announcer: VoiceOverAnnouncer
    private let read: @MainActor () -> Status
    private let resumed: @MainActor () -> String
    private var last = Status()
    /// Roles whose state has settled since launch. The first settled state is what the Twitch page shows when the
    /// saved account is restored, so it is recorded and not spoken.
    private var settledRoles = Set<TwitchRole>()

    /// `read` gathers the status and is observed. `resumed` names what Resume left off, read only after a Resume.
    init(announcer: VoiceOverAnnouncer = .shared, read: @escaping @MainActor () -> Status,
         resumed: @escaping @MainActor () -> String) {
        self.announcer = announcer
        self.read = read
        self.resumed = resumed
        let now = track()
        announcer.settle(.output, at: now.outputError)
        announcer.settle(.microphone, at: now.microphoneBlocker)
        last.isStopped = now.isStopped
        announceChanges(to: now)
    }

    /// The app's own models. The Resume announcement names the parts still off, as the still-off row lists them.
    convenience init(session: PreviewSession, mic: LocalMicrophone, twitch: TwitchConnections,
                     preferences: UserDefaults, announcer: VoiceOverAnnouncer = .shared) {
        self.init(announcer: announcer, read: {
            Status(isStopped: session.isStopped,
                   outputError: session.audio.lastError,
                   microphoneBlocker: mic.message.flatMap { $0.isNote ? nil : $0.text },
                   twitch: Dictionary(uniqueKeysWithValues: TwitchRole.allCases.map { ($0, twitch.state(for: $0)) }))
        }, resumed: {
            let followsVoice = preferences.object(forKey: LocalMicrophone.Keys.followsVoice) as? Bool ?? true
            return StillOffRow.announcement(for: StillOffRow.parts(session: session, mic: mic, followsVoice: followsVoice))
        })
    }

    /// Reads the status and asks to hear about its next change. Observation reports a change before the value is set,
    /// so the next read waits for the main actor's next turn.
    private func track() -> Status {
        withObservationTracking {
            read()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.refresh() }
        }
    }

    private func refresh() {
        announceChanges(to: track())
    }

    /// Speaks what changed since the last status. Tests call this directly.
    func announceChanges(to next: Status) {
        defer { last = next }
        if next.isStopped != last.isStopped {
            announcer.update(.session, to: next.isStopped ? Self.stopped : resumed(),
                             priority: next.isStopped ? .high : .medium)
        }
        announcer.update(.output, to: next.outputError)
        announcer.update(.microphone, to: next.microphoneBlocker)
        for role in TwitchRole.allCases {
            let state = next.twitch[role] ?? .checking
            // A running check keeps what was said, so the hourly check of a connected account is silent.
            guard state != .checking else { continue }
            let text = Self.twitchAnnouncement(state, role: role)
            if settledRoles.insert(role).inserted {
                announcer.settle(.twitch(role), at: text)
            } else {
                announcer.update(.twitch(role), to: text)
            }
        }
    }
}
