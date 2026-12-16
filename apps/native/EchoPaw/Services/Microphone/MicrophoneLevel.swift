//
//  MicrophoneLevel.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation

/// One input level reading in decibels below full scale, as AVFoundation's `averagePowerLevel` reports it for a
/// capture buffer. The mouth gate, the Microphone page meter and the replay tests all read this one type. Levels
/// stay on this Mac: nothing logs, stores, uploads or announces them.
struct MicrophoneLevel: Sendable, Equatable {
    /// The quietest level the meter draws. Anything below reads as silence.
    static let floor = -60.0
    static let silence = MicrophoneLevel(decibels: -160)

    let decibels: Double

    init(decibels: Double) {
        self.decibels = decibels.isFinite ? min(0, max(-160, decibels)) : -160
    }

    /// Rounded down to 2 dB steps between the floor and full scale, so the meter stays coarse.
    var coarse: MicrophoneLevel {
        MicrophoneLevel(decibels: (max(Self.floor, decibels) / 2).rounded(.down) * 2)
    }

    /// Where the level sits on the meter: 0 at the floor, 1 at full scale.
    static func fraction(of decibels: Double) -> Double {
        min(1, max(0, (decibels - floor) / -floor))
    }
}

/// Opens the mouth while the input is above the threshold. It closes only once the input falls a fixed step below,
/// so a level hovering at the threshold does not flap.
struct VoiceGate: Sendable, Equatable {
    /// The mouth opens above -36 dB and closes at -43 dB, the values EchoPaw shipped with before the Sensitivity
    /// slider existed.
    static let defaultOpensAt = -36.0
    static let hysteresis = 7.0
    /// The thresholds the Sensitivity slider offers. The default sits in the middle.
    static let thresholds = -60.0 ... -12.0

    var opensAt: Double {
        didSet { opensAt = Self.clamped(opensAt) }
    }
    var closesAt: Double { opensAt - Self.hysteresis }
    private(set) var isOpen = false

    init(opensAt: Double = defaultOpensAt) {
        self.opensAt = Self.clamped(opensAt)
    }

    static func clamped(_ decibels: Double) -> Double {
        decibels.isFinite ? min(thresholds.upperBound, max(thresholds.lowerBound, decibels)) : defaultOpensAt
    }

    /// Returns the new state when this reading changes it, or nil when the mouth stays as it is.
    mutating func update(_ level: MicrophoneLevel) -> Bool? {
        let open = level.decibels > (isOpen ? closesAt : opensAt)
        guard open != isOpen else { return nil }
        isOpen = open
        return open
    }

    /// Closes the mouth. Returns true when it was open, so the caller can report the change.
    mutating func close() -> Bool {
        defer { isOpen = false }
        return isOpen
    }
}

/// Thins meter readings to at most one every 100 ms, and only when the coarse level changes, so the Microphone page
/// redraws at a modest rate.
struct MicrophoneLevelReporter: Sendable {
    static let interval: Duration = .milliseconds(100)
    private var last: MicrophoneLevel?
    private var sentAt: ContinuousClock.Instant?

    /// The coarse reading to show now, or nil to keep the one on screen.
    mutating func report(_ level: MicrophoneLevel, at now: ContinuousClock.Instant) -> MicrophoneLevel? {
        let coarse = level.coarse
        guard coarse != last else { return nil }
        if let sentAt, now < sentAt.advanced(by: Self.interval) { return nil }
        last = coarse
        sentAt = now
        return coarse
    }

    mutating func reset() {
        last = nil
        sentAt = nil
    }
}
