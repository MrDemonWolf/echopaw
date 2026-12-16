//
//  TwitchOAuth.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation

enum TwitchRole: String, CaseIterable {
    case broadcaster, bot

    var scopes: [String] { self == .bot ? ["user:read:chat"] : [] }
    var account: String { "twitch.oauth.\(rawValue)" }
}

enum TwitchAuthError: LocalizedError, Equatable {
    case clientID
    case configurationLocked
    case pending
    case slowDown
    case expired
    case denied
    case unauthorized
    case invalidRefresh
    case invalidGrant
    case differentApp
    case duplicate
    case service
    case storage
    /// Twitch refused the request for a reason EchoPaw has no special handling for.
    /// `reason` is Twitch's own text after `TwitchOAuth` sanitizes it, or nil when none was safe to show.
    case rejected(status: Int, reason: String?)

    /// The message the Settings screen shows for this error.
    var rawValue: String {
        switch self {
        case .clientID: "Enter the Client ID of a public Twitch application."
        case .configurationLocked: "Disconnect both Twitch accounts before changing the Client ID."
        case .pending: "Waiting for Twitch authorization."
        case .slowDown: "Twitch requested a longer polling interval."
        case .expired: "The sign-in code expired. Start a new sign-in."
        case .denied: "Twitch sign-in was declined. You can try again."
        case .unauthorized: "The Twitch access token is no longer valid."
        case .invalidRefresh: "The Twitch session expired or was revoked. Sign in again."
        case .invalidGrant: "Twitch returned a different identity, app, or permission set. Sign in again."
        case .differentApp: "This account belongs to another Twitch client ID. Disconnect it before signing in again."
        case .duplicate: "This account is already linked to the other role. Choose a different Twitch account."
        case .service: "Could not complete the request to Twitch. Check your connection and try again."
        case .storage: "Could not access the Twitch account in Keychain. Check Keychain access and retry."
        case .rejected(_, let reason?): "Twitch rejected the request: “\(reason)”."
        case .rejected(let status, nil): "Twitch rejected the request with status \(status)."
        }
    }

    var errorDescription: String? { rawValue }
}

struct TwitchTokenPair: Codable {
    let access_token: String
    let refresh_token: String
}

struct TwitchIdentity: Decodable {
    let user_id: String
    let login: String
    let client_id: String
    let scopes: [String]?
    let expires_in: Int
}

struct TwitchDeviceCode: Decodable {
    let device_code: String
    let user_code: String
    let verification_uri: URL
    let expires_in: Int
    let interval: Int
}

@MainActor
struct TwitchOAuth {
    private static let session = URLSession(configuration: .ephemeral, delegate: CredentialRedirectPolicy(), delegateQueue: nil)
    var send: (URLRequest) async throws -> (Data, URLResponse) = { try await session.data(for: $0) }

    func device(clientID: String, role: TwitchRole) async throws -> TwitchDeviceCode {
        let data = try await request("device", ["client_id": clientID, "scopes": role.scopes.joined(separator: " ")])
        let code = try JSONDecoder().decode(TwitchDeviceCode.self, from: data)
        let url = code.verification_uri
        guard url.scheme == "https", ["www.twitch.tv", "twitch.tv"].contains(url.host),
              url.user == nil, url.password == nil, url.port == nil, url.fragment == nil, url.path == "/activate",
              !code.user_code.isEmpty, !code.device_code.isEmpty,
              (1...86_400).contains(code.expires_in), (1...code.expires_in).contains(code.interval) else {
            throw TwitchAuthError.service
        }
        return code
    }

    func poll(clientID: String, role: TwitchRole, code: String) async throws -> TwitchTokenPair {
        try await tokens(["client_id": clientID, "device_code": code, "scopes": role.scopes.joined(separator: " "),
                          "grant_type": "urn:ietf:params:oauth:grant-type:device_code"])
    }

    func refresh(clientID: String, token: String) async throws -> TwitchTokenPair {
        try await tokens(["client_id": clientID, "grant_type": "refresh_token", "refresh_token": token])
    }

    func validate(_ token: String) async throws -> TwitchIdentity {
        let data = try await request("validate", bearer: token)
        return try JSONDecoder().decode(TwitchIdentity.self, from: data)
    }

    func revoke(clientID: String, token: String) async throws {
        _ = try await request("revoke", ["client_id": clientID, "token": token])
    }

    private func tokens(_ fields: [String: String]) async throws -> TwitchTokenPair {
        let data = try await request("token", fields)
        let pair = try JSONDecoder().decode(TwitchTokenPair.self, from: data)
        guard !pair.access_token.isEmpty, !pair.refresh_token.isEmpty else { throw TwitchAuthError.service }
        return pair
    }

    private func request(_ endpoint: String, _ fields: [String: String] = [:], bearer: String? = nil) async throws -> Data {
        try Task.checkCancellation()
        var request = URLRequest(url: URL(string: "https://id.twitch.tv/oauth2/")!.appendingPathComponent(endpoint),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        if let bearer {
            request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        } else {
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            var form = URLComponents()
            form.queryItems = fields.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        }
        let (data, response) = try await send(request)
        // A refresh response may be the only copy of the replacement token.
        if fields["grant_type"] != "refresh_token" { try Task.checkCancellation() }
        guard let http = response as? HTTPURLResponse else { throw TwitchAuthError.service }
        if http.statusCode == 200 { return data }
        if http.statusCode == 429 { throw TwitchAuthError.slowDown }
        if http.statusCode == 401 { throw TwitchAuthError.unauthorized }
        guard (400..<500).contains(http.statusCode) else { throw TwitchAuthError.service }
        struct Failure: Decodable {
            let message: String?
            let error: String?
        }
        let failure = try? JSONDecoder().decode(Failure.self, from: data)
        let reason = failure?.message ?? failure?.error
        switch reason?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "authorization_pending": throw TwitchAuthError.pending
        case "slow_down": throw TwitchAuthError.slowDown
        case "expired_token", "invalid device code": throw TwitchAuthError.expired
        case "access_denied", "authorization_declined": throw TwitchAuthError.denied
        case "invalid refresh token", "invalid_grant":
            throw fields["grant_type"] == "refresh_token" ? TwitchAuthError.invalidRefresh : TwitchAuthError.expired
        // /revoke documents 404 "client does not exist". "invalid client" is the assumed /device and /token
        // reply for an unknown Client ID. Twitch does not document it, so the live check in
        // docs/architecture/twitch.md must confirm it.
        case "invalid client", "client does not exist": throw TwitchAuthError.clientID
        default:
            let secrets = Self.secretFields.compactMap { fields[$0] } + [bearer].compactMap { $0 }
            throw TwitchAuthError.rejected(status: http.statusCode, reason: Self.displayable(reason, hiding: secrets))
        }
    }

    private static let secretFields = ["device_code", "refresh_token", "token"]
    private static let reasonLimit = 80

    /// Makes Twitch's reason text safe to show on a screen that may be on stream.
    /// Keeps printable ASCII, drops token-shaped words and anything that echoes a secret, and caps the length.
    private static func displayable(_ reason: String?, hiding secrets: [String]) -> String? {
        guard let reason, !secrets.contains(where: { !$0.isEmpty && reason.contains($0) }) else { return nil }
        let printable = String(String.UnicodeScalarView(reason.unicodeScalars.map { scalar -> Unicode.Scalar in
            (0x20...0x7E).contains(scalar.value) ? scalar : " "
        }))
        let words: [Substring] = printable.split(separator: " ").filter { word in
            let tokenShaped = word.contains(where: \.isNumber) && word.contains(where: \.isLetter)
            return word.count < 24 && !(tokenShaped && word.count >= 12)
        }
        let text: String = words.joined(separator: " ")
        guard text.count > reasonLimit else { return text.isEmpty ? nil : text }
        return text.prefix(reasonLimit - 1).trimmingCharacters(in: .whitespaces) + "…"
    }
}
