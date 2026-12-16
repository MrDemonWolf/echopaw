//
//  TwitchConnections.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Observation

enum TwitchConnectionState: Equatable {
    case disconnected
    case checking
    case requestingCode
    case waiting(code: String, url: URL, expiresAt: Date)
    case connected(login: String)
    case problem(String)
}

@MainActor @Observable
final class TwitchConnections {
    private struct Account: Codable {
        let clientID: String
        let userID: String
        var tokens: TwitchTokenPair
    }

    /// The public client ID built into this app, or nil when the build has none and Twitch Connect stays off.
    let clientID: String?
    private(set) var activeSignIn: TwitchRole?
    private var states = [TwitchRole: TwitchConnectionState]()
    private var saved = Set<TwitchRole>()
    private var started = false
    private var resetting = false
    @ObservationIgnored private var tasks = [TwitchRole: Task<Void, Never>]()
    private let store: any ConnectionSecretStore
    private let api: TwitchOAuth
    private let now: () -> Date
    private let pollSleep: (TimeInterval) async throws -> Void
    @ObservationIgnored private var removing = Set<TwitchRole>()
    private static let unconfirmedRevoke = "Removed from this Mac. To be sure Twitch removed it too, check Connections in your Twitch settings."

    /// `clientID` has no default. The app passes `TwitchClientID.bundled`, and tests pass a synthetic ID, because
    /// unit tests run hosted in the app and would otherwise pick up a developer's own ID.
    init(store: any ConnectionSecretStore, clientID: String?, defaults: UserDefaults = .standard,
         api: TwitchOAuth = .init(), now: @escaping () -> Date = Date.init,
         pollSleep: @escaping (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.store = store
        self.clientID = TwitchClientID.validated(clientID)
        self.api = api
        self.now = now
        self.pollSleep = pollSleep
        // Earlier builds kept a pasted client ID here. The built-in ID replaces it, so remove the old value.
        defaults.removeObject(forKey: Self.legacyClientIDKey)
    }

    static let legacyClientIDKey = "twitchPublicClientID"

    func state(for role: TwitchRole) -> TwitchConnectionState { states[role] ?? .checking }
    func hasSavedAccount(_ role: TwitchRole) -> Bool { saved.contains(role) }

    func canConnect(_ role: TwitchRole) -> Bool {
        guard !resetting, clientID != nil, activeSignIn == nil, !saved.contains(role) else { return false }
        switch state(for: role) {
        case .disconnected, .problem: return true
        default: return false
        }
    }

    func restore() {
        guard !started else { return }
        started = true
        for role in TwitchRole.allCases { retryValidation(role) }
    }

    func prepareForReset() async {
        resetting = true
        let inFlight = Array(tasks.values)
        tasks.removeAll()
        for task in inFlight { task.cancel() }
        // A validation or sign-in may already be committing a token pair.
        for task in inFlight { await task.value }
    }

    func recoverFromResetFailure() {
        resetting = false
        activeSignIn = nil
        states.removeAll()
        saved.removeAll()
        removing.removeAll()
        started = false
        restore()
    }

    func connect(_ role: TwitchRole) {
        guard canConnect(role) else { return }
        activeSignIn = role
        states[role] = .requestingCode
        tasks[role] = Task { await authorize(role) }
    }

    func cancel(_ role: TwitchRole) {
        guard activeSignIn == role else { return }
        switch state(for: role) {
        case .waiting, .requestingCode:
            tasks.removeValue(forKey: role)?.cancel()
            activeSignIn = nil
            states[role] = .disconnected
        default: break
        }
    }

    func disconnect(_ role: TwitchRole) {
        guard !resetting, saved.contains(role), !removing.contains(role) else { return }
        let previous = tasks.removeValue(forKey: role)
        previous?.cancel()
        removing.insert(role)
        states[role] = .checking
        tasks[role] = Task {
            // A single-use refresh may be committing a rotated pair. Delete after that write finishes.
            await previous?.value
            let account = try? await read(role)
            do {
                try await store.remove(role.account)
                saved.remove(role)
                if let account {
                    try await api.revoke(clientID: account.clientID, token: account.tokens.access_token)
                    states[role] = .disconnected
                } else {
                    states[role] = .problem(Self.unconfirmedRevoke)
                }
            } catch {
                states[role] = .problem(saved.contains(role) ? TwitchAuthError.storage.rawValue : Self.unconfirmedRevoke)
            }
            removing.remove(role)
        }
    }

    func retryValidation(_ role: TwitchRole) {
        guard !resetting, activeSignIn != role, !removing.contains(role), states[role] != .checking else { return }
        tasks[role]?.cancel()
        guard let clientID else {
            // Fail closed without a built-in client ID: no Keychain read and no request. A saved account stays in
            // Keychain unused, and Reset still removes it.
            tasks[role] = nil
            saved.remove(role)
            states[role] = .disconnected
            return
        }
        states[role] = .checking
        tasks[role] = Task {
            do {
                guard var account = try await read(role) else {
                    try Task.checkCancellation()
                    saved.remove(role)
                    states[role] = .disconnected
                    return
                }
                try Task.checkCancellation()
                saved.insert(role)
                guard account.clientID == clientID else {
                    await forget(account, role: role, revokingWith: account.clientID)
                    return
                }
                let identity: TwitchIdentity
                do {
                    identity = try await api.validate(account.tokens.access_token)
                } catch TwitchAuthError.unauthorized {
                    account.tokens = try await api.refresh(clientID: account.clientID, token: account.tokens.refresh_token)
                    // Preserve the single-use replacement even if cancellation is already pending.
                    try await write(account, role: role)
                    try Task.checkCancellation()
                    identity = try await api.validate(account.tokens.access_token)
                }
                try Task.checkCancellation()
                guard identity.client_id == clientID else {
                    await forget(account, role: role, revokingWith: identity.client_id)
                    return
                }
                try check(identity, role: role, expectedID: account.userID)
                validated(identity, role: role)
            } catch {
                guard !Task.isCancelled else { return }
                if let failure = error as? TwitchAuthError,
                   [.invalidRefresh, .unauthorized, .invalidGrant].contains(failure) {
                    do {
                        try await store.remove(role.account)
                        try Task.checkCancellation()
                        saved.remove(role)
                    } catch {
                        guard !Task.isCancelled else { return }
                        states[role] = .problem(TwitchAuthError.storage.rawValue)
                        return
                    }
                } else {
                    // A locked Keychain is different from an absent account.
                    saved.insert(role)
                    if (error as? TwitchAuthError) != .storage { scheduleValidation(role, after: 60) }
                }
                states[role] = .problem(Self.message(error))
            }
        }
    }

    /// Removes an account that another client ID signed in, such as one saved with an ID pasted into an earlier
    /// build. It tries to revoke the token with that client ID, ignores the result, and shows Not connected.
    private func forget(_ account: Account, role: TwitchRole, revokingWith otherClientID: String) async {
        do {
            try await store.remove(role.account)
        } catch {
            guard !Task.isCancelled else { return }
            states[role] = .problem(TwitchAuthError.storage.rawValue)
            return
        }
        saved.remove(role)
        try? await api.revoke(clientID: otherClientID, token: account.tokens.access_token)
        guard !Task.isCancelled else { return }
        states[role] = .disconnected
    }

    private func authorize(_ role: TwitchRole) async {
        defer { if !Task.isCancelled { activeSignIn = nil } }
        guard let clientID else {
            states[role] = .disconnected
            return
        }
        do {
            let code = try await api.device(clientID: clientID, role: role)
            try Task.checkCancellation()
            let expires = now().addingTimeInterval(Double(code.expires_in))
            states[role] = .waiting(code: code.user_code, url: code.verification_uri, expiresAt: expires)
            var interval = Double(code.interval)
            while now() < expires {
                try await pollSleep(min(interval, expires.timeIntervalSince(now())))
                try Task.checkCancellation()
                guard now() < expires else { break }
                let tokens: TwitchTokenPair
                do {
                    tokens = try await api.poll(clientID: clientID, role: role, code: code.device_code)
                } catch TwitchAuthError.pending {
                    continue
                } catch TwitchAuthError.slowDown {
                    interval += 5
                    continue
                }
                let identity = try await api.validate(tokens.access_token)
                guard identity.client_id == clientID else { throw TwitchAuthError.invalidGrant }
                try check(identity, role: role, expectedID: nil)
                let other = try await read(role == .bot ? .broadcaster : .bot)
                try Task.checkCancellation()
                guard other?.userID != identity.user_id else { throw TwitchAuthError.duplicate }
                states[role] = .checking
                try await write(Account(clientID: clientID, userID: identity.user_id, tokens: tokens), role: role)
                try Task.checkCancellation()
                saved.insert(role)
                validated(identity, role: role)
                return
            }
            throw TwitchAuthError.expired
        } catch {
            guard !Task.isCancelled else { return }
            states[role] = .problem(Self.message(error))
        }
    }

    /// The client ID is compared before this, because a token from another client ID is removed rather than
    /// reported as a problem.
    private func check(_ identity: TwitchIdentity, role: TwitchRole, expectedID: String?) throws {
        guard !identity.user_id.isEmpty, !identity.login.isEmpty,
              expectedID == nil || identity.user_id == expectedID,
              Set(identity.scopes ?? []) == Set(role.scopes) else { throw TwitchAuthError.invalidGrant }
    }

    private func validated(_ identity: TwitchIdentity, role: TwitchRole) {
        states[role] = .connected(login: identity.login)
        let lifetime = identity.expires_in > 0 ? min(3600, identity.expires_in) : 3600
        scheduleValidation(role, after: lifetime)
    }

    private func scheduleValidation(_ role: TwitchRole, after seconds: Int) {
        tasks[role] = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            self?.retryValidation(role)
        }
    }

    private func read(_ role: TwitchRole) async throws -> Account? {
        do {
            guard let data = try await store.read(role.account) else { return nil }
            return try JSONDecoder().decode(Account.self, from: data)
        } catch { throw TwitchAuthError.storage }
    }

    private func write(_ account: Account, role: TwitchRole) async throws {
        do { try await store.write(JSONEncoder().encode(account), account: role.account) }
        catch { throw TwitchAuthError.storage }
    }

    private static func message(_ error: Error) -> String {
        (error as? TwitchAuthError)?.rawValue ?? TwitchAuthError.service.rawValue
    }
}
