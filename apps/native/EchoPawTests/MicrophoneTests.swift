//
//  MicrophoneTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

@MainActor
struct MicrophoneTests {
    @Test func matchesCompleteLocalPhrase() {
        #expect(WakePhrase.lastMatch(in: ["Say", "Hey", "EchoPaw!"], phrase: "hey echopaw") == 3)
        #expect(WakePhrase.lastMatch(in: ["they", "echopaw"], phrase: "hey echopaw") == nil)
        #expect(WakePhrase.lastMatch(in: ["Hey", "EchoPaw", "later"], phrase: "hey echopaw") == nil)
        #expect(WakePhrase.lastMatch(in: [], phrase: "") == nil)
    }

    @Test func stopRejectsLateMicrophonePermission() async {
        var permission: CheckedContinuation<Bool, Never>?
        var active = false
        let mic = LocalMicrophone(authorize: { await withCheckedContinuation { permission = $0 } }) { active = $0 }
        mic.start(deviceID: "", followsVoice: true, phrase: nil)
        mic.stop()
        await Task.yield()
        #expect(permission == nil)

        mic.start(deviceID: "", followsVoice: true, phrase: nil)
        while permission == nil { await Task.yield() }
        #expect(mic.state == .starting)
        mic.stop()
        permission?.resume(returning: false)
        await Task.yield()
        #expect(mic.state == .off)
        #expect(mic.message == nil)
        #expect(!active)
    }

    @Test("A new or closed sample gate admits nothing")
    func closedSampleGateAdmitsNothing() {
        var gate = MicrophoneSampleGate()
        let beforeOpen = gate.admit()
        gate.open(UUID())
        let whileOpen = gate.admit()
        gate.close()
        let afterClose = gate.admit()

        #expect(beforeOpen == nil)
        #expect(whileOpen != nil)
        #expect(afterClose == nil)
        #expect(gate.inFlight == 0)
    }

    @Test("A sample from a torn-down run is never taken by the next run")
    func staleSampleIsRejectedAfterRestart() throws {
        var gate = MicrophoneSampleGate()
        gate.open(UUID())
        let stamped = gate.admit()
        let stale = try #require(stamped)
        gate.close()
        gate.open(UUID())

        let takesStaleAfterRestart = gate.take(stale)
        #expect(!takesStaleAfterRestart)
        #expect(gate.inFlight == 0)
        let admitted = gate.admit()
        let current = try #require(admitted)
        let takesStaleWhileBusy = gate.take(stale)
        #expect(!takesStaleWhileBusy)
        #expect(gate.inFlight == 1)
        let takesCurrent = gate.take(current)
        #expect(takesCurrent)
        #expect(gate.inFlight == 0)
    }

    @Test("The sample gate holds at most its cap until sessionQueue takes one")
    func sampleGateCapsSamplesInFlight() throws {
        var gate = MicrophoneSampleGate()
        gate.open(UUID())
        let admitted = (0..<MicrophoneSampleGate.maximumInFlight).compactMap { _ in gate.admit() }
        let overCap = gate.admit()
        #expect(admitted.count == MicrophoneSampleGate.maximumInFlight)
        #expect(overCap == nil)

        let first = try #require(admitted.first)
        let takesFirst = gate.take(first)
        let afterTake = gate.admit()
        let overCapAgain = gate.admit()
        #expect(takesFirst)
        #expect(afterTake != nil)
        #expect(overCapAgain == nil)
    }
}
