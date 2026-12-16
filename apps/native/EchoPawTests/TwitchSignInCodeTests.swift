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

