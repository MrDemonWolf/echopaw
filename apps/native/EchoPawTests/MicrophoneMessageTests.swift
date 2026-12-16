//
//  MicrophoneMessageTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
import os
@testable import EchoPaw

/// The Microphone page dims a message only when it asks for nothing. These tests read the messages the microphone
/// actually produces, so a reworded note or failure cannot drift out of step with the page.
@MainActor
struct MicrophoneMessageTests {
    @Test func noWordsIsANote() async throws {
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true },
                                  worker: ScriptedCapture([.ready, .transcript("", isFinal: true)])) { _ in }
        defer { mic.stop() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))

        #expect(MicrophonePreferences.isNote(try await message(from: mic)))
    }

    @Test func talkTimeoutIsANote() async throws {
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, worker: ScriptedCapture([]),
                                  sleep: { _ in }) { _ in }
        defer { mic.stop() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))

        #expect(MicrophonePreferences.isNote(try await message(from: mic)))
    }

    @Test func wakePhraseIsANote() async throws {
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true },
                                  worker: ScriptedCapture([.ready, .keyword])) { _ in }
        defer { mic.stop() }
        mic.start(deviceID: "", followsVoice: false, phrase: "synthetic wake phrase")

        #expect(MicrophonePreferences.isNote(try await message(from: mic)))
    }

    @Test func deniedMicrophoneIsABlocker() async throws {
        let mic = LocalMicrophone(authorize: { false }, authorizeSpeech: { true }, worker: ScriptedCapture([])) { _ in }
        defer { mic.stop() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))

        #expect(!MicrophonePreferences.isNote(try await message(from: mic)))
    }

    @Test func deniedTalkAccessIsABlocker() async throws {
        let mic = LocalMicrophone(authorize: { false }, authorizeSpeech: { true }, worker: ScriptedCapture([])) { _ in }
        defer { mic.stop() }
        await mic.requestTalkAccess()

        #expect(!MicrophonePreferences.isNote(try await message(from: mic)))
    }

    @Test func captureFailureIsABlocker() async throws {
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true },
                                  worker: ScriptedCapture([.failed("Synthetic capture failure.")])) { _ in }
        defer { mic.stop() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))

        #expect(!MicrophonePreferences.isNote(try await message(from: mic)))
    }

    private func message(from mic: LocalMicrophone) async throws -> String {
        let limit = ContinuousClock.now.advanced(by: .seconds(2))
        while mic.message == nil, ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(2))
        }
        return try #require(mic.message)
    }
}

/// Sends a fixed list of events as soon as capture starts.
private final class ScriptedCapture: MicrophoneCapture {
    private let events: [MicrophoneEvent]

    init(_ events: [MicrophoneEvent]) { self.events = events }

    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void) {
        for event in events { notify(event) }
    }

    func stop() {}
    func setPlaying(_ value: Bool) {}
}
