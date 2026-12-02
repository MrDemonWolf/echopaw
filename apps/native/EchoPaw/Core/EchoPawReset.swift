//
//  EchoPawReset.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-01.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation

@MainActor
struct EchoPawReset {
    let preferences: UserDefaults
    let domain: String
    let keys: ProviderKeys
    let twitch: TwitchConnections
    let removeCredentials: () async throws -> Void

    func run(stopping stopSession: () -> Void) async throws {
        try keys.beginReset()
        stopSession()
        await twitch.prepareForReset()
        do {
            try await removeCredentials()
        } catch {
            twitch.recoverFromResetFailure()
            await keys.recoverFromResetFailure()
            throw error
        }
        // Keep account operations paused until the app quits.
        preferences.removePersistentDomain(forName: domain)
        // Reset keeps imported character files, so start with the starter wolf instead of
        // bringing back a pack the streamer had switched away from.
        preferences.set(true, forKey: "useSampleCharacter")
    }
}
