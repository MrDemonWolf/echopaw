//
//  TalkRehearsalTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-01.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
import os
@testable import EchoPaw

@MainActor
struct TalkRehearsalTests {
    @Test func releaseWhilePlaybackDrainsSkipsPermissionAndCapture() async throws {
        let clock = TestClock()
        let input = CaptureProbe()
        var requested = false
        var released = false
        let mic = LocalMicrophone(authorize: { requested = true; return true },
                                  worker: input, sleep: clock.sleep) { _ in }
        defer { mic.stop(); clock.finish() }

        let tail: Duration = .milliseconds(400)
        let turn = try #require(mic.beginTalk(deviceID: "", preparePlayback: { tail }) { released = true })
        try await waitUntil { clock.isWaiting(for: tail) }
        mic.endTalk(turn)
        clock.elapse(tail)
        await Task.yield()

        #expect(released)
        #expect(!requested)
        #expect(!input.started)
        #expect(mic.state == .off)
    }

    @Test func releaseWhilePermissionIsPendingDoesNotStartCapture() async throws {
        let input = CaptureProbe()
        var authorization: CheckedContinuation<Bool, Never>?
        let mic = LocalMicrophone(authorize: { await withCheckedContinuation { authorization = $0 } },
                                  authorizeSpeech: { true }, worker: input) { _ in }
        defer { mic.stop(); authorization?.resume(returning: false) }

        let turn = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))
        try await waitUntil { authorization != nil }
        mic.endTalk(turn)
        authorization?.resume(returning: true)
        authorization = nil
        await Task.yield()

        #expect(!input.started)
        #expect(!mic.isTalkActive)
    }

    @Test func stopInvalidatesAlreadyQueuedCaptureAndRejectsLateResults() async throws {
        let input = CaptureProbe()
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, worker: input) { _ in }
        var released = false
        defer { mic.stop() }

        _ = mic.beginTalk(deviceID: "", preparePlayback: { .zero }) { released = true }
        try await waitUntil { input.started }
        #expect(input.acceptsAudio)
        mic.stop()
        #expect(!input.acceptsAudio)

        input.emit(.ready)
        input.emit(.transcript("Late synthetic words", isFinal: true))
        await drainMainQueue()
        #expect(released)
        #expect(mic.state == .off)
        #expect(mic.rehearsalTranscript == nil)
    }

    @Test func normalReleaseShowsLatestWordsThenDiscardsThem() async throws {
        let clock = TestClock()
        let input = CaptureProbe()
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true },
                                  worker: input, sleep: clock.sleep) { _ in }
        defer { mic.stop(); clock.finish() }
        let turn = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))
        try await waitUntil { input.started }
        input.emit(.ready)
        input.emit(.transcript("Synthetic rehearsal", isFinal: false))
        await drainMainQueue()

        mic.endTalk(turn)
        #expect(!input.acceptsAudio)
        #expect(mic.rehearsalTranscript == "Synthetic rehearsal")
        let lifetime: Duration = .seconds(5)
        try await waitUntil { clock.isWaiting(for: lifetime) }
        clock.elapse(lifetime)
        try await waitUntil { mic.rehearsalTranscript == nil }
    }

    @Test func timeoutDiscardsWordsAndStopsCapture() async throws {
        let clock = TestClock()
        let input = CaptureProbe()
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true },
                                  worker: input, sleep: clock.sleep) { _ in }
        defer { mic.stop(); clock.finish() }
        _ = mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {})
        let limit: Duration = .seconds(8)
        try await waitUntil { input.started && clock.isWaiting(for: limit) }
        input.emit(.ready)
        input.emit(.transcript("Synthetic rehearsal", isFinal: false))
        await drainMainQueue()

        clock.elapse(limit)
        try await waitUntil { mic.state == .off }
        #expect(!input.acceptsAudio)
        #expect(mic.rehearsalTranscript == nil)
    }

    /// Hold to Talk drew the filled microphone for as long as the pointer stayed down, even after the turn timed out.
    @Test func holdToTalkStopsLookingHeldWhenTheTurnEnds() async throws {
        let clock = TestClock()
        let input = CaptureProbe()
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true },
                                  worker: input, sleep: clock.sleep) { _ in }
        defer { mic.stop(); clock.finish() }
        let turn = mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {})
        #expect(MicrophonePreferences.looksHeld(turn: turn, isTalkActive: mic.isTalkActive))
        let limit: Duration = .seconds(8)
        try await waitUntil { input.started && clock.isWaiting(for: limit) }
        input.emit(.ready)
        await drainMainQueue()

        // The pointer is still down, so the view keeps its turn, but the turn is over.
        clock.elapse(limit)
        try await waitUntil { !mic.isTalkActive }
        #expect(turn != nil)
        #expect(!MicrophonePreferences.looksHeld(turn: turn, isTalkActive: mic.isTalkActive))
        #expect(!MicrophonePreferences.looksHeld(turn: nil, isTalkActive: true))
    }

    @Test func finalTranscriptPublishesDuringPlaybackSuppression() {
        let now = ContinuousClock.now
        let later = now.advanced(by: .milliseconds(400))
        #expect(TalkTranscript.shouldPublish(isFinal: true, playing: true, now: now, suppressUntil: later))
        #expect(TalkTranscript.shouldPublish(isFinal: true, playing: false, now: now, suppressUntil: later))
        #expect(!TalkTranscript.shouldPublish(isFinal: false, playing: true, now: later, suppressUntil: now))
        #expect(!TalkTranscript.shouldPublish(isFinal: false, playing: false, now: now, suppressUntil: later))
        #expect(TalkTranscript.shouldPublish(isFinal: false, playing: false, now: later, suppressUntil: later))
    }

    @Test func finalTranscriptEndsTurnAndShowsWords() async throws {
        let input = CaptureProbe()
        var released = false
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, worker: input) { _ in }
        defer { mic.stop() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }) { released = true })
        try await waitUntil { input.started }
        input.emit(.ready)
        input.emit(.transcript("Synthetic final", isFinal: true))
        await drainMainQueue()

        #expect(mic.rehearsalTranscript == "Synthetic final")
        #expect(!mic.isTalkActive)
        #expect(released)
        #expect(!input.acceptsAudio)
        #expect(mic.state == .off)
    }

    @Test func emptyFinalTranscriptReportsNoWords() async throws {
        let input = CaptureProbe()
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, worker: input) { _ in }
        defer { mic.stop() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))
        try await waitUntil { input.started }
        input.emit(.ready)
        input.emit(.transcript("", isFinal: true))
        await drainMainQueue()

        #expect(mic.rehearsalTranscript == nil)
        #expect(mic.message == .noWordsRecognized)
    }

    @Test func restartIgnoresWordsFromTheStoppedRun() async throws {
        let input = CaptureProbe()
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, worker: input) { _ in }
        defer { mic.stop() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))
        try await waitUntil { input.started }
        input.emit(.ready)
        await drainMainQueue()
        let old = try #require(input.current)
        mic.stop()

        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))
        try await waitUntil { input.runCount == 2 }
        input.emit(.ready)
        await drainMainQueue()
        // Partial words never end the turn, so only the main-queue run check can drop them.
        old.notify(.transcript("Words from the stopped run", isFinal: false))
        await drainMainQueue()
        mic.endTalk()

        #expect(mic.rehearsalTranscript == nil)
        #expect(mic.message == .noWordsRecognized)
    }

    @Test func captureFailureEndsTalkAndDropsLaterEvents() async throws {
        let input = CaptureProbe()
        var released = false
        let mic = LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, worker: input) { _ in }
        defer { mic.stop() }
        _ = try #require(mic.beginTalk(deviceID: "", preparePlayback: { .zero }) { released = true })
        try await waitUntil { input.started }
        let reason = "Synthetic capture failure."
        input.emit(.failed(reason))
        input.emit(.ready)
        input.emit(.transcript("After the failure", isFinal: true))
        await drainMainQueue()

        #expect(mic.state == .off)
        #expect(!mic.isTalkActive)
        #expect(released)
        #expect(mic.message?.text == reason)
        #expect(mic.rehearsalTranscript == nil)
        #expect(!input.acceptsAudio)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let limit = ContinuousClock.now.advanced(by: .seconds(2))
        while !condition(), ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(2))
        }
        try #require(condition())
    }

    private func drainMainQueue() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
}

@MainActor
private final class TestClock {
    private var pending: [Duration: CheckedContinuation<Void, Never>] = [:]

    func sleep(_ duration: Duration) async throws {
        await withCheckedContinuation { pending[duration] = $0 }
        try Task.checkCancellation()
    }

    func isWaiting(for duration: Duration) -> Bool { pending[duration] != nil }
    func elapse(_ duration: Duration) { pending.removeValue(forKey: duration)?.resume() }
    func finish() {
        for waiter in pending.values { waiter.resume() }
        pending.removeAll()
    }
}

private final class CaptureProbe: MicrophoneCapture {
    struct Run: Sendable {
        let allowed: OSAllocatedUnfairLock<Bool>
        let notify: @Sendable (MicrophoneEvent) -> Void
    }

    private let run = OSAllocatedUnfairLock<Run?>(initialState: nil)
    private let starts = OSAllocatedUnfairLock(initialState: 0)

    var started: Bool { run.withLock { $0 != nil } }
    var acceptsAudio: Bool { run.withLock { $0?.allowed.withLock { $0 } ?? false } }
    /// The latest run, kept so a test can send events from it after a restart.
    var current: Run? { run.withLock { $0 } }
    var runCount: Int { starts.withLock { $0 } }

    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void) {
        run.withLock { $0 = Run(allowed: allowed, notify: notify) }
        starts.withLock { $0 += 1 }
    }

    func emit(_ event: MicrophoneEvent) { run.withLock { $0 }?.notify(event) }
    func stop() {}
    func setPlaying(_ value: Bool) {}
}
