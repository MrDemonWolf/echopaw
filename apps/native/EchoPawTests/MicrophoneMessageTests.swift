//
//  MicrophoneMessageTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AVFoundation
import Foundation
import Speech
import Testing
import os
@testable import EchoPaw

/// The Microphone page dims a message only when it asks for nothing, and shows it beside the feature it is about.
/// These tests read the messages the microphone actually produces, so the page cannot drift out of step with them.
@MainActor
@Suite(.serialized)
struct MicrophoneMessageTests {
    /// One fixed suite, emptied before and after each test, so a run leaves at most one empty file behind.
    private static let suite = "com.mrdemonwolf.echopaw.tests.microphone"
    private let preferences: UserDefaults

    init() throws {
        preferences = try #require(UserDefaults(suiteName: Self.suite))
        preferences.removePersistentDomain(forName: Self.suite)
    }

    private func cleanUp() { preferences.removePersistentDomain(forName: Self.suite) }

    @Test func noWordsIsATalkNote() async throws {
        let mic = microphone(ScriptedCapture([.ready, .transcript("", isFinal: true)]))
        defer { mic.stop(); cleanUp() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))

        #expect(try await message(from: mic) == .noWordsRecognized)
        #expect(MicrophoneMessage.noWordsRecognized.isNote)
        #expect(MicrophoneMessage.noWordsRecognized.feature == .talk)
    }

    @Test func talkTimeoutIsATalkNote() async throws {
        let mic = microphone(ScriptedCapture([]), sleep: { _ in })
        defer { mic.stop(); cleanUp() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))

        let shown = try await message(from: mic)
        #expect(shown == .talkTimedOut)
        #expect(shown.isNote)
        #expect(shown.feature == .talk)
    }

    @Test func wakePhraseIsAMouthMovementNote() async throws {
        let mic = microphone(ScriptedCapture([.ready, .keyword]))
        defer { mic.stop(); cleanUp() }
        mic.start(deviceID: "", followsVoice: false, phrase: "synthetic wake phrase")

        let shown = try await message(from: mic)
        #expect(shown.isNote)
        #expect(shown.feature == .mouthMovement)
    }

    @Test func deniedMicrophoneNamesItsPane() async throws {
        let mic = microphone(ScriptedCapture([]), authorize: { false })
        defer { mic.stop(); cleanUp() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))

        let shown = try await message(from: mic)
        #expect(!shown.isNote)
        #expect(shown.pane == .microphone)
        #expect(shown.feature == .talk)
        #expect(shown.text == "Turn on EchoPaw under Microphone in Privacy & Security.")
    }

    @Test func deniedSpeechRecognitionNamesItsPane() async throws {
        let mic = microphone(ScriptedCapture([]), authorizeSpeech: { false })
        defer { mic.stop(); cleanUp() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))

        let shown = try await message(from: mic)
        #expect(!shown.isNote)
        #expect(shown.pane == .speechRecognition)
    }

    @Test func listeningDenialIsAboutMouthMovement() async throws {
        let mic = microphone(ScriptedCapture([]), authorize: { false })
        defer { mic.stop(); cleanUp() }
        mic.start(deviceID: "", followsVoice: true, phrase: nil)

        let shown = try await message(from: mic)
        #expect(shown.feature == .mouthMovement)
        #expect(shown.pane == .microphone)
    }

    /// After a denial macOS never asks again, so the access row reads the status and offers Privacy & Security.
    @Test func deniedTalkAccessLeavesTheStatusToTheAccessRow() async throws {
        var status = TalkPermissions.unknown
        let mic = microphone(ScriptedCapture([]), authorize: {
            status.microphone = .denied
            return false
        }, permissions: { status })
        defer { mic.stop(); cleanUp() }
        mic.refreshInputs()
        #expect(mic.permissions.blockedPanes.isEmpty)

        await mic.requestTalkAccess()

        #expect(mic.message == nil)
        #expect(!mic.hasTalkAccess)
        #expect(mic.permissions.blockedPanes == [.microphone])
    }

    @Test func captureFailureIsABlocker() async throws {
        let mic = microphone(ScriptedCapture([.failed("Synthetic capture failure.")]))
        defer { mic.stop(); cleanUp() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))

        let shown = try await message(from: mic)
        #expect(!shown.isNote)
        #expect(shown.text == "Synthetic capture failure.")
        #expect(shown.pane == nil)
    }

    @Test func missingInputIsNamedFromItsSavedName() async throws {
        preferences.set("synthetic-input", forKey: LocalMicrophone.Keys.input)
        preferences.set("Synthetic Desk Mic", forKey: LocalMicrophone.Keys.inputName)
        let mic = microphone(ScriptedCapture([.inputUnavailable]))
        defer { mic.stop(); cleanUp() }
        mic.start(deviceID: mic.selectedInput, followsVoice: true, phrase: nil)

        let shown = try await message(from: mic)
        #expect(shown.text == "Synthetic Desk Mic is not connected. Reconnect it or choose another input.")
        #expect(!shown.isNote)
        #expect(shown.feature == .mouthMovement)
    }

    @Test func missingInputWithoutANameStillExplains() async throws {
        let mic = microphone(ScriptedCapture([.inputUnavailable]))
        defer { mic.stop(); cleanUp() }
        mic.start(deviceID: "unnamed-synthetic-input", followsVoice: true, phrase: nil)

        #expect(try await message(from: mic).text
                == "The selected input is not connected. Reconnect it or choose another input.")
    }

    /// The name is saved when the input is picked, so the picker can still name it once it is unplugged.
    @Test func pickedInputKeepsItsNameAfterItGoesMissing() async throws {
        let connected = ConnectedInputs([MicrophoneInput(id: "synthetic-desk", name: "Synthetic Desk Mic")])
        let mic = microphone(ScriptedCapture([]), permissions: { .init(microphone: .allowed, speech: .allowed) },
                             discoverInputs: { await connected.list() })
        defer { cleanUp() }
        mic.refreshInputs()
        await mic.inputDiscovery?.value
        mic.selectInput("synthetic-desk")
        #expect(preferences.string(forKey: LocalMicrophone.Keys.input) == "synthetic-desk")
        #expect(preferences.string(forKey: LocalMicrophone.Keys.inputName) == "Synthetic Desk Mic")
        #expect(mic.missingInputTitle == nil)

        connected.inputs = []
        mic.refreshInputs()
        await mic.inputDiscovery?.value
        #expect(mic.missingInputTitle == "Synthetic Desk Mic (not connected)")

        mic.selectInput("")
        #expect(preferences.string(forKey: LocalMicrophone.Keys.inputName) == nil)
        #expect(mic.missingInputTitle == nil)
    }

    /// Without microphone access EchoPaw cannot list inputs, so it cannot tell that a saved one is missing.
    @Test func savedInputIsNotCalledMissingBeforeInputsCanBeListed() {
        preferences.set("synthetic-desk", forKey: LocalMicrophone.Keys.input)
        preferences.set("Synthetic Desk Mic", forKey: LocalMicrophone.Keys.inputName)
        let connected = ConnectedInputs([])
        let mic = microphone(ScriptedCapture([]), permissions: { .init(microphone: .notDetermined, speech: .allowed) },
                             discoverInputs: { await connected.list() })
        defer { cleanUp() }
        mic.refreshInputs()

        #expect(mic.inputDiscovery == nil)
        #expect(connected.lists == 0)
        #expect(!mic.canListInputs)
        #expect(mic.missingInputTitle == "Synthetic Desk Mic")
    }

    /// Listing inputs held the main thread for up to 2.3 seconds in a probe on 2026-12-16, so it runs elsewhere.
    @Test func inputsAreListedOffTheMainThread() async {
        let listed = await MicrophoneInput.discover {
            [MicrophoneInput(id: pthread_main_np() == 0 ? "background" : "main", name: "Synthetic Desk Mic")]
        }
        #expect(listed.map(\.id) == ["background"])
    }

    /// The picker keeps what it showed until a list arrives, and a list that arrives after access was turned off is
    /// dropped, so it never names an input as connected or missing on stale information.
    @Test func aStaleInputListIsDropped() async throws {
        var status = TalkPermissions(microphone: .allowed, speech: .allowed)
        let gate = AsyncStream.makeStream(of: Void.self)
        let mic = microphone(ScriptedCapture([]), permissions: { status }, discoverInputs: {
            for await _ in gate.stream { break }
            return [MicrophoneInput(id: "synthetic-desk", name: "Synthetic Desk Mic")]
        })
        defer { cleanUp() }
        mic.refreshInputs()
        let pending = try #require(mic.inputDiscovery)
        #expect(mic.inputs.isEmpty && !mic.canListInputs, "Nothing changes before the list arrives")

        status.microphone = .denied
        mic.refreshInputs()
        gate.continuation.yield()
        await pending.value
        #expect(mic.inputs.isEmpty)
        #expect(!mic.canListInputs)
        #expect(mic.inputDiscovery == nil)
    }

    /// Microphone, the Dashboard, the still-off row and the menus all ask this one rule before Start listening.
    @Test func startListeningFollowsOneRule() {
        let allowed = microphone(ScriptedCapture([]), permissions: { .init(microphone: .allowed, speech: .denied) })
        defer { cleanUp() }
        allowed.refreshInputs()
        #expect(allowed.canStartListening(followsVoice: true, isStopped: false))
        #expect(!allowed.canStartListening(followsVoice: false, isStopped: false), "The mouth switch is off")
        #expect(!allowed.canStartListening(followsVoice: true, isStopped: true), "Emergency stop holds")

        let unasked = microphone(ScriptedCapture([]))
        unasked.refreshInputs()
        #expect(unasked.canStartListening(followsVoice: true, isStopped: false), "Starting asks macOS the first time")

        let denied = microphone(ScriptedCapture([]), permissions: { .init(microphone: .denied, speech: .allowed) })
        denied.refreshInputs()
        #expect(!denied.canStartListening(followsVoice: true, isStopped: false), "Only System Settings can fix this")
    }

    @Test func blockedPanesAreNamedTogether() {
        let both = TalkPermissions(microphone: .denied, speech: .denied)
        #expect(both.blockedPanes == [.microphone, .speechRecognition])
        #expect(PrivacyPane.turnOn(both.blockedPanes)
                == "Turn on EchoPaw under Microphone and Speech Recognition in Privacy & Security.")
        #expect(TalkPermissions(microphone: .allowed, speech: .notDetermined).blockedPanes.isEmpty)
        #expect(!TalkPermissions(microphone: .allowed, speech: .notDetermined).allowsTalk)
        #expect(TalkPermissions(microphone: .allowed, speech: .allowed).allowsTalk)
    }

    @Test func restrictedCountsAsDenied() {
        #expect(PermissionStatus(AVAuthorizationStatus.restricted) == .denied)
        #expect(PermissionStatus(AVAuthorizationStatus.denied) == .denied)
        #expect(PermissionStatus(AVAuthorizationStatus.notDetermined) == .notDetermined)
        #expect(PermissionStatus(AVAuthorizationStatus.authorized) == .allowed)
        #expect(PermissionStatus(SFSpeechRecognizerAuthorizationStatus.restricted) == .denied)
        #expect(PermissionStatus(SFSpeechRecognizerAuthorizationStatus.authorized) == .allowed)
    }

    @Test func eachPaneOpensItsOwnSettingsAnchor() {
        #expect(PrivacyPane.microphone.settingsURL.absoluteString
                == "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        #expect(PrivacyPane.speechRecognition.settingsURL.absoluteString
                == "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")
    }

    private func microphone(_ worker: any MicrophoneCapture,
                            authorize: @escaping () async -> Bool = { true },
                            authorizeSpeech: @escaping () async -> Bool = { true },
                            permissions: @escaping () -> TalkPermissions = { .unknown },
                            discoverInputs: @escaping @Sendable () async -> [MicrophoneInput] = { [] },
                            sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) })
        -> LocalMicrophone {
        LocalMicrophone(authorize: authorize, authorizeSpeech: authorizeSpeech, permissions: permissions,
                        discoverInputs: discoverInputs, preferences: preferences, worker: worker,
                        sleep: sleep) { _ in }
    }

    private func message(from mic: LocalMicrophone) async throws -> MicrophoneMessage {
        let limit = ContinuousClock.now.advanced(by: .seconds(2))
        while mic.message == nil, ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(2))
        }
        return try #require(mic.message)
    }
}

/// The inputs a test pretends are connected, and how often the microphone listed them.
@MainActor
private final class ConnectedInputs {
    var inputs: [MicrophoneInput]
    private(set) var lists = 0

    init(_ inputs: [MicrophoneInput]) { self.inputs = inputs }

    func list() -> [MicrophoneInput] {
        lists += 1
        return inputs
    }
}

/// Sends a fixed list of events as soon as capture starts.
final class ScriptedCapture: MicrophoneCapture {
    private let events: [MicrophoneEvent]

    init(_ events: [MicrophoneEvent]) { self.events = events }

    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void) {
        for event in events { notify(event) }
    }

    func stop() {}
    func setPlaying(_ value: Bool) {}
}
