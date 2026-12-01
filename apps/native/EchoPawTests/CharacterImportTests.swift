//
//  CharacterImportTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import EchoPaw

@MainActor
struct CharacterImportTests {
    @Test func testLaunchReadsOnlyItsOwnCharacterStorage() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        let first = "com.mrdemonwolf.echopaw.tests." + UUID().uuidString
        let second = "com.mrdemonwolf.echopaw.tests." + UUID().uuidString
        let storage = FileManager.default.temporaryDirectory.appending(path: first)
        defer { try? FileManager.default.removeItem(at: storage) }
        let saved = try CharacterPack.importFolder(files.source, storageRoot: storage)

        for (suite, expected) in [(first, saved.name), (second, "Blue wolf")] {
            let preferences = try #require(UserDefaults(suiteName: suite))
            defer { preferences.removePersistentDomain(forName: suite) }
            let session = PreviewSession(preferences: preferences, testSuite: suite)
            #expect(session.characterError == nil)
            #expect(session.character?.name == expected)
        }
    }

    @Test func loadsBundledSample() throws {
        let pack = try CharacterPack.sample()
        #expect(pack.name == "Blue wolf")
        #expect(pack.idle.size == NSSize(width: 512, height: 512))
        #expect(pack.talking.size == pack.idle.size)
        let blinking = try #require(pack.blinking)
        let talkingBlinking = try #require(pack.talkingBlinking)
        #expect(blinking.size == pack.idle.size)
        #expect(talkingBlinking.size == pack.idle.size)
        #expect(pack.image(isTalking: true, isBlinking: true) === talkingBlinking)
    }

    @Test func savedCopySurvivesRemovingTheSource() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)

        _ = try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        try FileManager.default.removeItem(at: files.source)

        let saved = try #require(try CharacterPack.saved(storageRoot: files.storage))
        #expect(saved.name == "Character")
        #expect(saved.idle.size == NSSize(width: 16, height: 16))
        #expect(saved.image(isTalking: false, isBlinking: true) === saved.idle)
        #expect(saved.image(isTalking: true, isBlinking: true) === saved.talking)
    }

    @Test func importsIndividuallySelectedImagesAndPreservesSavedPairOnFailure() throws {
        let files = try Folders()
        defer { files.remove() }
        let idle = files.source.appending(path: "quiet-wolf.png")
        let speaking = files.source.appending(path: "speaking-wolf.png")
        try makePNG(width: 16, at: idle)
        try makePNG(width: 16, at: speaking)
        _ = try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: files.storage)

        try makePNG(width: 24, at: speaking)
        #expect(throws: (any Error).self) {
            try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: files.storage)
        }
        try FileManager.default.removeItem(at: files.source)
        let saved = try #require(try CharacterPack.saved(storageRoot: files.storage))
        #expect(saved.name == "quiet-wolf")
        #expect(saved.talking.size == NSSize(width: 16, height: 16))
    }

    @Test func optionalBlinkPersistsAndMissingTalkingBlinkKeepsTalkingPose() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        let blink = files.source.appending(path: "blinking.png")
        try makePNG(width: 16, at: blink)
        _ = try CharacterPack.importFolder(files.source, storageRoot: files.storage)

        try makePNG(width: 24, at: blink)
        #expect(throws: (any Error).self) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
        let saved = try #require(try CharacterPack.saved(storageRoot: files.storage))
        let blinking = try #require(saved.blinking)
        #expect(saved.image(isTalking: false, isBlinking: true) === blinking)
        #expect(saved.image(isTalking: true, isBlinking: true) === saved.talking)
    }

    @Test func invalidReplacementKeepsSavedCharacter() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        _ = try CharacterPack.importFolder(files.source, storageRoot: files.storage)

        try makePNG(width: 24, at: files.talking)
        #expect(throws: (any Error).self) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
        try Data("Malformed content".utf8).write(to: files.talking)
        #expect(throws: (any Error).self) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
        let validBytes = try Data(contentsOf: files.idle)
        try validBytes.prefix(validBytes.count / 2).write(to: files.talking)
        #expect(throws: (any Error).self) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }

        let saved = try #require(try CharacterPack.saved(storageRoot: files.storage))
        #expect(saved.talking.size == NSSize(width: 16, height: 16))
    }

    @Test func rejectsSymlinkedAndOversizedPoses() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        let outside = files.source.deletingLastPathComponent().appending(path: "outside.png")
        try makePNG(width: 16, at: outside)
        try FileManager.default.createSymbolicLink(at: files.talking, withDestinationURL: outside)

        #expect(throws: (any Error).self) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
        try FileManager.default.removeItem(at: files.talking)
        try makePNG(width: 2_049, at: files.talking)
        #expect(throws: (any Error).self) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
        #expect(try CharacterPack.saved(storageRoot: files.storage) == nil)
    }

    @Test func rejectsAnimatedPNG() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking, frameCount: 2)
        let animated = try #require(CGImageSourceCreateWithURL(files.talking as CFURL, nil))
        try #require(CGImageSourceGetCount(animated) == 2)

        #expect(throws: (any Error).self) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
    }

    @Test func accessoriesFollowOutfitsPosesAndMirroringInTheSameCaptureWindow() throws {
        let files = try Folders()
        let domain = "com.mrdemonwolf.echopaw.tests.wardrobe." + UUID().uuidString
        let preferences = try #require(UserDefaults(suiteName: domain))
        defer {
            files.remove()
            preferences.removePersistentDomain(forName: domain)
        }
        let art = files.source.appending(path: "art")
        try FileManager.default.createDirectory(at: art, withIntermediateDirectories: false)
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        let blue = CGColor(red: 0, green: 0, blue: 1, alpha: 1)
        let green = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
        let red = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
        for (filename, fill) in [("coat-idle.png", blue), ("coat-talk.png", green), ("coat-blink.png", blue), ("coat-talk-blink.png", green)] {
            try makePNG(width: 16, at: art.appending(path: filename), fill: fill)
        }
        try makePNG(width: 4, height: 4, at: art.appending(path: "headset.png"), fill: red)
        try Data(#"""
        {
          "version": 1,
          "anchors": {"head": {"x": 0.25, "y": 0.25}},
          "outfits": {"coat": {
            "name": "Coat", "idle": "art/coat-idle.png", "talking": "art/coat-talk.png",
            "blinking": "art/coat-blink.png", "talkingBlinking": "art/coat-talk-blink.png",
            "anchors": {"head": {"x": 0.75, "y": 0.25}}
          }},
          "props": {"headset": {"name": "Headset", "image": "art/headset.png", "anchor": "head"}}
        }
        """#.utf8).write(to: files.source.appending(path: "manifest.json"))

        let session = PreviewSession(preferences: preferences, characterStorage: files.storage)
        session.importCharacter(.success(files.source))
        #expect(session.characterError == nil)
        try FileManager.default.removeItem(at: files.source)
        session.blinksAutomatically = false
        session.setPreviewVisible(true)
        session.setAccessory("headset", enabled: true)
        #expect(try pixel(session, x: 4, y: 4).redComponent > 0.9)
        let before = Set(NSApp.windows.map(ObjectIdentifier.init))
        session.toggleCapture()
        defer { if session.isCaptureVisible { session.toggleCapture() } }
        let capture = try #require(NSApp.windows.first { !before.contains(ObjectIdentifier($0)) && $0.title == "EchoPaw Mascot" })

        session.selectOutfit("coat")
        #expect(session.accessoryIDs == ["headset"])
        #expect(try pixel(session, x: 12, y: 4).redComponent > 0.9)
        #expect(try pixel(session, x: 4, y: 4).alphaComponent == 0)
        #expect(try pixel(session, x: 2, y: 13).blueComponent > 0.9)
        session.previewBlink()
        #expect(session.isBlinking)
        #expect(try pixel(session, x: 12, y: 4).redComponent > 0.9)
        session.setMicrophoneActivity(true)
        #expect(session.isTalking && session.isBlinking)
        #expect(try pixel(session, x: 12, y: 4).redComponent > 0.9)
        #expect(try pixel(session, x: 2, y: 13).greenComponent > 0.9)
        session.setMirrored(true)
        #expect(try pixel(session, x: 3, y: 4).redComponent > 0.9)
        #expect(try pixel(session, x: 13, y: 13).greenComponent > 0.9)
        #expect(try pixel(session, x: 12, y: 4).alphaComponent == 0)
        #expect(capture.isVisible)
        let capturedImage = try #require((capture.contentView as? NSImageView)?.image)
        #expect(capturedImage === session.image)

        let restored = PreviewSession(preferences: preferences, characterStorage: files.storage)
        #expect(restored.outfitID == "coat" && restored.accessoryIDs == ["headset"] && restored.isMirrored)
        #expect(try pixel(restored, x: 3, y: 4).redComponent > 0.9)
    }

    @Test func rejectsUnsafeAccessoryPathsAndUnknownAnchorsWithoutReplacingThePack() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        _ = try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        let outside = files.root.appending(path: "overlay.png")
        try makePNG(width: 4, height: 4, at: outside)
        try FileManager.default.createSymbolicLink(at: files.source.appending(path: "linked.png"), withDestinationURL: outside)
        let manifest = files.source.appending(path: "manifest.json")
        for path in ["../overlay.png", "linked.png"] {
            try Data(#"{"version":1,"props":{"headset":{"image":"\#(path)"}}}"#.utf8).write(to: manifest)
            #expect(throws: PackError.self) { try CharacterPack.importFolder(files.source, storageRoot: files.storage) }
        }
        try Data(#"""
        {"version":1,"anchors":{"head":{"x":0.5,"y":0.5}},"outfits":{"coat":{
          "idle":"idle.png","talking":"talking.png","anchors":{"haed":{"x":0.6,"y":0.5}}
        }}}
        """#.utf8).write(to: manifest)
        #expect(throws: PackError.self) { try CharacterPack.importFolder(files.source, storageRoot: files.storage) }
        let saved = try #require(try CharacterPack.saved(storageRoot: files.storage))
        #expect(saved.accessories.isEmpty)
    }

    @Test func mirroringTheFallbackKeepsTheSavedPackErrorVisible() throws {
        let files = try Folders()
        let domain = "com.mrdemonwolf.echopaw.tests.wardrobe." + UUID().uuidString
        let preferences = try #require(UserDefaults(suiteName: domain))
        defer {
            files.remove()
            preferences.removePersistentDomain(forName: domain)
        }
        try FileManager.default.createDirectory(at: files.storage, withIntermediateDirectories: false)
        try Data("invalid pack".utf8).write(to: files.storage.appending(path: "character.plist"))
        preferences.set(true, forKey: "mirrorCharacter")
        let session = PreviewSession(preferences: preferences, characterStorage: files.storage)
        #expect(session.character?.name == "Blue wolf")
        #expect(session.isMirrored)
        #expect(session.characterError == PackError.savedUnavailable.errorDescription)
    }

    private func pixel(_ session: PreviewSession, x: Int, y: Int) throws -> NSColor {
        let image = try #require(session.image?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        return try #require(NSBitmapImageRep(cgImage: image).colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
    }

    private func makePNG(width: Int, height: Int = 16, at url: URL, frameCount: Int = 1, fill: CGColor? = nil) throws {
        let context = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        if let fill {
            context.setFillColor(fill)
            context.fill(CGRect(x: 1, y: 1, width: 2, height: 2))
        }
        let image = try #require(context.makeImage())
        let output = try #require(CGImageDestinationCreateWithURL(
            url as CFURL, UTType.png.identifier as CFString, frameCount, nil
        ))
        for _ in 0..<frameCount {
            CGImageDestinationAddImage(output, image, nil)
        }
        try #require(CGImageDestinationFinalize(output))
    }

    private struct Folders {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        var source: URL { root.appending(path: "Character") }
        var storage: URL { root.appending(path: "Storage") }
        var idle: URL { source.appending(path: "idle.png") }
        var talking: URL { source.appending(path: "talking.png") }

        init() throws {
            try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        }

        func remove() {
            try? FileManager.default.removeItem(at: root)
        }
    }
}
