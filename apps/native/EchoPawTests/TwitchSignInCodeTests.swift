//
//  TwitchSignInCodeTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

@Suite("Twitch sign-in code row")
struct TwitchSignInCodeTests {
    @Test("A new code starts masked, one bullet per character, and VoiceOver hears only Hidden")
    func newCodeStartsHidden() {
        let display = TwitchSignInCode(code: "WXYZ2345")
        #expect(display.text == "••••••••")
        #expect(display.text.count == display.code.count)
        #expect(!display.text.contains("W"))
        #expect(display.accessibilityValue == "Hidden")
        #expect(display.visibilityTitle == "Show code")
        #expect(display.copyTitle == "Copy code")
    }

    @Test("Show code reveals the code, spelled out for VoiceOver, and Hide code masks it again")
    func showAndHide() {
        var display = TwitchSignInCode(code: "WXYZ2345", isShown: true)
        #expect(display.text == "WXYZ2345")
        #expect(display.accessibilityValue == "W X Y Z 2 3 4 5")
        #expect(display.visibilityTitle == "Hide code")
        display.isShown = false
        #expect(display.text == "••••••••")
        #expect(display.accessibilityValue == "Hidden")
    }

    @Test("Copying keeps the code masked and reads Copied")
    func copyKeepsCodeHidden() {
        let display = TwitchSignInCode(code: "WXYZ2345", isCopied: true)
        #expect(display.copyTitle == "Copied")
        #expect(display.text == "••••••••")
        #expect(display.accessibilityValue == "Hidden")
    }
}

@Suite("Twitch Connect reason")
struct TwitchConnectBlockerTests {
    @Test("A missing or unsaved client ID asks for a saved client ID")
    func clientIDReason() {
        #expect(TwitchConnectBlocker(hasSavedClientID: false, hasUnsavedID: false, otherSignInActive: false) == .clientID)
        #expect(TwitchConnectBlocker(hasSavedClientID: true, hasUnsavedID: true, otherSignInActive: false) == .clientID)
        #expect(TwitchConnectBlocker.clientID.reason == "Save a client ID above to connect.")
    }

    @Test("The other role's sign-in comes first, because it locks the client ID field")
    func otherSignInReason() {
        #expect(TwitchConnectBlocker(hasSavedClientID: true, hasUnsavedID: false, otherSignInActive: true) == .otherSignIn)
        #expect(TwitchConnectBlocker(hasSavedClientID: true, hasUnsavedID: true, otherSignInActive: true) == .otherSignIn)
        #expect(TwitchConnectBlocker.otherSignIn.reason == "Finish or cancel the other sign-in first.")
    }

    @Test("Nothing to fix gives no reason")
    func noReason() {
        #expect(TwitchConnectBlocker(hasSavedClientID: true, hasUnsavedID: false, otherSignInActive: false) == nil)
    }
}

#if DEBUG
private actor FixtureStore: ConnectionSecretStore {
    private var items = [String: Data]()
    func read(_ account: String) -> Data? { items[account] }
    func write(_ data: Data, account: String) { items[account] = data }
    func remove(_ account: String) { items.removeValue(forKey: account) }
}

@MainActor
@Suite("Twitch waiting fixture")
struct TwitchWaitingFixtureTests {
    /// The UI tests rely on this Debug hook, so check that its synthetic code passes the real device flow checks.
    @Test("The Debug fixture reaches the waiting state and keeps it while Twitch says pending")
    func fixtureWaits() async throws {
        let suite = "com.mrdemonwolf.echopaw.tests.twitchfixture." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var pauses = 0
        let twitch = TwitchConnections(store: FixtureStore(), defaults: defaults, api: .waitingFixture,
                                       pollSleep: { _ in
            pauses += 1
            // Let one poll through, then wait as a real sign-in would.
            if pauses > 1 { try await Task.sleep(for: .seconds(3600)) }
        })
        twitch.restore()
        try await waitUntil { twitch.canEditClientID }
        try twitch.saveClientID("eptestclient")
        twitch.connect(.broadcaster)
        try await waitUntil { pauses == 2 }

        guard case .waiting(let code, let url, _) = twitch.state(for: .broadcaster) else {
            Issue.record("Expected the waiting state, got \(twitch.state(for: .broadcaster))")
            return
        }
        #expect(code == TwitchOAuth.waitingFixtureCode)
        #expect(url.host == "www.twitch.tv")
        #expect(twitch.activeSignIn == .broadcaster)
        twitch.cancel(.broadcaster)
        #expect(twitch.state(for: .broadcaster) == .disconnected)
    }

    private func waitUntil(_ predicate: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(1)) }
        try #require(predicate())
    }
}
#endif
