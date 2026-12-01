//
//  ProviderKeys.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Observation
import Security

protocol ConnectionSecretStore: Sendable {
    func read(_ account: String) async throws -> Data?
    func contains(_ account: String) async throws -> Bool
    func write(_ data: Data, account: String) async throws
    func remove(_ account: String) async throws
}

extension ConnectionSecretStore {
    func contains(_ account: String) async throws -> Bool { try await read(account) != nil }
}

actor KeychainSecretStore: ConnectionSecretStore {
    private let service: String

    init(service: String? = nil) {
        self.service = service ?? (Bundle.main.bundleIdentifier ?? "com.mrdemonwolf.echopaw.dev") + ".connections"
    }

    private func item(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func removeConnectionCredentials() throws {
        for account in KeyProvider.allCases.map(\.account) + TwitchRole.allCases.map(\.account) {
            try remove(account)
        }
    }

    func contains(_ account: String) async throws -> Bool {
        var query = item(account)
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        if status == errSecItemNotFound { return false }
        guard status == errSecSuccess else { throw CredentialError.keychainUnavailable }
        return true
    }

    func read(_ account: String) throws -> Data? {
        var query = item(account)
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw CredentialError.keychainUnavailable }
        return data
    }

    func write(_ data: Data, account: String) throws {
        let query = item(account)
        let value = [kSecValueData as String: data]
        var fields = query
        fields[kSecValueData as String] = data
        var status = SecItemAdd(fields as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        }
        guard status == errSecSuccess else { throw CredentialError.keychainUnavailable }
    }

    func remove(_ account: String) throws {
        let status = SecItemDelete(item(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw CredentialError.keychainUnavailable }
    }
}

enum KeyProvider: String, CaseIterable {
    case openAI, gemini, elevenLabs

    var title: String {
        switch self {
        case .openAI: "OpenAI"
        case .gemini: "Google Gemini"
        case .elevenLabs: "ElevenLabs"
        }
    }

    var manageKeysURL: URL {
        switch self {
        case .openAI: URL(string: "https://platform.openai.com/api-keys")!
        case .gemini: URL(string: "https://aistudio.google.com/apikey")!
        case .elevenLabs: URL(string: "https://elevenlabs.io/app/api/api-keys")!
        }
    }
    fileprivate var account: String { "api-key." + rawValue }
}

enum CredentialError: LocalizedError {
    case invalidKey, keychainUnavailable, busy

    var errorDescription: String? {
        switch self {
        case .invalidKey: "Paste one API key without spaces or line breaks."
        case .keychainUnavailable: "EchoPaw couldn't access the login Keychain. Check that it is unlocked and try again."
        case .busy: "Wait for the current Keychain change to finish."
        }
    }
}

@Observable @MainActor
final class ProviderKeys {
    enum BrainCheck: Equatable {
        case idle, running, reply(String), failed(String)
    }

    enum State: String {
        case checking = "Checking…", absent = "No key saved", saved = "Key saved", unavailable = "Keychain unavailable"
        case verifying = "Checking key…", saving = "Saving…", removing = "Removing…"

        var isChanging: Bool { self == .verifying || self == .saving || self == .removing }
    }

    private let store: any ConnectionSecretStore
    private let verification: ProviderKeyVerification
    private let rehearsal: BrainRehearsal
    private(set) var brainCheck: BrainCheck = .idle
    @ObservationIgnored private var brainTask: Task<Void, Never>?
    @ObservationIgnored private var activeBrainCheck: UUID?
    private var states: [KeyProvider: State] = [:]
    private var resetting = false
    @ObservationIgnored private var currentReload = UUID()

    init(store: any ConnectionSecretStore, verification: ProviderKeyVerification = .init(),
         rehearsal: BrainRehearsal = .init()) {
        self.store = store
        self.verification = verification
        self.rehearsal = rehearsal
    }

    func state(for provider: KeyProvider) -> State { states[provider] ?? .checking }
    func status(for provider: KeyProvider) -> String { state(for: provider).rawValue }
    func isSaved(_ provider: KeyProvider) -> Bool { state(for: provider) == .saved }

    #if DEBUG
    @discardableResult
    func tryBrain(_ provider: BrainProvider, model: BrainModel, session: PreviewSession) -> Task<Void, Never>? {
        guard !session.isStopped, !resetting, isSaved(provider.keyProvider), brainTask == nil else { return nil }
        let id = UUID()
        activeBrainCheck = id
        brainCheck = .running
        brainTask = Task {
            defer {
                if activeBrainCheck == id { brainTask = nil }
            }
            do {
                guard let data = try await store.read(provider.keyProvider.account),
                      let key = String(data: data, encoding: .utf8), !key.isEmpty else {
                    throw CredentialError.keychainUnavailable
                }
                try Task.checkCancellation()
                let line = try await rehearsal.check(provider, key: key, model: model)
                guard activeBrainCheck == id, !session.isStopped else { return }
                brainCheck = .reply(line)
            } catch {
                guard activeBrainCheck == id, !session.isStopped else { return }
                brainCheck = .failed(error.localizedDescription)
            }
        }
        return brainTask
    }
    #endif

    func clearBrainCheck() {
        activeBrainCheck = nil
        brainTask?.cancel()
        brainTask = nil
        brainCheck = .idle
    }

    func beginReset() throws {
        guard !resetting, !states.values.contains(where: \.isChanging) else { throw CredentialError.busy }
        resetting = true
        clearBrainCheck()
        currentReload = UUID()
    }

    func recoverFromResetFailure() async {
        resetting = false
        await reload()
    }

    func reload() async {
        guard !resetting else { return }
        let reload = UUID()
        currentReload = reload
        for provider in KeyProvider.allCases where states[provider]?.isChanging != true {
            states[provider] = .checking
            let current: State
            do { current = try await store.contains(provider.account) ? .saved : .absent }
            catch { current = .unavailable }
            guard reload == currentReload else { return }
            if states[provider] == .checking { states[provider] = current }
        }
    }

    func save(_ input: String, for provider: KeyProvider) async throws {
        guard !resetting else { throw CredentialError.busy }
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key.utf8.count <= 4096, key.utf8.allSatisfy({ (33...126).contains($0) }) else {
            throw CredentialError.invalidKey
        }
        let previous = state(for: provider)
        guard !previous.isChanging else { throw CredentialError.busy }
        if provider != .elevenLabs { clearBrainCheck() }
        states[provider] = .verifying
        do {
            try await verification.check(key, for: provider)
            try Task.checkCancellation()
        } catch {
            states[provider] = previous
            throw error
        }
        states[provider] = .saving
        do { try await store.write(Data(key.utf8), account: provider.account) }
        catch {
            states[provider] = .unavailable
            throw CredentialError.keychainUnavailable
        }
        states[provider] = .saved
    }

    func remove(_ provider: KeyProvider) async throws {
        guard !resetting, states[provider]?.isChanging != true else { throw CredentialError.busy }
        if provider != .elevenLabs { clearBrainCheck() }
        states[provider] = .removing
        do { try await store.remove(provider.account) }
        catch {
            states[provider] = .unavailable
            throw CredentialError.keychainUnavailable
        }
        states[provider] = .absent
    }
}
