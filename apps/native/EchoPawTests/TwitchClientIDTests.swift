//
//  TwitchClientIDTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

/// Every ID here is synthetic. These tests never read the ID built into the host app.
@Suite("Built-in Twitch client ID")
struct TwitchClientIDTests {
    @Test("A trimmed ID of ASCII letters and digits up to 128 bytes is accepted", arguments: [
        ("eptestclient", "eptestclient"),
        (" eptestclient\n", "eptestclient"),
        (String(repeating: "a", count: 128), String(repeating: "a", count: 128)),
    ])
    func acceptsValidID(value: String, expected: String) {
        #expect(TwitchClientID.validated(value) == expected)
    }

    @Test("Empty, unexpanded, placeholder, malformed, oversized and non-string values fail closed", arguments: [
        "", "   ", "$(TWITCH_CLIENT_ID)", "your_twitch_client_id_here", "ep test", "eptést",
        String(repeating: "a", count: 129), 42, nil,
    ] as [(any Sendable)?])
    func rejectsInvalidID(value: (any Sendable)?) {
        #expect(TwitchClientID.validated(value) == nil)
    }

    @Test("The built-in ID wins over the environment variable")
    func builtInIDWins() {
        let resolved = TwitchClientID.resolve(info: ["TWITCH_CLIENT_ID": "eptestclient"],
                                              environment: ["TWITCH_CLIENT_ID": "eptestenv"], allowEnvironment: true)
        #expect(resolved == "eptestclient")
    }

    @Test("Without a built-in ID, the environment variable counts only when allowed")
    func environmentFallback() {
        let info: [String: Any] = ["TWITCH_CLIENT_ID": ""]
        let environment = ["TWITCH_CLIENT_ID": "eptestenv"]
        #expect(TwitchClientID.resolve(info: info, environment: environment, allowEnvironment: true) == "eptestenv")
        #expect(TwitchClientID.resolve(info: info, environment: environment, allowEnvironment: false) == nil)
        #expect(TwitchClientID.resolve(info: ["TWITCH_CLIENT_ID": "$(TWITCH_CLIENT_ID)"], environment: environment,
                                       allowEnvironment: false) == nil)
        #expect(TwitchClientID.resolve(info: nil, environment: [:], allowEnvironment: true) == nil)
    }

    @Test("Only a Debug build reads the environment variable")
    func environmentFallbackIsDebugOnly() {
        #if DEBUG
        #expect(TwitchClientID.allowsEnvironmentFallback)
        #else
        #expect(!TwitchClientID.allowsEnvironmentFallback)
        #endif
    }
}
