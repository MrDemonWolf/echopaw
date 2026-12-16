//
//  MicrophoneLevelTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
import os
@testable import EchoPaw

/// The mouth gate, the meter and the Sensitivity slider. The replay feeds `VoiceGate` the same `MicrophoneLevel`
/// readings the input worker builds from AVFoundation's averagePowerLevel, from a synthetic speech trace.
@MainActor
@Suite(.serialized)
struct MicrophoneLevelTests {
    private static let suite = "com.mrdemonwolf.echopaw.tests.microphone-level"
    private let preferences: UserDefaults

    init() throws {
        preferences = try #require(UserDefaults(suiteName: Self.suite))
        preferences.removePersistentDomain(forName: Self.suite)
    }

    private func cleanUp() { preferences.removePersistentDomain(forName: Self.suite) }

    // MARK: Fixture replay

    @Test("At the default threshold the synthetic speech moves the mouth")
    func defaultThresholdFollowsSpeech() {
        let trace = SyntheticSpeech.trace()
        let open = Self.replay(trace, opensAt: VoiceGate.defaultOpensAt)
        let share = Double(open.filter { $0 }.count) / Double(open.count)

        #expect(trace.count == 470, "9.4 seconds of 20 ms readings")
        #expect((0.4...0.9).contains(share), "Open \(share) of the time")
        #expect(Self.changes(open) <= 60, "Pauses close the mouth without flapping")
    }

    @Test("A quiet input never opens the mouth until Sensitivity goes up by the same amount")
    func sensitivityRestoresAQuietInput() {
        let trace = SyntheticSpeech.trace()
        let quiet = trace.map { MicrophoneLevel(decibels: $0.decibels - 24) }

        let atDefault = Self.replay(quiet, opensAt: VoiceGate.defaultOpensAt)
        #expect(!atDefault.contains(true), "24 dB quieter, the mouth never opens at -36 dB")

        let raised = Self.replay(quiet, opensAt: VoiceGate.defaultOpensAt - 24)
        #expect(raised == Self.replay(trace, opensAt: VoiceGate.defaultOpensAt),
                "Raising Sensitivity 24 dB, to its top, restores the same mouth movement")
    }

    @Test("A level hovering between the two thresholds keeps the mouth as it is")
    func hysteresisHoldsBetweenThresholds() {
        var gate = VoiceGate()
        #expect(gate.closesAt == -43)
        #expect(gate.update(MicrophoneLevel(decibels: -40)) == nil, "Below -36 dB stays closed")
        #expect(gate.update(MicrophoneLevel(decibels: -35)) == true)
        for decibels in [-37.0, -42, -38, -42.5] {
            #expect(gate.update(MicrophoneLevel(decibels: decibels)) == nil, "\(decibels) dB stays open")
        }
        #expect(gate.update(MicrophoneLevel(decibels: -43)) == false, "-43 dB closes, as before the slider")
        #expect(gate.close() == false, "Closing a closed gate reports no change")
    }

    @Test("Thresholds stay inside the slider's range")
    func thresholdsAreClamped() {
        #expect(VoiceGate(opensAt: -100).opensAt == -60)
        #expect(VoiceGate(opensAt: 0).opensAt == -12)
        #expect(VoiceGate(opensAt: .nan).opensAt == VoiceGate.defaultOpensAt)
        var gate = VoiceGate()
        gate.opensAt = -5
        #expect(gate.opensAt == -12)
    }

    // MARK: Meter

    @Test("The meter reads in coarse 2 dB steps from -60 dB to full scale")
    func meterIsCoarse() {
        #expect(MicrophoneLevel(decibels: -36).coarse.decibels == -36)
        #expect(MicrophoneLevel(decibels: -36.9).coarse.decibels == -38)
        #expect(MicrophoneLevel(decibels: -75).coarse.decibels == -60)
        #expect(MicrophoneLevel(decibels: 3).decibels == 0)
        #expect(MicrophoneLevel(decibels: -.infinity) == .silence)
        #expect(MicrophoneLevel.fraction(of: -60) == 0)
        #expect(MicrophoneLevel.fraction(of: -30) == 0.5)
        #expect(MicrophoneLevel.fraction(of: 0) == 1)
        #expect(MicrophoneLevel.fraction(of: -90) == 0)
    }

    @Test("The meter redraws at most every 100 ms, and only for a new reading")
    func meterReportsAtAModestRate() {
        var reporter = MicrophoneLevelReporter()
        let start = ContinuousClock.now
        let at = { (milliseconds: Int) in start.advanced(by: .milliseconds(milliseconds)) }

        #expect(reporter.report(MicrophoneLevel(decibels: -30), at: at(0))?.decibels == -30)
        #expect(reporter.report(MicrophoneLevel(decibels: -20), at: at(40)) == nil, "Too soon")
        #expect(reporter.report(MicrophoneLevel(decibels: -29.5), at: at(120)) == nil, "Same coarse reading")
        #expect(reporter.report(MicrophoneLevel(decibels: -20), at: at(130))?.decibels == -20)
        reporter.reset()
        #expect(reporter.report(MicrophoneLevel(decibels: -20), at: at(140))?.decibels == -20)
    }

    @Test("Readings reach the page only while listening moves the mouth, and stop clears them")
    func levelsShowOnlyForMouthMovement() async throws {
        let reading = MicrophoneLevel(decibels: -30)
        let listening = microphone(ScriptedCapture([.ready, .level(reading)]))
        defer { listening.stop() }
        listening.start(deviceID: "", followsVoice: true, phrase: nil)
        try await waitUntil { listening.inputLevel != nil }
        #expect(listening.inputLevel == reading)
        listening.stop()
        #expect(listening.inputLevel == nil)

        let talk = microphone(ScriptedCapture([.ready, .level(reading)]))
        defer { talk.stop(); cleanUp() }
        _ = try #require(talk.beginTalk(deviceID: "", preparePlayback: { .zero }, onEnd: {}))
        try await waitUntil { talk.state == .listening }
        await drainMainQueue()
        #expect(talk.inputLevel == nil)
    }

    // MARK: Sensitivity

    @Test("Sensitivity is saved, clamped and handed to a running capture")
    func sensitivityIsSavedAndForwarded() throws {
        let probe = ThresholdProbe()
        let mic = microphone(probe)
        defer { cleanUp() }
        #expect(mic.opensAt == VoiceGate.defaultOpensAt)
        #expect(probe.received == [VoiceGate.defaultOpensAt], "The worker starts with the saved threshold")

        mic.setOpensAt(-50)
        mic.setOpensAt(-100)
        #expect(mic.opensAt == -60)
        #expect(preferences.double(forKey: LocalMicrophone.Keys.opensAt) == -60)
        #expect(probe.received == [VoiceGate.defaultOpensAt, -50, -60])

        let reopened = microphone(ThresholdProbe())
        #expect(reopened.opensAt == -60)
    }

    /// Dragging right lowers the decibel number, so VoiceOver hears a percentage that rises first. Observed on
    /// 2026-12-16: the value alone read "-37 dB" after an increment from -36 dB.
    @Test("The Sensitivity value rises with the slider for VoiceOver and names the level on screen")
    func sensitivityValueExplainsItsDirection() {
        #expect(MicrophonePreferences.opensAtValue(-36) == "Opens at -36 dB")
        #expect(MicrophonePreferences.sensitivitySpokenValue(-12) == "0%, mouth opens at minus 12 decibels")
        #expect(MicrophonePreferences.sensitivitySpokenValue(-36) == "50%, mouth opens at minus 36 decibels")
        #expect(MicrophonePreferences.sensitivitySpokenValue(-37) == "52%, mouth opens at minus 37 decibels")
        #expect(MicrophonePreferences.sensitivitySpokenValue(-60) == "100%, mouth opens at minus 60 decibels")
    }

    private static func replay(_ trace: [MicrophoneLevel], opensAt: Double) -> [Bool] {
        var gate = VoiceGate(opensAt: opensAt)
        return trace.map { level in
            _ = gate.update(level)
            return gate.isOpen
        }
    }

    private static func changes(_ states: [Bool]) -> Int {
        zip(states, states.dropFirst()).filter { $0 != $1 }.count
    }

    private func microphone(_ worker: any MicrophoneCapture) -> LocalMicrophone {
        LocalMicrophone(authorize: { true }, authorizeSpeech: { true }, permissions: { .unknown },
                        discoverInputs: { [] }, preferences: preferences, worker: worker) { _ in }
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

/// A deterministic stand-in for 9.4 seconds of speech, read as one smoothed level every 20 ms. Words of three to six
/// syllables peak between -30 and -22 dB with short dips between syllables, and pauses fall to room noise near
/// -55 dB. No recording is involved. Levels are whole or half decibels, so a shifted copy compares exactly.
private enum SyntheticSpeech {
    static func trace() -> [MicrophoneLevel] {
        var random = SeededRandom(seed: 0x45_43_48_4F)
        var levels = [Double]()
        while levels.count < 470 {
            for _ in 0..<random.next(in: 3...6) {
                let peak = -30 + Double(random.next(in: 0...16)) / 2
                let frames = random.next(in: 6...13)
                for frame in 0..<frames {
                    // Rise and fall across the syllable, so its edges sit near the thresholds.
                    let edge = min(frame, frames - 1 - frame)
                    levels.append(peak - Double(max(0, 2 - edge)) * 6)
                }
                for _ in 0..<random.next(in: 2...4) { levels.append(-46 + Double(random.next(in: 0...12)) / 2) }
            }
            for _ in 0..<random.next(in: 12...30) { levels.append(-58 + Double(random.next(in: 0...8)) / 2) }
        }
        return levels.prefix(470).map(MicrophoneLevel.init(decibels:))
    }
}

/// A small linear congruential generator, so the trace is the same on every run and every Mac.
private struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next(in range: ClosedRange<Int>) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int((state >> 33) % span)
    }
}

/// Records every threshold the microphone hands to capture.
private final class ThresholdProbe: MicrophoneCapture {
    private let values = OSAllocatedUnfairLock<[Double]>(initialState: [])
    var received: [Double] { values.withLock { $0 } }

    func start(id: String, mode: MicrophoneMode, allowed: OSAllocatedUnfairLock<Bool>,
               notify: @escaping @Sendable (MicrophoneEvent) -> Void) {}
    func stop() {}
    func setPlaying(_ value: Bool) {}
    func setOpensAt(_ decibels: Double) { values.withLock { $0.append(decibels) } }
}
