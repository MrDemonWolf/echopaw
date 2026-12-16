//
//  TwitchSignInCodeTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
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

/// Show code and Hide code swap in place, so a click aimed at one must not press the other. Times are injected, and
/// each click is handled as it is made, as a live click is.
@MainActor
@Suite("Twitch sign-in code visibility", .serialized)
struct TwitchSignInCodeVisibilityTests {
    @Test("Fast clicks on Hide code leave the code hidden, however many there are", arguments: 2...6)
    func fastClicksOnHideCode(clicks: Int) throws {
        #expect(try !press(clicks: clicks, startingShown: true))
    }

    @Test("A double click on Show code shows the code once, and mashing ends with it hidden")
    func fastClicksOnShowCode() throws {
        #expect(try press(clicks: 2, startingShown: false), "The second click lands on Hide code and is ignored")
        for clicks in 3...6 {
            #expect(try !press(clicks: clicks, startingShown: false), "\(clicks) fast clicks")
        }
    }

    @Test("A single click, a key press or a VoiceOver press shows and hides the code")
    func deliberatePressesAct() throws {
        #expect(try press(clicks: 1, startingShown: false))
        #expect(try !press(clicks: 1, startingShown: true))
        var isShown = false
        let clickGuard = DoubleClickGuard(currentEvent: { nil }, now: { 1_000 }, doubleClickInterval: { 0.5 })
        TwitchSignInCode.toggleShown(&isShown, clickGuard: clickGuard)
        #expect(isShown)
        TwitchSignInCode.toggleShown(&isShown, clickGuard: clickGuard)
        #expect(!isShown)
    }

    /// Presses the visibility button with one fast burst of `clicks` clicks and returns whether the code is shown.
    private func press(clicks: Int, startingShown: Bool) throws -> Bool {
        var now: TimeInterval = 1_000
        var event: NSEvent?
        let clickGuard = DoubleClickGuard(currentEvent: { event }, now: { now }, doubleClickInterval: { 0.5 })
        var isShown = startingShown
        for count in 1...clicks {
            let click = try #require(NSEvent.mouseEvent(
                with: .leftMouseUp, location: .zero, modifierFlags: [], timestamp: now, windowNumber: 0, context: nil,
                eventNumber: 0, clickCount: count, pressure: 0
            ))
            event = click
            clickGuard.noteHandled(click)
            TwitchSignInCode.toggleShown(&isShown, clickGuard: clickGuard)
            now += 0.2
        }
        return isShown
    }
}

@Suite("Twitch Connect reason")
struct TwitchConnectBlockerTests {
    @Test("A build without a client ID says so first, even during another sign-in")
    func notConfiguredReason() {
        #expect(TwitchConnectBlocker(hasClientID: false, otherSignInActive: false) == .notConfigured)
        #expect(TwitchConnectBlocker(hasClientID: false, otherSignInActive: true) == .notConfigured)
        #expect(TwitchConnectBlocker.notConfigured.reason
                == "This build has no Twitch client ID. Use a build from GitHub, or add one to Config.xcconfig.")
    }

    @Test("With a client ID, the other role's sign-in is the reason")
    func otherSignInReason() {
        #expect(TwitchConnectBlocker(hasClientID: true, otherSignInActive: true) == .otherSignIn)
        #expect(TwitchConnectBlocker.otherSignIn.reason == "Finish or cancel the other sign-in first.")
    }

    @Test("Nothing to fix gives no reason")
    func noReason() {
        #expect(TwitchConnectBlocker(hasClientID: true, otherSignInActive: false) == nil)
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
        let preferences = try TestPreferences()
        let defaults = preferences.defaults
        defer { preferences.remove() }
        var pauses = 0
        let twitch = TwitchConnections(store: FixtureStore(), clientID: "eptestclient", defaults: defaults,
                                       api: .waitingFixture, pollSleep: { _ in
            pauses += 1
            // Let one poll through, then wait as a real sign-in would.
            if pauses > 1 { try await Task.sleep(for: .seconds(3600)) }
        })
        twitch.restore()
        try await waitUntil { twitch.canConnect(.broadcaster) }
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
