//
//  AnnouncementTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

/// VoiceOver hears each outcome once per change, never per tick and never a Talk transcript (design review round 2, B7
/// and C18). These tests record what would be posted instead of posting it.
@MainActor
struct AnnouncementTests {
    @Test("A state is spoken once per change, and again once it clears and comes back")
    func oncePerChange() {
        let log = SpokenLog()
        let announcer = log.announcer
        announcer.update(.output, to: "Synthetic Speakers is not connected.")
        announcer.update(.output, to: "Synthetic Speakers is not connected.")
        #expect(log.texts == ["Synthetic Speakers is not connected."])

        announcer.update(.output, to: "Playback was interrupted.")
        announcer.update(.output, to: nil)
        announcer.update(.output, to: nil)
        #expect(log.texts.count == 2, "Clearing a topic says nothing")
        announcer.update(.output, to: "Playback was interrupted.")
        #expect(log.texts.count == 3, "The same text is spoken again after the topic cleared")

        // Each topic keeps its own last text.
        announcer.update(.microphone, to: "Playback was interrupted.")
        announcer.update(.twitch(.bot), to: "Synthetic bot text.")
        announcer.update(.twitch(.broadcaster), to: "Synthetic bot text.")
        #expect(log.texts.count == 6)
    }

    @Test("A settled state is recorded without being spoken")
    func settleIsSilent() {
        let log = SpokenLog()
        log.announcer.settle(.microphone, at: "Synthetic blocker.")
        log.announcer.update(.microphone, to: "Synthetic blocker.")
        #expect(log.spoken.isEmpty)
        log.announcer.update(.microphone, to: "Another synthetic blocker.")
        #expect(log.texts == ["Another synthetic blocker."])
    }

    @Test("A press result is spoken every time, with its priority")
    func announceAlwaysSpeaks() {
        let log = SpokenLog()
        log.announcer.announce("Code copied")
        log.announcer.announce("Code copied")
        log.announcer.update(.session, to: StatusAnnouncements.stopped, priority: .high)
        #expect(log.spoken == [Spoken("Code copied"), Spoken("Code copied"),
                               Spoken(StatusAnnouncements.stopped, .high)])
    }

    @Test("Stop is spoken at once and Resume after it, each once")
    func stopAndResume() {
        let log = SpokenLog()
        let box = StatusBox()
        let watcher = StatusAnnouncements(announcer: log.announcer, read: { box.status }, resumed: { "Resumed." })
        #expect(log.spoken.isEmpty, "Launch says nothing")

        box.status.isStopped = true
        watcher.announceChanges(to: box.status)
        watcher.announceChanges(to: box.status)
        box.status.isStopped = false
        watcher.announceChanges(to: box.status)
        box.status.isStopped = true
        watcher.announceChanges(to: box.status)
        #expect(log.spoken == [Spoken(StatusAnnouncements.stopped, .high), Spoken("Resumed."),
                               Spoken(StatusAnnouncements.stopped, .high)])
    }

    @Test("A lost output and a microphone blocker already showing at launch are not spoken, later ones are")
    func outputAndMicrophone() {
        let log = SpokenLog()
        let box = StatusBox()
        box.status.outputError = "Synthetic Speakers is not connected."
        let watcher = StatusAnnouncements(announcer: log.announcer, read: { box.status }, resumed: { "Resumed." })
        watcher.announceChanges(to: box.status)
        #expect(log.spoken.isEmpty)

        box.status.outputError = nil
        watcher.announceChanges(to: box.status)
        box.status.outputError = "Synthetic Speakers is not connected."
        // A device list refreshed with the same output still missing sets the same error again.
        watcher.announceChanges(to: box.status)
        watcher.announceChanges(to: box.status)
        box.status.microphoneBlocker = "Turn on EchoPaw under Microphone in Privacy & Security."
        watcher.announceChanges(to: box.status)
        #expect(log.texts == ["Synthetic Speakers is not connected.",
                              "Turn on EchoPaw under Microphone in Privacy & Security."])
    }

    @Test("Twitch is spoken when an account connects or needs attention, not for its launch state or a recheck")
    func twitchOutcomes() {
        let log = SpokenLog()
        let box = StatusBox()
        let watcher = StatusAnnouncements(announcer: log.announcer, read: { box.status }, resumed: { "Resumed." })
        func move(_ role: TwitchRole, _ states: TwitchConnectionState...) {
            for state in states {
                box.status.twitch[role] = state
                watcher.announceChanges(to: box.status)
            }
        }
        let service = TwitchAuthError.service.rawValue
        let expired = TwitchAuthError.expired.rawValue
        let waiting = TwitchConnectionState.waiting(code: "TESTCODE", url: URL(filePath: "/"), expiresAt: .now)

        // The saved account restored at launch, then the hourly check.
        move(.broadcaster, .checking, .connected(login: "synthetic_streamer"), .checking,
             .connected(login: "synthetic_streamer"))
        #expect(log.spoken.isEmpty)
        // A check that fails, the automatic retries that fail the same way, then one that works.
        move(.broadcaster, .checking, .problem(service), .checking, .problem(service), .checking,
             .connected(login: "synthetic_streamer"))
        // A new bot sign-in that expires, a second one that expires the same way, then one that works.
        move(.bot, .disconnected, .requestingCode, waiting, .problem(expired), .requestingCode, waiting,
             .problem(expired), .requestingCode, waiting, .checking, .connected(login: "synthetic_bot"))
        #expect(log.texts == [
            StatusAnnouncements.twitchNeedsAttention(.broadcaster, service),
            StatusAnnouncements.twitchConnected(.broadcaster, login: "synthetic_streamer"),
            StatusAnnouncements.twitchNeedsAttention(.bot, expired),
            StatusAnnouncements.twitchNeedsAttention(.bot, expired),
            StatusAnnouncements.twitchConnected(.bot, login: "synthetic_bot"),
        ])
        #expect(log.spoken.allSatisfy { $0.priority == .medium })
    }

    /// The app's own models, watched by observation, with no window open anywhere.
    @Test("Stop and Resume are spoken from the session itself, with no window")
    func observesTheSession() async throws {
        let models = try Models()
        defer { models.remove() }
        let log = SpokenLog()
        let watcher = StatusAnnouncements(session: models.session, mic: models.mic, twitch: models.twitch,
                                          preferences: models.preferences.defaults, announcer: log.announcer)
        defer { withExtendedLifetime(watcher) {} }

        models.session.emergencyStop()
        try await waitUntil { log.spoken.count == 1 }
        #expect(log.spoken == [Spoken(StatusAnnouncements.stopped, .high)])

        models.session.resume()
        try await waitUntil { log.spoken.count == 2 }
        let parts = StillOffRow.parts(session: models.session, mic: models.mic, followsVoice: true)
        #expect(log.spoken.last == Spoken(StillOffRow.announcement(for: parts)))
        #expect(log.texts.last?.hasPrefix("Resumed. Still off: ") == true)
    }

    @Test("A microphone blocker is spoken once, and a Talk turn's words never are")
    func microphoneMessages() async throws {
        let words = "Synthetic words heard locally"
        let models = try Models(capture: ScriptedCapture([.ready, .transcript(words, isFinal: true)]))
        defer { models.remove() }
        let log = SpokenLog()
        let watcher = StatusAnnouncements(session: models.session, mic: models.mic, twitch: models.twitch,
                                          preferences: models.preferences.defaults, announcer: log.announcer)
        defer { withExtendedLifetime(watcher) {} }

        _ = try #require(models.mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))
        try await waitUntil { models.mic.rehearsalTranscript == words }
        await drainMainActor()
        #expect(log.spoken.isEmpty, "Neither the words nor the turn's end is spoken here")

        let failing = try Models(capture: ScriptedCapture([.failed("Synthetic capture failure.")]))
        defer { failing.remove() }
        let failingWatcher = StatusAnnouncements(session: failing.session, mic: failing.mic, twitch: failing.twitch,
                                                 preferences: failing.preferences.defaults, announcer: log.announcer)
        defer { withExtendedLifetime(failingWatcher) {} }
        _ = try #require(failing.mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))
        try await waitUntil { failing.mic.message != nil }
        await drainMainActor()
        #expect(log.texts == ["Synthetic capture failure."])
        #expect(!log.texts.contains { $0.contains(words) })
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let limit = ContinuousClock.now.advanced(by: .seconds(2))
        while !condition(), ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(2))
        }
        #expect(condition())
    }

    /// Lets queued main actor work, such as the observer's next read, run.
    private func drainMainActor() async {
        for _ in 0..<20 { await Task.yield() }
    }
}

private struct Spoken: Equatable {
    let text: String
    let priority: VoiceOverAnnouncer.Priority

    init(_ text: String, _ priority: VoiceOverAnnouncer.Priority = .medium) {
        self.text = text
        self.priority = priority
    }
}

/// Records what the announcer would post.
@MainActor
private final class SpokenLog {
    private(set) var spoken: [Spoken] = []
    var texts: [String] { spoken.map(\.text) }
    private(set) lazy var announcer = VoiceOverAnnouncer { [weak self] text, priority in
        self?.spoken.append(Spoken(text, priority))
    }
}

/// A status the test changes by hand.
@MainActor
private final class StatusBox {
    var status = StatusAnnouncements.Status()
}

/// A session, a microphone that never opens a device and Twitch with no client ID, in throwaway storage.
@MainActor
private struct Models {
    let preferences: TestPreferences
    let session: PreviewSession
    let mic: LocalMicrophone
    let twitch: TwitchConnections

    init(capture: any MicrophoneCapture = ScriptedCapture([])) throws {
        preferences = try TestPreferences()
        preferences.defaults.set(true, forKey: "useSampleCharacter")
        session = PreviewSession(preferences: preferences.defaults,
                                 characterStorage: preferences.folder.appending(path: "Characters"))
        mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, permissions: { .unknown },
                              discoverInputs: { [] }, preferences: preferences.defaults, worker: capture) { _ in }
        twitch = TwitchConnections(store: NoSecrets(), clientID: nil, defaults: preferences.defaults)
    }

    func remove() {
        mic.stop()
        preferences.remove()
    }
}

private actor NoSecrets: ConnectionSecretStore {
    func read(_ account: String) -> Data? { nil }
    func write(_ data: Data, account: String) {}
    func remove(_ account: String) {}
}
