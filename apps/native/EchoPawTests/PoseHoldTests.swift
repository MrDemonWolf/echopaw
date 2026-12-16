//
//  PoseHoldTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Testing
@testable import EchoPaw

/// A pose thumbnail shows its pose on the stage preview while a pointer or Space holds it, or while its switch is on
/// for VoiceOver, Voice Control and Full Keyboard Access. Only one pose shows at a time.
@MainActor
@Suite("Pose hold")
struct PoseHoldTests {
    @Test("Showing a pose replaces the pose that was showing")
    func showingReplaces() {
        #expect(CharacterView.heldSlot(nil, showing: .idle, true) == .idle)
        #expect(CharacterView.heldSlot(.idle, showing: .talking, true) == .talking)
    }

    @Test("Letting go of a pose clears it only while it is the one showing")
    func lettingGoClearsOnlyItsOwnPose() {
        #expect(CharacterView.heldSlot(.talking, showing: .talking, false) == nil)
        // A thumbnail that goes away or loses focus lets go late, after another pose took over.
        #expect(CharacterView.heldSlot(.talking, showing: .idleBlink, false) == .talking)
        #expect(CharacterView.heldSlot(nil, showing: .talkingBlink, false) == nil)
    }
}
