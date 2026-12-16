//
//  MotionTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Observation
import SwiftUI
import Testing
@testable import EchoPaw

/// The one motion rule (design review round 2, B9): 150 ms where movement explains a change, instant with Reduce
/// Motion, and instant for stop and mute even inside a container that animates. CI runs with Reduce Motion on, so the
/// tour never shows the animated path. These tests read the transaction SwiftUI hands the views in a window that is
/// never shown, with Reduce Motion set for the views.
@MainActor
@Suite("Motion", .serialized)
struct MotionTests {
    @Test("The fast duration is the 150 ms design token")
    func fastDuration() {
        #expect(EP.durationFast == 0.15)
        #expect(Motion.fast(reducesMotion: false) == .easeInOut(duration: 0.15))
    }

    @Test("Reduce Motion makes every change instant")
    func reduceMotionIsInstant() {
        #expect(Motion.fast(reducesMotion: true) == nil)
    }

    @Test("A notice change animates for 150 ms, or not at all with Reduce Motion", arguments: [false, true])
    func noticeAnimates(reducesMotion: Bool) async throws {
        let probe = try await TransactionProbe(reducesMotion: reducesMotion)
        defer { probe.close() }
        let seen = try await probe.update { $0.notice = true }
        try #require(seen.content.isSeen, "The notice never updated")
        #expect(seen.content.animation == Motion.fast(reducesMotion: reducesMotion))
    }

    /// The stopped banner appears at once: an Emergency stop that lands in the same update as a notice change, as
    /// when the still-off row clears, must not slide the page.
    enum Change: String, CaseIterable, Sendable {
        case stop, mute
    }

    @Test("Stop and mute stay instant when a notice changes with them", arguments: Change.allCases)
    func stopAndMuteStayInstant(_ change: Change) async throws {
        let probe = try await TransactionProbe(reducesMotion: false)
        defer { probe.close() }
        let seen = try await probe.update { state in
            state.notice = true
            switch change {
            case .stop: state.stopped = true
            case .mute: state.muted = true
            }
        }
        try #require(seen.content.isSeen, "The notice never updated")
        #expect(seen.content.animation == nil)
    }

    /// Mute keeps the page instant, but the mute symbol still plays its Replace effect, as the review asked.
    @Test("A replacing symbol still animates inside an instant mute")
    func symbolReplacesInsideMute() async throws {
        let probe = try await TransactionProbe(reducesMotion: false)
        defer { probe.close() }
        let seen = try await probe.update { state in
            state.muted = true
            state.symbol = "speaker.slash"
        }
        try #require(seen.symbol.isSeen, "The symbol never updated")
        #expect(seen.symbol.animation == Motion.fast(reducesMotion: false))
    }
}

@MainActor
@Observable
private final class MotionState {
    var notice = false
    var stopped = false
    var muted = false
    var symbol = "speaker.wave.2"
}

/// The animation one view saw in the first update after a change, if that view updated at all. Later updates, such
/// as the frames of a running animation, carry no animation of their own, so only the first counts.
private struct SeenAnimation {
    var isSeen = false
    var animation: Animation?

    mutating func note(_ transaction: Transaction) {
        guard !isSeen else { return }
        isSeen = true
        animation = transaction.animation
    }
}

/// What the views saw in the last update. Not observed, so recording into it never asks for another update.
@MainActor
private final class SeenTransactions {
    var content = SeenAnimation()
    var symbol = SeenAnimation()
    /// The Reduce Motion setting the views read.
    var reducesMotion: Bool?
}

/// A container shaped like the Dashboard's: guards for stop and mute inside the notice animation, and a symbol with its
/// own Replace animation inside that.
private struct MotionProbeView: View {
    let state: MotionState
    let seen: SeenTransactions
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let _ = seen.reducesMotion = reducesMotion
        VStack {
            Text(state.notice ? "Notice" : "No notice")
                .transaction { seen.content.note($0) }
            Text(state.stopped ? "Stopped" : "Live")
            Text(state.muted ? "Muted" : "On")
            Image(systemName: state.symbol)
                .transaction { seen.symbol.note($0) }
                .motion(value: state.symbol)
        }
        .withoutMotion(when: state.stopped)
        .withoutMotion(when: state.muted)
        .motion(value: state.notice)
    }
}

@MainActor
private struct TransactionProbe {
    let state = MotionState()
    private let seen = SeenTransactions()
    private let window: NSWindow

    /// Sets Reduce Motion for the views, so the result does not depend on the Mac's own setting. CI runs with it on.
    init(reducesMotion: Bool) async throws {
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 160), styleMask: [.titled],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: MotionProbeView(state: state, seen: seen)
            .environment(\._accessibilityReduceMotion, reducesMotion))
        try await settle()
        try #require(seen.reducesMotion == reducesMotion, "The views did not take the Reduce Motion setting")
    }

    /// Applies `change` in one update and returns what the views saw for it.
    func update(_ change: (MotionState) -> Void) async throws -> (content: SeenAnimation, symbol: SeenAnimation) {
        seen.content = SeenAnimation()
        seen.symbol = SeenAnimation()
        change(state)
        try await settle()
        return (seen.content, seen.symbol)
    }

    func close() {
        window.contentView = nil
        window.close()
    }

    private func settle() async throws {
        for _ in 0..<3 {
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
