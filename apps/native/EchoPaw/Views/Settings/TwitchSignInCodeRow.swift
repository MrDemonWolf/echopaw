//
//  TwitchSignInCodeRow.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI

/// What the sign-in code row shows. The code starts masked because a display capture or screen share could show it
/// to viewers. "Open Twitch to approve" already carries the code, so most sign-ins never need to reveal it.
struct TwitchSignInCode: Equatable {
    let code: String
    var isShown = false
    var isCopied = false

    /// One bullet per character, so the monospaced row keeps its width when the code is shown.
    var text: String { isShown ? code : String(repeating: "•", count: code.count) }
    /// VoiceOver hears "Hidden" while the code is masked, never the code. Once shown, the spaces make VoiceOver
    /// read the code one character at a time.
    var accessibilityValue: String { isShown ? code.map(String.init).joined(separator: " ") : "Hidden" }
    var visibilityTitle: String { isShown ? "Hide code" : "Show code" }
    /// Stays "Copied" until a new code arrives, with no timer.
    var copyTitle: String { isCopied ? "Copied" : "Copy code" }

    /// A press of Show code or Hide code. The button swaps its title in place, so it goes through the double click
    /// guard with showing as the direction to hold back: a double click on Hide code never shows the code again where
    /// a display capture could put it on stream, and mashing the button always ends with the code hidden.
    @MainActor static func toggleShown(_ isShown: inout Bool, clickGuard: DoubleClickGuard = .shared) {
        clickGuard.run(turnsOff: isShown) { isShown.toggle() }
    }
}

/// The Twitch device code, hidden until the streamer chooses Show code. Copy code works while it is hidden.
/// Key this view by the code with `.id(code)`, so each sign-in starts hidden with Copy code reset.
/// It does not rely on `.privacySensitive()`, which does not redact a captured window.
struct TwitchSignInCodeRow: View {
    let code: String
    @State private var showsCode = false
    @State private var copied = false

    private var display: TwitchSignInCode { TwitchSignInCode(code: code, isShown: showsCode, isCopied: copied) }

    var body: some View {
        LabeledContent {
            Button(display.visibilityTitle) { TwitchSignInCode.toggleShown(&showsCode) }
            Button(display.copyTitle) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code, forType: .string)
                copied = true
                AccessibilityNotification.Announcement("Code copied").post()
            }
        } label: {
            VStack(alignment: .leading, spacing: EP.space1) {
                Text("Sign-in code")
                codeText
            }
            .accessibilityElement(children: .ignore)
            // Measured 2026-12-16: without a role this group reaches macOS as AXUnknown with no AXValue, so
            // VoiceOver and XCUITest never get "Hidden". As static text, the value comes through.
            .accessibilityAddTraits(.isStaticText)
            .accessibilityLabel("Sign-in code")
            .accessibilityValue(display.accessibilityValue)
            .accessibilityIdentifier("twitch.signInCode")
        }
        // Leaving the page or the waiting state hides the code again.
        .onDisappear { showsCode = false }
    }

    /// Text selection is on only while the code is shown.
    @ViewBuilder private var codeText: some View {
        let text = Text(display.text).font(.system(.title3, design: .monospaced))
        if showsCode {
            text.textSelection(.enabled)
        } else {
            text.textSelection(.disabled)
        }
    }
}
