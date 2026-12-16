//
//  SampleLineHelpTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

/// The Play sample line help names what is in the way while the button is disabled, so the streamer knows what to
/// fix without guessing (design review round 2, B6).
@MainActor
@Suite(.serialized)
struct SampleLineHelpTests {
    private static let suite = "com.mrdemonwolf.echopaw.tests.sample-line-help"
    private let preferences: UserDefaults
    private let storage = FileManager.default.temporaryDirectory.appending(path: "EchoPawSampleLineHelp-" + UUID().uuidString)

    init() throws {
        preferences = try #require(UserDefaults(suiteName: Self.suite))
        preferences.removePersistentDomain(forName: Self.suite)
        preferences.set(true, forKey: "useSampleCharacter")
    }

    private func cleanUp() {
        preferences.removePersistentDomain(forName: Self.suite)
        try? FileManager.default.removeItem(at: storage)
    }

    @Test func eachBlockerIsNamedInOrder() {
        let session = PreviewSession(preferences: preferences, characterStorage: storage, schedule: { _, _ in Task {} })
        defer { cleanUp() }
        #expect(session.testOutputUnavailableReason == nil, "The starter wolf on the system output can play")

        session.toggleMute()
        #expect(session.testOutputUnavailableReason == "Speech is muted. Unmute speech to play the sample line.")

        session.emergencyStop()
        #expect(session.testOutputUnavailableReason == "Stopped. Resume preview to play the sample line.")

        session.resume()
        #expect(session.isMuted, "Resume leaves speech muted")
        #expect(session.testOutputUnavailableReason == "Speech is muted. Unmute speech to play the sample line.")
    }

    @Test func missingOutputIsNamed() {
        preferences.set("synthetic-missing-output", forKey: "outputDeviceUID")
        let session = PreviewSession(preferences: preferences, characterStorage: storage, schedule: { _, _ in Task {} })
        defer { cleanUp() }

        #expect(session.testOutputUnavailableReason == "Output not connected. Choose an output on the Output page.")
        // The Playback status and the reason beside the button name a missing output before mute, so the help does too.
        session.toggleMute()
        #expect(session.playbackLabel == PreviewAudio.notConnectedStatus)
        #expect(session.testOutputUnavailableReason == "Output not connected. Choose an output on the Output page.")
    }
}
