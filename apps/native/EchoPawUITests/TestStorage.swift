//
//  TestStorage.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import CryptoKit
import XCTest

extension XCTestCase {
    /// EchoPaw with this test's throwaway storage. The Debug app keeps preferences in a suite named for the test, the
    /// saved character in a folder in its temporary folder, and Keychain items under the suite name. The name is fixed
    /// for each test, so reruns reuse that suite instead of adding one on every launch. The run ID is new for each app
    /// made here, so its first launch starts empty, and later launches of the same app keep what the test saved, as
    /// the tests that relaunch need. This runner is sandboxed and cannot reach that storage itself.
    @MainActor func makeEchoPaw() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["ECHOPAW_CONNECTION_TEST_ID"] = Self.storageID(for: name)
        app.launchEnvironment["ECHOPAW_TEST_STORAGE_RUN"] = UUID().uuidString
        return app
    }

    /// A UUID made from the test's name, so each test keeps one suite name across runs.
    static func storageID(for name: String) -> String {
        let digest = Array(SHA256.hash(data: Data(name.utf8)))
        return UUID(uuid: (digest[0], digest[1], digest[2], digest[3], digest[4], digest[5], digest[6], digest[7],
                           digest[8], digest[9], digest[10], digest[11], digest[12], digest[13], digest[14],
                           digest[15])).uuidString
    }
}
