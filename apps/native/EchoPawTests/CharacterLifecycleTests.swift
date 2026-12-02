//
//  CharacterLifecycleTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-02.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import EchoPaw

@MainActor
struct CharacterLifecycleTests {
    @Test("Preview blink stays enabled while a pack without a talking blink frame talks")
    func previewBlinkStaysSteadyWhileTalking() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try workspace.writePNG("idle.png", width: 16)
        try workspace.writePNG("talking.png", width: 16)
        try workspace.writePNG("blinking.png", width: 16)
        let imported = try CharacterPack.importFolder(workspace.source, storageRoot: workspace.storage)
        try #require(imported.blinking != nil && imported.talkingBlinking == nil)
        workspace.preferences.set(false, forKey: "blinkAutomatically")
        let clock = ManualClock()
        let session = workspace.session(clock: clock)
        session.setPreviewVisible(true)
        defer { session.setPreviewVisible(false) }
        let character = try #require(session.character)

        for talking in [false, true, false, true, false] {
            session.setMicrophoneActivity(talking)
            #expect(session.isTalking == talking)
            #expect(session.canPreviewBlink)
        }

        session.setMicrophoneActivity(true)
        session.previewBlink()
        #expect(session.isBlinking)
        #expect(session.image === character.talking)
        #expect(session.canPreviewBlink)
        session.setMicrophoneActivity(false)
        #expect(session.image === character.blinking)
        try #require(clock.lastAlarm).fire()
        #expect(!session.isBlinking)

        session.emergencyStop()
        #expect(!session.canPreviewBlink)
    }

    @Test("A saved character that fails at launch stays flagged until the streamer picks a character")
    func launchFailureStaysVisibleUntilResolved() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try FileManager.default.createDirectory(at: workspace.storage, withIntermediateDirectories: true)
        try Data("not a character".utf8).write(to: workspace.savedFile)

        let session = workspace.session()
        #expect(session.savedCharacterFailedToLoad)
        #expect(session.characterError == PackError.savedUnavailable.errorDescription)
        #expect(session.character?.name == "Blue wolf")

        session.importCharacter(.failure(CocoaError(.fileReadNoPermission)))
        #expect(session.characterError != nil)
        #expect(session.savedCharacterFailedToLoad)

        try workspace.writePNG("idle.png", width: 16)
        try workspace.writePNG("talking.png", width: 16)
        session.importCharacter(.success(workspace.source))
        #expect(!session.savedCharacterFailedToLoad)
        #expect(session.characterError == nil)
        #expect(session.character?.name == "Pack")
    }

    @Test("Choosing the starter wolf on purpose is not a load failure")
    func starterWolfSkipsTheSavedCharacter() throws {
        let workspace = try Workspace()
        defer { workspace.remove() }
        try FileManager.default.createDirectory(at: workspace.storage, withIntermediateDirectories: true)
        try Data("not a character".utf8).write(to: workspace.savedFile)
        workspace.preferences.set(true, forKey: "useSampleCharacter")

        let session = workspace.session()
        #expect(!session.savedCharacterFailedToLoad)
        #expect(session.characterError == nil)
        #expect(session.character?.name == "Blue wolf")
    }
}

/// A throwaway character folder, storage folder and preferences suite.
@MainActor
private struct Workspace {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "EchoPawLifecycle-" + UUID().uuidString, directoryHint: .isDirectory)
    let suite = "com.mrdemonwolf.echopaw.tests.lifecycle." + UUID().uuidString
    let preferences: UserDefaults

    var source: URL { root.appending(path: "Pack", directoryHint: .isDirectory) }
    var storage: URL { root.appending(path: "Characters", directoryHint: .isDirectory) }
    var savedFile: URL { storage.appending(path: "character.plist") }

    init() throws {
        preferences = try #require(UserDefaults(suiteName: suite))
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    }

    func session(clock: ManualClock = ManualClock()) -> PreviewSession {
        let session = PreviewSession(preferences: preferences, characterStorage: storage,
                                     schedule: clock.schedule, blinkInterval: { .seconds(4) })
        session.reducesMotion = false
        return session
    }

    /// Writes a transparent PNG with an optional 2 × 2 colored square at (1, 1).
    @discardableResult
    func writePNG(_ path: String, width: Int, height: Int? = nil, fill: CGColor? = nil) throws -> URL {
        let url = source.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let context = try #require(CGContext(
            data: nil, width: width, height: height ?? width, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if let fill {
            context.setFillColor(fill)
            context.fill(CGRect(x: 1, y: 1, width: 2, height: 2))
        }
        let image = try #require(context.makeImage())
        let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, nil)
        try #require(CGImageDestinationFinalize(output))
        return url
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
        preferences.removePersistentDomain(forName: suite)
    }
}

/// Records blink alarms so a test decides when each one fires.
@MainActor
private final class ManualClock {
    struct Alarm {
        let delay: Duration
        let fire: @MainActor () -> Void
    }

    private(set) var lastAlarm: Alarm?

    func schedule(_ delay: Duration, fire: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        lastAlarm = Alarm(delay: delay, fire: fire)
        return Task {}
    }
}
