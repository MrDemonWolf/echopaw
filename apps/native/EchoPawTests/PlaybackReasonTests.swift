//
//  PlaybackReasonTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI
import Testing
@testable import EchoPaw

/// The reason beside a dimmed Play sample line, shared by Quick Start, Character and Microphone.
@MainActor
@Suite("Playback reason", .serialized)
struct PlaybackReasonTests {
    @Test("A stop comes first, and speech stays muted after Resume until the streamer unmutes it")
    func stopThenMuted() throws {
        let fixture = try ReasonFixture(missingOutput: false)
        defer { fixture.remove() }
        let session = fixture.session
        #expect(PlaybackReason.Reason(session) == nil)

        session.emergencyStop()
        #expect(PlaybackReason.Reason(session) == .stopped)
        session.resume()
        #expect(PlaybackReason.Reason(session) == .muted)
        #expect(session.isMuted, "Resume must not unmute by itself")
        session.toggleMute()
        #expect(PlaybackReason.Reason(session) == nil)
    }

    @Test("A missing output comes before mute, so the fix matches the Playback status")
    func missingOutputBeforeMute() throws {
        let fixture = try ReasonFixture(missingOutput: true)
        defer { fixture.remove() }
        let session = fixture.session
        session.toggleMute()
        #expect(session.playbackLabel == PreviewAudio.notConnectedStatus)
        #expect(PlaybackReason.Reason(session) == .outputMissing)
        session.emergencyStop()
        #expect(PlaybackReason.Reason(session) == .stopped)
    }

    @Test("Choose audio output under the Character transport fits the minimum window", arguments: [true, false])
    func characterFixFits(inspector: Bool) throws {
        let fixture = try ReasonFixture(missingOutput: true)
        defer { fixture.remove() }
        try #require(PlaybackReason.Reason(fixture.session) == .outputMissing)

        let view = CharacterView(session: fixture.session, inspector: .constant(inspector), chooseOutput: {})
        let minimum = NSHostingController(rootView: view).sizeThatFits(in: .zero)
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= EP.workspaceMinWidth - EP.sidebarWidth)
    }
}

@MainActor
private struct ReasonFixture {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "EchoPawReason-" + UUID().uuidString, directoryHint: .isDirectory)
    /// One fixed name, emptied before and after each test, so runs leave at most one empty plist in
    /// ~/Library/Preferences. The suite runs one test at a time, so no two tests share it at once.
    let suite = "com.mrdemonwolf.echopaw.tests.reason"
    let preferences: UserDefaults
    let session: PreviewSession

    init(missingOutput: Bool) throws {
        preferences = try #require(UserDefaults(suiteName: suite))
        preferences.removePersistentDomain(forName: suite)
        try #require((preferences.persistentDomain(forName: suite) ?? [:]).isEmpty, "An earlier test left state")
        preferences.set(true, forKey: "useSampleCharacter")
        if missingOutput { preferences.set("ep-test-missing-output", forKey: "outputDeviceUID") }
        let storage = root.appending(path: "Characters", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        session = PreviewSession(preferences: preferences, characterStorage: storage, schedule: { _, _ in Task {} })
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
        preferences.removePersistentDomain(forName: suite)
    }
}
