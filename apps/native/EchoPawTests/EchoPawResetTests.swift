//
//  EchoPawResetTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-01.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing
@testable import EchoPaw

@MainActor
struct EchoPawResetTests {
    @Test func resetClearsAllProviderKeysBothTwitchRolesAndOnlyItsOwnPreferences() async throws {
        let service = "com.mrdemonwolf.echopaw.tests.reset." + UUID().uuidString
        let ownPreferences = try TestPreferences()
        let neighborStorage = try TestPreferences()
        let domain = ownPreferences.domain
        let preferences = ownPreferences.defaults
        let neighborPreferences = neighborStorage.defaults
        let store = KeychainSecretStore(service: service)
        let neighbor = KeychainSecretStore(service: service + ".neighbor")
        defer {
            ownPreferences.remove()
            neighborStorage.remove()
        }

        preferences.set(true, forKey: "onboardingCompleted")
        preferences.set(2, forKey: "onboardingStep")
        preferences.set(true, forKey: "onboardingWolfPlayed")
        preferences.set(Data("checklist-fixture".utf8), forKey: "advancedSetupProgress")
        preferences.set("ep-test-output", forKey: "outputDeviceUID")
        preferences.set("Fixture Headphones", forKey: "outputDeviceName")
        preferences.set("dark", forKey: "windowAppearance")
        neighborPreferences.set(true, forKey: "onboardingCompleted")
        let verification = ProviderKeyVerification { _ in 200 }
        let keys = ProviderKeys(store: store, verification: verification)
        let twitch = TwitchConnections(store: store, clientID: "fixtureClient", defaults: preferences)
        let reset = EchoPawReset(preferences: preferences, domain: domain, keys: keys, twitch: twitch) {
            try await store.removeConnectionCredentials()
        }
        var didStop = false
        do {
            try await keys.save("openai-fixture", for: .openAI)
            try await keys.save("elevenlabs-fixture", for: .elevenLabs)
            try await keys.save("gemini-fixture", for: .gemini)
            for role in TwitchRole.allCases {
                try await store.write(Data("token-pair-fixture".utf8), account: role.account)
            }
            try await neighbor.write(Data("unrelated-fixture".utf8), account: TwitchRole.bot.account)
            try await reset.run { didStop = true }
        } catch {
            try? await store.removeConnectionCredentials()
            try? await neighbor.removeConnectionCredentials()
            throw error
        }

        #expect(didStop)
        // Reset clears everything, then picks the starter wolf so a saved pack does not come back.
        #expect(preferences.persistentDomain(forName: domain)?.keys.sorted() == ["useSampleCharacter"])
        #expect(preferences.bool(forKey: "useSampleCharacter"))
        #expect(neighborPreferences.bool(forKey: "onboardingCompleted"))
        for role in TwitchRole.allCases {
            #expect(try await store.read(role.account) == nil)
        }
        let reopened = ProviderKeys(store: store, verification: verification)
        await reopened.reload()
        #expect(reopened.state(for: .openAI) == .absent)
        #expect(reopened.state(for: .elevenLabs) == .absent)
        #expect(reopened.state(for: .gemini) == .absent)
        #expect(try await neighbor.read(TwitchRole.bot.account) == Data("unrelated-fixture".utf8))
        await #expect(throws: CredentialError.busy) { try await keys.save("late-fixture", for: .openAI) }
        try await neighbor.removeConnectionCredentials()
    }

    @Test func busyResetLeavesRehearsalRunningAndFailedRemovalRestoresConnections() async throws {
        let ownPreferences = try TestPreferences()
        let domain = ownPreferences.domain
        let preferences = ownPreferences.defaults
        defer { ownPreferences.remove() }
        preferences.set(true, forKey: "onboardingCompleted")
        let store = KeychainSecretStore(service: "com.mrdemonwolf.echopaw.tests.reset." + UUID().uuidString)
        let keys = ProviderKeys(store: store, verification: ProviderKeyVerification { _ in
            try await Task.sleep(for: .seconds(60))
            return 200
        })
        let twitch = TwitchConnections(store: store, clientID: "fixtureClient", defaults: preferences)
        twitch.restore()
        var removals = 0
        var stops = 0
        let reset = EchoPawReset(preferences: preferences, domain: domain, keys: keys, twitch: twitch) {
            removals += 1
            #expect(!twitch.canConnect(.bot))
            throw CredentialError.keychainUnavailable
        }
        let save = Task { try await keys.save("busy-fixture", for: .openAI) }
        defer { save.cancel() }
        let deadline = ContinuousClock.now + .seconds(3)
        while (!twitch.canConnect(.bot) || keys.state(for: .openAI) != .verifying), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        try #require(twitch.canConnect(.bot) && keys.state(for: .openAI) == .verifying)
        await #expect(throws: CredentialError.busy) { try await reset.run { stops += 1 } }
        #expect(stops == 0 && removals == 0)
        save.cancel()
        await #expect(throws: CancellationError.self) { try await save.value }

        await #expect(throws: CredentialError.keychainUnavailable) { try await reset.run { stops += 1 } }
        #expect(stops == 1 && removals == 1)
        #expect(preferences.bool(forKey: "onboardingCompleted"))
        #expect(keys.state(for: .openAI) == .absent)
        let restoreDeadline = ContinuousClock.now + .seconds(3)
        while !twitch.canConnect(.bot), ContinuousClock.now < restoreDeadline { try await Task.sleep(for: .milliseconds(1)) }
        #expect(twitch.canConnect(.bot))
    }
}
