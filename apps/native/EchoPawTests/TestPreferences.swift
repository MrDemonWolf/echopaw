//
//  TestPreferences.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import Foundation
import Testing

/// Throwaway preferences for one test, kept in a temporary folder instead of ~/Library/Preferences.
///
/// A suite named like `com.mrdemonwolf.echopaw.tests.<UUID>` lives in ~/Library/Preferences, and emptying it with
/// `removePersistentDomain(forName:)` still leaves its file there. One Mac had 909 lifecycle suites and 1,474 bare UUID
/// files from earlier runs (counted 2026-12-16). Deleting the file does not help either: a later read made cfprefsd
/// write it again. CFPreferences also takes an absolute path as the domain and then keeps the plist at that path, so
/// `remove()` deletes it with the folder. Both measured on macOS 27.0.1, 2026-12-16.
struct TestPreferences {
    /// A folder the test may also use for other throwaway files. `remove()` deletes it.
    let folder: URL
    /// The domain name: the plist's path without its extension.
    let domain: String
    let defaults: UserDefaults

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "EchoPawPreferences-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        domain = Self.domain(in: folder)
        guard let defaults = UserDefaults(suiteName: domain) else { throw CocoaError(.fileWriteUnknown) }
        self.defaults = defaults
    }

    /// A domain whose plist sits in `folder`, for a fixture that already deletes a temporary folder of its own.
    static func domain(in folder: URL) -> String {
        folder.appending(path: "preferences").path(percentEncoded: false)
    }

    func remove() {
        defaults.removePersistentDomain(forName: domain)
        try? FileManager.default.removeItem(at: folder)
    }
}

@Suite("Test preferences")
struct TestPreferencesTests {
    @Test("A test's preferences live in its own folder and leave nothing in ~/Library/Preferences")
    func staysInItsFolder() throws {
        let preferences = try TestPreferences()
        let file = preferences.folder.appending(path: "preferences.plist")
        let library = URL.libraryDirectory.appending(path: "Preferences")
        preferences.defaults.set(true, forKey: "useSampleCharacter")
        #expect(CFPreferencesAppSynchronize(preferences.domain as CFString))
        #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
        let saved = preferences.defaults.persistentDomain(forName: preferences.domain)
        #expect(saved?["useSampleCharacter"] as? Bool == true)
        let leaked = try FileManager.default.contentsOfDirectory(atPath: library.path(percentEncoded: false))
            .filter { $0.contains(preferences.folder.lastPathComponent) }
        #expect(leaked.isEmpty)

        preferences.remove()
        #expect(!FileManager.default.fileExists(atPath: preferences.folder.path(percentEncoded: false)))
    }
}
