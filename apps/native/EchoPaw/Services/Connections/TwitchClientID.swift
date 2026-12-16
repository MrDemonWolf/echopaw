//
//  TwitchClientID.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation

/// The public client ID of the EchoPaw Twitch application, built into Info.plist from `TWITCH_CLIENT_ID` in the
/// ignored `apps/native/Config/Config.xcconfig`. It is public, not a secret, and there is no client secret.
/// Streamers never enter one. A build without a usable ID keeps Twitch Connect off. Never log the value.
enum TwitchClientID {
    static let infoKey = "TWITCH_CLIENT_ID"

    /// A Release build uses only the ID built into it.
    #if DEBUG
    static let allowsEnvironmentFallback = true
    #else
    static let allowsEnvironmentFallback = false
    #endif

    /// nil unless the value is a String that, after trimming whitespace, is not empty, does not start with "$(",
    /// is at most 128 bytes and is only ASCII letters and digits. The empty value in Config.xcconfig.example and an
    /// unexpanded build setting both fail closed.
    static func validated(_ value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        let id = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, !id.hasPrefix("$("), id.utf8.count <= 128,
              id.utf8.allSatisfy({ $0.isASCIIAlphaNumeric }) else { return nil }
        return id
    }

    /// Info.plist first. The environment variable counts only when `allowEnvironment` is true, which is Debug only
    /// by default.
    static func resolve(info: [String: Any]?, environment: [String: String],
                        allowEnvironment: Bool = allowsEnvironmentFallback) -> String? {
        validated(info?[infoKey]) ?? (allowEnvironment ? validated(environment[infoKey]) : nil)
    }

    /// The ID this build carries. Pass it to `TwitchConnections` from the app only, never from a test, because a
    /// developer's own ID would reach hosted unit tests.
    static var bundled: String? {
        resolve(info: Bundle.main.infoDictionary, environment: ProcessInfo.processInfo.environment)
    }
}

private extension UInt8 {
    var isASCIIAlphaNumeric: Bool { (48...57).contains(self) || (65...90).contains(self) || (97...122).contains(self) }
}
