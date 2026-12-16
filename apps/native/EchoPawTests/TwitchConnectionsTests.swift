//
//  TwitchConnectionsTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

private actor TwitchTestStore: ConnectionSecretStore {
    private var items = [String: Data]()
    private(set) var reads = 0
    func read(_ account: String) -> Data? {
        reads += 1
        return items[account]
    }
    func write(_ data: Data, account: String) { items[account] = data }
    func remove(_ account: String) { items.removeValue(forKey: account) }
}

@MainActor
private final class TwitchTestServer {
    var replies = [(Int, String)]()
    var requests = [URLRequest]()
    var pauses = [Double]()
    var time = Date.now
    var waitForRequest: CheckedContinuation<Void, Never>?
    var suspendedEndpoint: String?

    let challenge = #"{"device_code":"fixture-device","user_code":"FROST","verification_uri":"https://www.twitch.tv/activate?device-code=FROST","interval":5,"expires_in":60}"#
    let tokens = #"{"access_token":"access-fixture","refresh_token":"refresh+fixture"}"#
    func identity(_ id: String, bot: Bool = false, client: String = "fixtureClient") -> String {
        let scopes = bot ? #"["user:read:chat"]"# : "[]"
        return #"{"client_id":"\#(client)","user_id":"\#(id)","login":"user\#(id)","scopes":\#(scopes),"expires_in":6000}"#
    }

    func account(client: String = "fixtureClient") -> Data {
        Data(#"{"clientID":"\#(client)","userID":"202","tokens":\#(tokens)}"#.utf8)
    }

    var api: TwitchOAuth {
        TwitchOAuth { request in
            self.requests.append(request)
            #expect(request.url?.host == "id.twitch.tv")
            guard !self.replies.isEmpty else { throw URLError(.badServerResponse) }
            let (status, json) = self.replies.removeFirst()
            if let endpoint = self.suspendedEndpoint, request.url?.lastPathComponent == endpoint {
                self.suspendedEndpoint = nil
                await withCheckedContinuation { self.waitForRequest = $0 }
            }
            return (Data(json.utf8), HTTPURLResponse(url: try #require(request.url), statusCode: status,
                                                     httpVersion: nil, headerFields: nil)!)
        }
    }

    func model(_ store: TwitchTestStore, defaults: UserDefaults, clientID: String? = "fixtureClient") -> TwitchConnections {
        TwitchConnections(store: store, clientID: clientID, defaults: defaults, api: api, now: { self.time }) { seconds in
            self.pauses.append(seconds)
            self.time.addTimeInterval(seconds)
        }
    }
}

@MainActor
struct TwitchConnectionsTests {
    private func waitUntil(_ predicate: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(1)) }
        try #require(predicate())
    }

    @Test func publicDeviceFlowWaitsForConsentAndKeepsRolesSeparate() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TwitchTestStore()
        let server = TwitchTestServer()
        let model = server.model(store, defaults: defaults)
        model.restore()
        try await waitUntil { model.canConnect(.broadcaster) }
        #expect(server.requests.isEmpty)
        server.replies = [(200, server.challenge), (400, #"{"message":"authorization_pending"}"#),
                          (400, #"{"error":"slow_down"}"#), (200, server.tokens), (200, server.identity("101"))]
        model.connect(.broadcaster)
        model.connect(.bot)
        try await waitUntil { model.state(for: .broadcaster) == .connected(login: "user101") }
        #expect(server.pauses == [5, 5, 10])
        #expect(server.requests.map { $0.url?.lastPathComponent } == ["device", "token", "token", "token", "validate"])
        #expect(String(decoding: server.requests[0].httpBody ?? Data(), as: UTF8.self) == "client_id=fixtureClient&scopes=")
        #expect(server.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer access-fixture")
        #expect(model.state(for: .bot) == .disconnected)

        server.replies = [(200, server.challenge), (200, server.tokens), (200, server.identity("101", bot: true))]
        model.connect(.bot)
        try await waitUntil { model.state(for: .bot) == .problem(TwitchAuthError.duplicate.rawValue) }
        #expect(await store.read(TwitchRole.bot.account) == nil)
        server.replies = [(200, server.challenge), (200, server.tokens), (200, server.identity("202", bot: true))]
        model.connect(.bot)
        try await waitUntil { model.state(for: .bot) == .connected(login: "user202") }
        #expect(await store.read(TwitchRole.broadcaster.account) != nil)
        #expect(await store.read(TwitchRole.bot.account) != nil)
    }

    @Test func restoreRefreshesOnceAndPreservesRotationAcrossNetworkFailure() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TwitchTestStore()
        let server = TwitchTestServer()
        let model = server.model(store, defaults: defaults)
        model.restore()
        try await waitUntil { model.canConnect(.bot) }
        server.replies = [(200, server.challenge), (200, server.tokens), (200, server.identity("202", bot: true))]
        model.connect(.bot)
        try await waitUntil { model.hasSavedAccount(.bot) }

        let restored = server.model(store, defaults: defaults)
        server.replies = [(401, "{}"), (200, #"{"access_token":"rotated-access","refresh_token":"rotated-refresh"}"#), (503, "{}")]
        restored.restore()
        restored.restore()
        try await waitUntil { restored.state(for: .bot) == .problem(TwitchAuthError.service.rawValue) }
        #expect(restored.hasSavedAccount(.bot))
        let request = try #require(server.requests.first { String(decoding: $0.httpBody ?? Data(), as: UTF8.self).contains("refresh_token=") })
        #expect(String(decoding: request.httpBody ?? Data(), as: UTF8.self).contains("refresh_token=refresh%2Bfixture"))

        server.replies = [(200, server.identity("202", bot: true))]
        restored.retryValidation(.bot)
        try await waitUntil { restored.state(for: .bot) == .connected(login: "user202") }
        #expect(server.requests.last?.value(forHTTPHeaderField: "Authorization") == "Bearer rotated-access")
        server.replies = [(200, "")]
        restored.disconnect(.bot)
        try await waitUntil { restored.state(for: .bot) == .disconnected }
        #expect(server.requests.last?.url?.lastPathComponent == "revoke")
        #expect(await store.read(TwitchRole.bot.account) == nil)
    }

    @Test func cancellationRejectsLateChallengeAndBlocksUntrustedActivationURL() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TwitchTestStore()
        let server = TwitchTestServer()
        let model = server.model(store, defaults: defaults)
        model.restore()
        try await waitUntil { model.canConnect(.bot) }
        server.suspendedEndpoint = "device"
        server.replies = [(200, server.challenge)]
        model.connect(.bot)
        try await waitUntil { server.waitForRequest != nil }
        model.cancel(.bot)
        server.waitForRequest?.resume()
        server.replies = [(200, server.challenge.replacingOccurrences(of: "www.twitch.tv", with: "example.invalid"))]
        model.connect(.broadcaster)
        try await waitUntil { model.state(for: .broadcaster) == .problem(TwitchAuthError.service.rawValue) }
        #expect(model.state(for: .bot) == .disconnected)
        #expect(server.requests.count == 2)
        #expect(await store.read(TwitchRole.bot.account) == nil)

        server.replies = [(200, server.challenge), (200, server.tokens), (200, server.identity("202"))]
        model.connect(.bot)
        try await waitUntil { model.state(for: .bot) == .problem(TwitchAuthError.invalidGrant.rawValue) }
        #expect(await store.read(TwitchRole.bot.account) == nil)
    }

    @Test func resetDrainsARefreshWithoutDiscardingItsReturnedToken() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TwitchTestStore()
        let server = TwitchTestServer()
        await store.write(server.account(), account: TwitchRole.bot.account)
        let model = server.model(store, defaults: defaults, clientID: "fixtureClient")
        server.replies = [(401, "{}"), (200, #"{"access_token":"rotated-access","refresh_token":"rotated-refresh"}"#)]
        server.suspendedEndpoint = "token"
        defer { server.waitForRequest?.resume() }
        model.restore()
        try await waitUntil { server.waitForRequest != nil && model.canConnect(.broadcaster) }

        let reset = Task { await model.prepareForReset() }
        try await waitUntil { !model.canConnect(.broadcaster) }
        let pending = server.waitForRequest
        server.waitForRequest = nil
        pending?.resume()
        await reset.value

        let saved = try #require(await store.read(TwitchRole.bot.account))
        #expect(String(decoding: saved, as: UTF8.self).contains("rotated-refresh"))
        #expect(server.requests.map { $0.url?.lastPathComponent } == ["validate", "token"])
    }

    @Test func deniedAndExpiredCodesCanRetryAndRevokedRefreshEndsSession() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TwitchTestStore()
        let server = TwitchTestServer()
        let model = server.model(store, defaults: defaults)
        model.restore()
        try await waitUntil { model.canConnect(.bot) }
        server.replies = [(200, server.challenge), (403, #"{"error":"access_denied"}"#)]
        model.connect(.bot)
        try await waitUntil { model.state(for: .bot) == .problem(TwitchAuthError.denied.rawValue) }
        let shortLived = server.challenge.replacingOccurrences(of: #""expires_in":60"#, with: #""expires_in":5"#)
        server.replies = [(200, shortLived)]
        model.connect(.bot)
        try await waitUntil { model.state(for: .bot) == .problem(TwitchAuthError.expired.rawValue) }
        #expect(server.requests.count == 3)

        server.replies = [(200, server.challenge), (200, server.tokens), (200, server.identity("202", bot: true))]
        model.connect(.bot)
        try await waitUntil { model.hasSavedAccount(.bot) }
        server.replies = [(401, "{}"), (400, #"{"error":"Bad Request","status":400,"message":"Invalid refresh token"}"#)]
        model.retryValidation(.bot)
        try await waitUntil { model.state(for: .bot) == .problem(TwitchAuthError.invalidRefresh.rawValue) }
        #expect(await store.read(TwitchRole.bot.account) == nil)
        #expect(model.canConnect(.bot))
    }

    @Test func deviceRefusalShowsTwitchReasonAndOnlyInvalidClientAsksForClientID() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TwitchTestStore()
        let server = TwitchTestServer()
        let model = server.model(store, defaults: defaults)
        model.restore()
        try await waitUntil { model.canConnect(.broadcaster) }
        server.replies = [(400, #"{"status":400,"message":"missing scopes"}"#)]
        model.connect(.broadcaster)
        try await waitUntil { model.state(for: .broadcaster) == .problem("Twitch rejected the request: “missing scopes”.") }
        #expect(model.canConnect(.broadcaster))

        server.replies = [(400, #"{"status":400,"message":"invalid client"}"#)]
        model.connect(.broadcaster)
        try await waitUntil { model.state(for: .broadcaster) == .problem(TwitchAuthError.clientID.rawValue) }
        #expect(await store.read(TwitchRole.broadcaster.account) == nil)
    }

    @Test func legacyPastedClientIDIsClearedAndIgnored() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("eptestold", forKey: TwitchConnections.legacyClientIDKey)
        let model = TwitchTestServer().model(TwitchTestStore(), defaults: defaults, clientID: "eptestclient")
        #expect(defaults.object(forKey: TwitchConnections.legacyClientIDKey) == nil)
        #expect(model.clientID == "eptestclient")
    }

    @Test func noBuiltInClientIDKeepsConnectOffAndLeavesSavedAccountsAlone() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TwitchTestStore()
        let server = TwitchTestServer()
        await store.write(server.account(), account: TwitchRole.bot.account)
        let model = server.model(store, defaults: defaults, clientID: nil)
        model.restore()
        model.connect(.broadcaster)
        model.retryValidation(.bot)
        for _ in 0..<20 { await Task.yield() }

        #expect(model.clientID == nil)
        for role in TwitchRole.allCases {
            #expect(model.state(for: role) == .disconnected)
            #expect(!model.canConnect(role))
            #expect(!model.hasSavedAccount(role))
        }
        #expect(model.activeSignIn == nil)
        #expect(server.requests.isEmpty)
        #expect(await store.reads == 0)
        #expect(await store.read(TwitchRole.bot.account) == server.account())
    }

    @Test func accountFromAnotherClientIDShowsDisconnected() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TwitchTestStore()
        let server = TwitchTestServer()
        await store.write(server.account(client: "eptestold"), account: TwitchRole.bot.account)
        let model = server.model(store, defaults: defaults)
        server.replies = [(200, "")]
        model.restore()
        try await waitUntil { model.state(for: .bot) == .disconnected }

        #expect(await store.read(TwitchRole.bot.account) == nil)
        #expect(!model.hasSavedAccount(.bot))
        #expect(model.canConnect(.bot))
        #expect(server.requests.map { $0.url?.lastPathComponent } == ["revoke"])
        let body = String(decoding: server.requests.first?.httpBody ?? Data(), as: UTF8.self)
        #expect(body.contains("client_id=eptestold"))
        #expect(body.contains("token=access-fixture"))
    }

    @Test func validatedTokenFromAnotherClientShowsDisconnected() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TwitchTestStore()
        let server = TwitchTestServer()
        await store.write(server.account(), account: TwitchRole.bot.account)
        let model = server.model(store, defaults: defaults)
        server.replies = [(200, server.identity("202", bot: true, client: "eptestother")), (200, "")]
        model.restore()
        try await waitUntil { model.state(for: .bot) == .disconnected }

        #expect(await store.read(TwitchRole.bot.account) == nil)
        #expect(!model.hasSavedAccount(.bot))
        #expect(server.requests.map { $0.url?.lastPathComponent } == ["validate", "revoke"])
        let body = String(decoding: server.requests.last?.httpBody ?? Data(), as: UTF8.self)
        #expect(body.contains("client_id=eptestother"))
    }
}

@MainActor
@Suite("Twitch error mapping")
struct TwitchOAuthErrorTests {
    private func api(_ status: Int, _ body: String) -> TwitchOAuth {
        TwitchOAuth { request in
            let url = try #require(request.url)
            let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
            return (Data(body.utf8), response)
        }
    }

    @Test("Only Twitch's invalid-client reply asks for a new Client ID", arguments: [
        (400, #"{"status":400,"message":"invalid client"}"#),
        (403, #"{"status":403,"message":"Invalid Client"}"#),
    ])
    func invalidClientAsksForClientID(status: Int, body: String) async {
        await #expect(throws: TwitchAuthError.clientID) {
            try await api(status, body).device(clientID: "fixtureClient", role: .broadcaster)
        }
        await #expect(throws: TwitchAuthError.clientID) {
            try await api(status, body).poll(clientID: "fixtureClient", role: .broadcaster, code: "fixture-device")
        }
    }

    @Test("Revoke reads Twitch's documented unknown-client reply as a Client ID problem")
    func revokeUnknownClient() async {
        await #expect(throws: TwitchAuthError.clientID) {
            try await api(404, #"{"status":404,"message":"client does not exist"}"#)
                .revoke(clientID: "fixtureClient", token: "access-fixture")
        }
    }

    @Test("Other sign-in refusals keep Twitch's reason instead of blaming the Client ID", arguments: [
        (400, #"{"status":400,"message":"missing scopes"}"#, TwitchAuthError.rejected(status: 400, reason: "missing scopes")),
        (403, #"{"error":"Forbidden"}"#, .rejected(status: 403, reason: "Forbidden")),
        (404, "", .rejected(status: 404, reason: nil)),
        (400, "not json", .rejected(status: 400, reason: nil)),
    ])
    func deviceRefusalKeepsReason(status: Int, body: String, expected: TwitchAuthError) async {
        await #expect(throws: expected) {
            try await api(status, body).device(clientID: "fixtureClient", role: .broadcaster)
        }
    }

    @Test("Token refusals keep Twitch's reason instead of a connection error")
    func tokenRefusalKeepsReason() async {
        await #expect(throws: TwitchAuthError.rejected(status: 400, reason: "invalid scope")) {
            try await api(400, #"{"status":400,"message":"invalid scope"}"#)
                .poll(clientID: "fixtureClient", role: .bot, code: "fixture-device")
        }
        await #expect(throws: TwitchAuthError.rejected(status: 400, reason: "missing client secret")) {
            try await api(400, #"{"status":400,"message":"missing client secret"}"#)
                .refresh(clientID: "fixtureClient", token: "refresh+fixture")
        }
    }

    @Test("A reason that echoes the device code, refresh token or access token is never shown")
    func reasonNeverEchoesSecrets() async {
        await #expect(throws: TwitchAuthError.rejected(status: 400, reason: nil)) {
            try await api(400, #"{"message":"code fixture-device was refused"}"#)
                .poll(clientID: "fixtureClient", role: .bot, code: "fixture-device")
        }
        await #expect(throws: TwitchAuthError.rejected(status: 400, reason: nil)) {
            try await api(400, #"{"message":"refresh+fixture is not valid"}"#)
                .refresh(clientID: "fixtureClient", token: "refresh+fixture")
        }
        // "access-fixture" has no digits and is short, so only the secret check can hide it.
        let echoesAccessToken = #"{"message":"access-fixture is not valid"}"#
        await #expect(throws: TwitchAuthError.rejected(status: 400, reason: nil)) {
            try await api(400, echoesAccessToken).revoke(clientID: "fixtureClient", token: "access-fixture")
        }
        await #expect(throws: TwitchAuthError.rejected(status: 400, reason: nil)) {
            _ = try await api(400, echoesAccessToken).validate("access-fixture")
        }
    }

    @Test("Twitch's reason is cleaned and loses token-shaped words", arguments: [
        (#"{"message":"bad\nscope\u202e list"}"#, "bad scope list"),
        (#"{"message":"token abcdefghijklmnopqrstuvwxyz0123 and a1b2c3d4e5f6 refused"}"#, "token and refused"),
        // A 24-letter word goes even without digits, and an 11-character word with digits stays.
        (#"{"message":"scope abcdefghijklmnopqrstuvwx and a1b2c3d4e5f refused"}"#, "scope and a1b2c3d4e5f refused"),
    ])
    func reasonIsSanitized(body: String, expected: String) async {
        await #expect(throws: TwitchAuthError.rejected(status: 400, reason: expected)) {
            try await api(400, body).device(clientID: "fixtureClient", role: .broadcaster)
        }
    }

    @Test("A long reason is cut to 80 characters")
    func longReasonIsBounded() async throws {
        let body = #"{"message":"\#(String(repeating: "scope ", count: 40))"}"#
        let error = await #expect(throws: TwitchAuthError.self) {
            try await api(400, body).device(clientID: "fixtureClient", role: .broadcaster)
        }
        guard case .rejected(status: 400, reason: let reason?) = try #require(error) else {
            Issue.record("Expected a rejected error with a reason, got \(String(describing: error))")
            return
        }
        #expect(reason.count == 80)
        #expect(reason.hasSuffix("…"))
    }
}
