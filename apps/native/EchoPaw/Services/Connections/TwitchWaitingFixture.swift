//
//  TwitchWaitingFixture.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

#if DEBUG
import Foundation

extension TwitchOAuth {
    /// The synthetic code that `waitingFixture` hands out.
    static let waitingFixtureCode = "TESTCODE"

    /// A Debug-only stand-in for Twitch that issues one synthetic device code and then answers every poll with
    /// `authorization_pending`, so UI tests can show the sign-in waiting state. It never contacts Twitch.
    static var waitingFixture: TwitchOAuth {
        TwitchOAuth { request in
            let url = request.url ?? URL(filePath: "/")
            let (status, body): (Int, String) = switch url.lastPathComponent {
            case "device":
                (200, """
                {"device_code":"ep-test-device","user_code":"\(waitingFixtureCode)",\
                "verification_uri":"https://www.twitch.tv/activate?public=true&device-code=\(waitingFixtureCode)",\
                "expires_in":1800,"interval":5}
                """)
            case "token":
                (400, #"{"status":400,"message":"authorization_pending"}"#)
            default:
                (503, "")
            }
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)
            return (Data(body.utf8), response ?? URLResponse())
        }
    }
}

extension TwitchClientID {
    /// UI tests may set ECHOPAW_TEST_TWITCH_CLIENT_ID, but only with the waiting fixture and only a synthetic eptest
    /// ID, so a test never sends a real ID or reaches Twitch.
    static func testSuiteID(_ environment: [String: String], waitingFixture: Bool) -> String? {
        guard waitingFixture, let id = validated(environment["ECHOPAW_TEST_TWITCH_CLIENT_ID"]),
              id.hasPrefix("eptest") else { return nil }
        return id
    }
}
#endif
