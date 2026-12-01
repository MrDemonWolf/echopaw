//
//  ProviderKeysTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

@MainActor
struct ProviderKeysTests {
    private let accepted = ProviderKeyVerification { _ in 200 }

    @Test func savesReplacesRestoresAndRemovesEachKeyIndependently() async throws {
        let store = TestStore()
        let keys = ProviderKeys(store: store, verification: accepted)
        await keys.reload()
        #expect(keys.status(for: .openAI) == "No key saved")
        #expect(await store.reads == 0)

        try await keys.save(" trimmed-test-value\n", for: .openAI)
        #expect(await store.read("api-key.openAI") == Data("trimmed-test-value".utf8))
        try await keys.save("replacement-test-value", for: .openAI)
        try await keys.save("google-test-value", for: .gemini)
        try await keys.save("eleven-test-value", for: .elevenLabs)

        let reopened = ProviderKeys(store: store, verification: accepted)
        await reopened.reload()
        #expect(KeyProvider.allCases.allSatisfy { reopened.isSaved($0) })
        #expect(await store.read("api-key.openAI") == Data("replacement-test-value".utf8))
        try await reopened.remove(.openAI)
        try await reopened.remove(.openAI)
        #expect(!reopened.isSaved(.openAI))
        #expect(reopened.isSaved(.elevenLabs))
        #expect(await store.read("api-key.gemini") == Data("google-test-value".utf8))
        #expect(await store.read("api-key.openAI") == nil)
    }

    @Test(arguments: [" \t\n", "key with spaces", "two\r\nlines", "key\u{0}here"])
    func invalidPastePreservesSavedKey(_ input: String) async throws {
        let store = TestStore()
        let keys = ProviderKeys(store: store, verification: accepted)
        try await keys.save("previous-test-value", for: .openAI)
        await #expect(throws: CredentialError.invalidKey) { try await keys.save(input, for: .openAI) }
        #expect(await store.read("api-key.openAI") == Data("previous-test-value".utf8))
        #expect(keys.isSaved(.openAI))
    }

    @Test func surfacesStoreFailuresAndRecoversWithoutOverwritingKey() async throws {
        let store = TestStore()
        let keys = ProviderKeys(store: store, verification: accepted)
        try await keys.save("kept-test-value", for: .elevenLabs)
        await store.setUnavailable(true)
        await keys.reload()
        #expect(keys.status(for: .elevenLabs) == "Keychain unavailable")
        await #expect(throws: CredentialError.keychainUnavailable) { try await keys.save("new-test-value", for: .elevenLabs) }
        await #expect(throws: CredentialError.keychainUnavailable) { try await keys.remove(.elevenLabs) }
        await store.setUnavailable(false)
        await keys.reload()
        #expect(keys.isSaved(.elevenLabs))
        #expect(await store.read("api-key.elevenLabs") == Data("kept-test-value".utf8))
    }

    @Test func delayedLookupCannotHideANewerSave() async throws {
        let store = TestStore()
        let keys = ProviderKeys(store: store, verification: accepted)
        await store.delayNextLookup()
        let reload = Task { await keys.reload() }
        let deadline = ContinuousClock.now + .seconds(2)
        while await !store.waiting && ContinuousClock.now < deadline { await Task.yield() }
        try #require(await store.waiting)
        try await keys.save("new-test-value", for: .openAI)
        await store.finishLookup()
        await reload.value
        #expect(keys.isSaved(.openAI))
    }

    @Test func providerChecksUseOnlyReadEndpointsAndProviderSpecificHeaders() async throws {
        let verification = ProviderKeyVerification { request in
            #expect(request.httpMethod == "GET")
            #expect(request.httpBody == nil)
            switch request.url?.host {
            case "api.openai.com":
                #expect(request.url?.absoluteString == "https://api.openai.com/v1/models")
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sample-openai")
                #expect(request.value(forHTTPHeaderField: "xi-api-key") == nil)
            case "api.elevenlabs.io":
                #expect(request.url?.absoluteString == "https://api.elevenlabs.io/v2/voices?page_size=1")
                #expect(request.value(forHTTPHeaderField: "xi-api-key") == "sample-elevenlabs")
                #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            case "generativelanguage.googleapis.com":
                #expect(request.url?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/models?pageSize=1")
                #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "sample-gemini")
                #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
                #expect(request.value(forHTTPHeaderField: "xi-api-key") == nil)
            default: Issue.record("Unexpected verification destination.")
            }
            return 200
        }
        let keys = ProviderKeys(store: TestStore(), verification: verification)
        try await keys.save(" sample-openai\n", for: .openAI)
        try await keys.save("sample-elevenlabs", for: .elevenLabs)
        try await keys.save("sample-gemini", for: .gemini)
    }

    @Test func rejectedGoogleKeyKeepsThePreviousKey() async throws {
        let store = TestStore()
        let keys = ProviderKeys(store: store, verification: ProviderKeyVerification { request in
            request.value(forHTTPHeaderField: "x-goog-api-key") == "old-google-fixture" ? 200 : 400
        })
        try await keys.save("old-google-fixture", for: .gemini)
        await #expect(throws: KeyVerificationError.rejected(.gemini)) {
            try await keys.save("new-google-fixture", for: .gemini)
        }
        #expect(await store.read("api-key.gemini") == Data("old-google-fixture".utf8))
    }

    #if DEBUG
    @Test func stoppedSessionRejectsLateBrainReplyAndNeedsAnotherExplicitRequest() async throws {
        let store = TestStore()
        let gate = SuspendedReply()
        let keys = ProviderKeys(store: store, verification: accepted, rehearsal: BrainRehearsal { _ in
            await gate.wait()
            return (Data(), 503)
        })
        let domain = "EchoPaw.BrainTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let session = PreviewSession(preferences: defaults,
                                     characterStorage: FileManager.default.temporaryDirectory.appending(path: domain))
        session.onEmergencyStop = { keys.clearBrainCheck() }
        try await keys.save("google-fixture", for: .gemini)
        let active = try #require(keys.tryBrain(.gemini, model: .flashLite, session: session))
        #expect(keys.tryBrain(.gemini, model: .flashLite, session: session) == nil)
        let deadline = ContinuousClock.now + .seconds(3)
        while await !gate.started && ContinuousClock.now < deadline { await Task.yield() }
        try #require(await gate.started)
        session.emergencyStop()
        #expect(keys.tryBrain(.gemini, model: .flashLite, session: session) == nil)
        session.resume()
        await gate.finish()
        await active.value
        #expect(keys.brainCheck == .idle)
        #expect(await store.reads == 1)
    }
    #endif

    @Test(arguments: [301, 401, 403, 429, 500])
    func unsuccessfulCheckPreservesExistingKey(_ status: Int) async throws {
        let store = TestStore()
        let keys = ProviderKeys(store: store, verification: ProviderKeyVerification { request in
            request.value(forHTTPHeaderField: "Authorization") == "Bearer first-fixture" ? 200 : status
        })
        try await keys.save("first-fixture", for: .openAI)
        await #expect(throws: KeyVerificationError.self) { try await keys.save("rejected-fixture", for: .openAI) }
        #expect(keys.isSaved(.openAI))
        #expect(await store.read("api-key.openAI") == Data("first-fixture".utf8))
    }

    @Test func cancellationBeforeCommitNeverWritesTheKey() async throws {
        let store = TestStore()
        let keys = ProviderKeys(store: store, verification: ProviderKeyVerification { _ in
            try await Task.sleep(for: .seconds(60))
            return 200
        })
        await keys.reload()
        let save = Task { try await keys.save("cancelled-fixture", for: .elevenLabs) }
        let deadline = ContinuousClock.now + .seconds(2)
        while keys.state(for: .elevenLabs) != .verifying, ContinuousClock.now < deadline { await Task.yield() }
        save.cancel()
        await #expect(throws: CancellationError.self) { try await save.value }
        #expect(keys.state(for: .elevenLabs) == .absent)
        #expect(await store.read("api-key.elevenLabs") == nil)
    }

    private actor SuspendedReply {
        private var continuation: CheckedContinuation<Void, Never>?
        var started: Bool { continuation != nil }
        func wait() async { await withCheckedContinuation { continuation = $0 } }
        func finish() {
            continuation?.resume()
            continuation = nil
        }
    }

    private actor TestStore: ConnectionSecretStore {
        struct TestError: Error {}
        private var items: [String: Data] = [:]
        private var unavailable = false
        private(set) var reads = 0
        private var delayed = false
        private var lookup: CheckedContinuation<Void, Never>?
        var waiting: Bool { lookup != nil }

        func setUnavailable(_ value: Bool) { unavailable = value }
        func delayNextLookup() { delayed = true }
        func finishLookup() {
            lookup?.resume()
            lookup = nil
        }
        func read(_ account: String) -> Data? {
            reads += 1
            return items[account]
        }
        func contains(_ account: String) async throws -> Bool {
            guard !unavailable else { throw TestError() }
            let exists = items[account] != nil
            if delayed {
                delayed = false
                await withCheckedContinuation { lookup = $0 }
            }
            return exists
        }
        func write(_ data: Data, account: String) throws {
            guard !unavailable else { throw TestError() }
            items[account] = data
        }
        func remove(_ account: String) throws {
            guard !unavailable else { throw TestError() }
            items.removeValue(forKey: account)
        }
    }
}
