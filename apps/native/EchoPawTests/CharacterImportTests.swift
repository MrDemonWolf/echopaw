//
//  CharacterImportTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Darwin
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
            let preferences = try TestPreferences()
            defer { preferences.remove() }
            let session = PreviewSession(preferences: preferences.defaults, testSuite: suite)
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
        // Picked files can have any name, so the error names the file and its pose, not talking.png.
        #expect(throws: PackError.canvasMismatch("speaking-wolf.png (Talking image)", base: "quiet-wolf.png (Idle image)")) {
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
        #expect(throws: PackError.canvasMismatch("blinking.png")) {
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
        #expect(throws: PackError.canvasMismatch("talking.png")) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
        try Data("Malformed content".utf8).write(to: files.talking)
        #expect(throws: PackError.invalidPNG("talking.png")) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
        let validBytes = try Data(contentsOf: files.idle)
        try validBytes.prefix(validBytes.count / 2).write(to: files.talking)
        #expect(throws: PackError.invalidPNG("talking.png")) {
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

        #expect(throws: PackError.sourceUnavailable("talking.png")) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
        // Both poses share one oversized canvas, so the 2048 px limit is the only reason to reject them.
        try FileManager.default.removeItem(at: files.talking)
        try makePNG(width: 2_049, at: files.idle)
        try makePNG(width: 2_049, at: files.talking)
        #expect(throws: PackError.canvasTooLarge("idle.png")) {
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

        #expect(throws: PackError.invalidPNG("talking.png")) {
            try CharacterPack.importFolder(files.source, storageRoot: files.storage)
        }
    }

    @Test func accessoriesFollowOutfitsPosesAndMirroringInTheSameCaptureWindow() async throws {
        let files = try Folders()
        let testPreferences = try TestPreferences()
        let preferences = testPreferences.defaults
        defer {
            files.remove()
            testPreferences.remove()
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
        // Looks draw off the main actor, so wait for each one before reading pixels.
        await session.waitForLook()
        #expect(try pixel(session, x: 4, y: 4).redComponent > 0.9)
        let before = Set(NSApp.windows.map(ObjectIdentifier.init))
        session.toggleCapture()
        defer { if session.isCaptureVisible { session.toggleCapture() } }
        let capture = try #require(NSApp.windows.first { !before.contains(ObjectIdentifier($0)) && $0.title == "EchoPaw Mascot" })

        session.selectOutfit("coat")
        await session.waitForLook()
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
        await session.waitForLook()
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
        // A reader that skipped the path check would open art/overlay.png, so a valid decoy waits there.
        let art = files.source.appending(path: "art")
        try FileManager.default.createDirectory(at: art, withIntermediateDirectories: false)
        try makePNG(width: 4, height: 4, at: art.appending(path: "overlay.png"))
        try FileManager.default.createSymbolicLink(at: files.source.appending(path: "linked.png"), withDestinationURL: outside)
        let manifest = files.source.appending(path: "manifest.json")
        for (path, error) in [("../overlay.png", PackError.invalidPath), ("linked.png", .sourceUnavailable("linked.png"))] {
            try Data(#"{"version":1,"props":{"headset":{"image":"\#(path)"}}}"#.utf8).write(to: manifest)
            #expect(throws: error) { try CharacterPack.importFolder(files.source, storageRoot: files.storage) }
        }
        try Data(#"""
        {"version":1,"anchors":{"head":{"x":0.5,"y":0.5}},"outfits":{"coat":{
          "idle":"idle.png","talking":"talking.png","anchors":{"haed":{"x":0.6,"y":0.5}}
        }}}
        """#.utf8).write(to: manifest)
        #expect(throws: PackError.invalidWardrobe) { try CharacterPack.importFolder(files.source, storageRoot: files.storage) }
        let saved = try #require(try CharacterPack.saved(storageRoot: files.storage))
        #expect(saved.accessories.isEmpty)
    }

    @Test func mirroringTheFallbackKeepsTheSavedPackErrorVisible() throws {
        let files = try Folders()
        let testPreferences = try TestPreferences()
        let preferences = testPreferences.defaults
        defer {
            files.remove()
            testPreferences.remove()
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
}

/// PackGuard checks every limit on its boundary with generated packs, and each hostile fixture
/// is built so the guard under test is the only thing that can reject it.
@MainActor
@Suite("PackGuard limits and hostile packs", .timeLimit(.minutes(1)))
struct PackGuardTests {
    // MARK: Byte caps

    @Test("Each source file can use exactly 16 MiB, and one more byte is rejected",
          arguments: ["idle.png", "talking.png", "blinking.png", "talking-blinking.png", "art/glasses.png"])
    func perFileByteCap(path: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        let file = files.file(path)

        // Zeros after IEND still decode, so the padded PNG is valid and only the cap is under test.
        try setSize(of: file, to: PackLimit.fileBytes)
        #expect(try files.importPack().accessories.map(\.id) == ["glasses"])
        try setSize(of: file, to: PackLimit.fileBytes + 1)
        #expect(throws: PackError.fileTooLarge(path)) { try files.importPack() }
    }

    @Test("Single image import uses the same 16 MiB cap")
    func singleImageByteCap() throws {
        let files = try Folders()
        defer { files.remove() }
        let idle = files.file("quiet-wolf.png")
        let speaking = files.file("speaking-wolf.png")
        try makePNG(width: 16, at: idle)
        try makePNG(width: 16, at: speaking)

        try setSize(of: speaking, to: PackLimit.fileBytes)
        _ = try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: files.storage)
        try setSize(of: speaking, to: PackLimit.fileBytes + 1)
        #expect(throws: PackError.fileTooLarge("speaking-wolf.png (Talking image)")) {
            try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: files.storage)
        }
    }

    @Test("The manifest can use exactly 64 KiB, and one more byte is rejected")
    func manifestByteCap() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        let json = Data(#"{"version":1,"name":"Padded wolf"}"#.utf8)

        // Trailing spaces keep the JSON valid while it grows to the cap.
        try (json + Data(repeating: 0x20, count: PackLimit.manifestBytes - json.count)).write(to: files.manifest)
        #expect(try files.importPack().name == "Padded wolf")
        try (json + Data(repeating: 0x20, count: PackLimit.manifestBytes + 1 - json.count)).write(to: files.manifest)
        #expect(throws: PackError.fileTooLarge("manifest.json")) { try files.importPack() }
    }

    @Test("A pack can read exactly 80 MiB of source files, and one more byte is rejected")
    func packByteBudget() throws {
        let files = try Folders()
        defer { files.remove() }
        // Sparse placeholders cost almost nothing on disk. The budget is spent while reading, before decoding.
        for name in ["idle.png", "talking.png", "blinking.png", "talking-blinking.png"] {
            try setSize(of: files.file(name), to: PackLimit.fileBytes)
        }
        try FileManager.default.createDirectory(at: files.file("art"), withIntermediateDirectories: false)
        try files.writeManifest(["version": 1, "outfits": ["wide": ["idle": "art/wide-idle.png", "talking": "art/wide-talking.png"]]])
        let manifestBytes = try Data(contentsOf: files.manifest).count
        let left = PackLimit.packBytes - 4 * PackLimit.fileBytes - manifestBytes
        try setSize(of: files.file("art/wide-idle.png"), to: left - 1)
        try setSize(of: files.file("art/wide-talking.png"), to: 1)

        // At exactly 80 MiB the budget holds, so decoding the placeholder idle.png is the first failure.
        #expect(throws: PackError.invalidPNG("idle.png")) { try files.importPack() }
        try setSize(of: files.file("art/wide-talking.png"), to: 2)
        #expect(throws: PackError.packTooLarge) { try files.importPack() }
    }

    @Test("Repeated references spend the byte budget every time they are read")
    func repeatedReferencesSpendTheByteBudget() throws {
        let files = try Folders()
        defer { files.remove() }
        try setSize(of: files.idle, to: PackLimit.fileBytes)
        try setSize(of: files.talking, to: PackLimit.fileBytes)
        let reuse = ["idle": "idle.png", "talking": "talking.png"]
        try files.writeManifest(["version": 1, "outfits": ["one": reuse, "two": reuse]])

        // Only 32 MiB sits on disk, but the outfits read it again and push the total past 80 MiB.
        // Counting each file once would pass the budget and fail on the placeholder idle.png instead.
        #expect(throws: PackError.packTooLarge) { try files.importPack() }
    }

    // MARK: Pixel limits

    @Test("A pack can decode exactly 16 Mi pixels, repeats included, and one more pixel is rejected")
    func pixelBudget() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: PackLimit.side, height: PackLimit.side, at: files.idle)
        try FileManager.default.copyItem(at: files.idle, to: files.talking)
        try FileManager.default.createDirectory(at: files.file("art"), withIntermediateDirectories: false)
        try makePNG(width: 1, height: 1, at: files.file("art/dot.png"))

        // The base poses plus one outfit that reuses them: four 2048 px decodes, 16 Mi pixels in all.
        let twin = ["twin": ["idle": "idle.png", "talking": "talking.png"]]
        try files.writeManifest(["version": 1, "outfits": twin])
        #expect(try files.importPack().outfits.map(\.id) == ["twin"])
        try files.writeManifest(["version": 1, "outfits": twin, "props": ["dot": ["image": "art/dot.png"]]])
        #expect(throws: PackError.packTooLarge) { try files.importPack() }
    }

    @Test("Poses over 2048 px on either side are rejected", arguments: [(2_049, 16), (16, 2_049)])
    func oversizedPoses(width: Int, height: Int) throws {
        let files = try Folders()
        defer { files.remove() }
        // Idle and talking share one canvas, so the 2048 px limit is the only reason to reject them.
        try makePNG(width: width, height: height, at: files.idle)
        try FileManager.default.copyItem(at: files.idle, to: files.talking)
        #expect(throws: PackError.canvasTooLarge("idle.png")) { try files.importPack() }
    }

    @Test("Poses at exactly 2048 px import", arguments: [(2_048, 16), (16, 2_048)])
    func posesAtTheSideLimit(width: Int, height: Int) throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: width, height: height, at: files.idle)
        try FileManager.default.copyItem(at: files.idle, to: files.talking)
        #expect(try files.importPack().idle.size == NSSize(width: width, height: height))
    }

    @Test("Props have the same 2048 px limit, even though they skip the canvas check")
    func propSideLimit() throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        let glasses = files.file("art/glasses.png")

        try makePNG(width: PackLimit.side, height: 1, at: glasses)
        #expect(try files.importPack().accessories.first?.image.width == PackLimit.side)
        try makePNG(width: PackLimit.side + 1, height: 1, at: glasses)
        #expect(throws: PackError.canvasTooLarge("Glasses")) { try files.importPack() }
    }

    // MARK: Manifest

    @Test("Manifest versions other than 1 are rejected", arguments: [0, 2, -1, Int.max])
    func unsupportedVersions(version: Int) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try files.writeManifest(["version": version])
        #expect(throws: PackError.unsupportedManifest) { try files.importPack() }
    }

    @Test("Manifests that do not decode are rejected", arguments: [
        "not json", "[]", "{}", #"{"version":"1"}"#, #"{"version":1.5}"#, #"{"version":null}"#,
        #"{"version":1,"outfits":[]}"#, #"{"version":1,"props":{"glasses":{"image":4}}}"#,
        #"{"version":1,"anchors":{"eyes":{"x":"left","y":0.5}}}"#,
    ])
    func undecodableManifests(json: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try Data(json.utf8).write(to: files.manifest)
        #expect(throws: PackError.invalidWardrobe) { try files.importPack() }
    }

    @Test("Unknown manifest fields are inert")
    func unknownManifestFieldsAreInert() throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        var manifest = glassesManifest()
        manifest["canvas"] = ["width": 16, "height": 16]
        manifest["attribution"] = "Artwork by Example Artist"
        manifest["expressions"] = ["attentive": ["idle": "art/attentive.png"]]
        try files.writeManifest(manifest)
        #expect(try files.importPack().accessories.map(\.id) == ["glasses"])
    }

    @Test("Outfit, prop and anchor lists accept their limit and reject one more before reading art",
          arguments: WardrobeList.allCases)
    func wardrobeListLimits(list: WardrobeList) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()

        try files.writeManifest(list.manifest(ids: list.ids(count: list.limit)))
        let pack = try files.importPack()
        switch list {
        case .outfits: #expect(pack.outfits.count == list.limit)
        case .props: #expect(pack.accessories.count == list.limit)
        case .anchors: break // Anchors stay private to the pack, so a clean import is the check.
        }
        try files.writeManifest(list.manifest(ids: list.ids(count: list.limit + 1), readable: false))
        #expect(throws: PackError.invalidWardrobe) { try files.importPack() }
    }

    @Test("Outfit, prop and anchor IDs must be short lowercase slugs",
          arguments: WardrobeList.allCases, malformedIDs)
    func malformedWardrobeIDs(list: WardrobeList, id: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try files.writeManifest(list.manifest(ids: [id], readable: false))
        #expect(throws: PackError.invalidWardrobe) { try files.importPack() }
    }

    @Test("IDs of up to 48 lowercase letters, digits, dashes and underscores import",
          arguments: WardrobeList.allCases, [String(repeating: "a", count: 48), "night-coat_2"])
    func wellFormedWardrobeIDs(list: WardrobeList, id: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try files.writeManifest(list.manifest(ids: [id]))
        _ = try files.importPack()
    }

    @Test("Anchors outside 0 to 1 are rejected before reading art",
          arguments: [(-0.01, 0.5), (1.01, 0.5), (0.5, -0.01), (0.5, 1.01)])
    func anchorsOffTheCanvas(x: Double, y: Double) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try files.writeManifest([
            "version": 1,
            "anchors": ["eyes": ["x": x, "y": y]],
            "props": ["probe": ["image": "art/missing.png"]],
        ])
        #expect(throws: PackError.invalidWardrobe) { try files.importPack() }
    }

    @Test("Anchors on the canvas edges import", arguments: [(0.0, 0.0), (1.0, 1.0)])
    func anchorsOnTheEdges(x: Double, y: Double) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try files.writeManifest(glassesManifest(["anchor": "eyes"], anchors: ["eyes": ["x": x, "y": y]]))
        #expect(try files.importPack().accessories.first?.anchor == "eyes")
    }

    @Test("Prop scale outside 0.05 to 4 or rotation outside ±360° is rejected before reading art",
          arguments: [(0.04, 0.0), (4.01, 0.0), (0.0, 0.0), (-1.0, 0.0), (1.0, -360.01), (1.0, 360.01), (1.0, 720.0)])
    func propTransformsOutOfRange(scale: Double, rotation: Double) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try files.writeManifest(glassesManifest(["image": "art/missing.png", "scale": scale, "rotationDegrees": rotation]))
        #expect(throws: PackError.invalidWardrobe) { try files.importPack() }
    }

    @Test("Prop scale and rotation at the range edges import", arguments: [(0.05, -360.0), (4.0, 360.0)])
    func propTransformsOnTheEdges(scale: Double, rotation: Double) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try files.writeManifest(glassesManifest(["scale": scale, "rotationDegrees": rotation]))
        let glasses = try #require(try files.importPack().accessories.first)
        #expect(glasses.scale == scale)
        #expect(glasses.rotationDegrees == rotation)
    }

    @Test("Props and outfits cannot use anchors the manifest never declared", arguments: [
        #"{"version":1,"props":{"glasses":{"image":"art/missing.png","anchor":"nose"}}}"#,
        #"{"version":1,"anchors":{"eyes":{"x":0.5,"y":0.5}},"outfits":{"coat":{"idle":"art/missing.png","talking":"art/missing.png","anchors":{"nose":{"x":0.5,"y":0.5}}}}}"#,
    ])
    func undeclaredAnchors(json: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try Data(json.utf8).write(to: files.manifest)
        #expect(throws: PackError.invalidWardrobe) { try files.importPack() }
    }

    @Test("Pack names drop control characters and stop at 80 characters", arguments: [
        ("\u{7}Wolf\n" + String(repeating: "a", count: 100), "Wolf" + String(repeating: "a", count: 76)),
        ("\u{1}\u{2}", "Imported character"),
        ("   ", "Imported character"),
    ])
    func packNames(name: String, expected: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        try files.writeManifest(["version": 1, "name": name])
        #expect(try files.importPack().name == expected)
    }

    @Test("Picked art named after a pose takes its folder's name, unless the folder is a generic one", arguments: [
        ("Fixture Otter/idle.png", "Fixture Otter"),
        ("Fixture Otter/Talking_Blink.png", "Fixture Otter"),
        ("Fixture Otter/idle blink.PNG", "Fixture Otter"),
        ("Fixture Otter/quiet-otter.png", "quiet-otter"),
        ("Fixture Otter/idle-final.png", "idle-final"),
        ("Downloads/idle.png", "Imported character"),
        ("desktop/IDLE.png", "Imported character"),
        ("Documents/talking.png", "Imported character"),
        ("Pictures/blink.png", "Imported character"),
    ])
    func pickedNames(path: String, expected: String) throws {
        let files = try Folders()
        defer { files.remove() }
        let idle = files.root.appending(path: path)
        let speaking = files.root.appending(path: "loud.png")
        try FileManager.default.createDirectory(at: idle.deletingLastPathComponent(), withIntermediateDirectories: true)
        try makePNG(width: 16, at: idle)
        try makePNG(width: 16, at: speaking)

        #expect(CharacterPack.pickedName(idle: idle) == expected)
        #expect(try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: files.storage).name == expected)
        try FileManager.default.removeItem(at: files.storage)
        #expect(try CharacterPack.startCharacter(idle: idle, speaking: speaking, storageRoot: files.storage).name == expected)
    }

    @Test("Picked art named after a pose in the home folder or at the disk root is an imported character")
    func pickedNamesInTopFolders() {
        let home = URL(filePath: NSHomeDirectory(), directoryHint: .isDirectory)
        #expect(CharacterPack.pickedName(idle: home.appending(path: "idle.png")) == "Imported character")
        #expect(CharacterPack.pickedName(idle: URL(filePath: "/talking.png")) == "Imported character")
        #expect(CharacterPack.pickedName(idle: home.appending(path: "Fixture Otter/idle.png")) == "Fixture Otter")
    }

    // MARK: Paths and file types

    @Test("Unsafe art paths are rejected, even with a decoy where a careless reader would look",
          arguments: unsafeArtPaths)
    func unsafeArtPathsAreRejected(path: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        let name = try #require(parts.last.map(String.init))
        try makePNG(width: 4, height: 4, at: (parts.count == 1 ? files.source : files.file("art")).appending(path: name))
        try makePNG(width: 4, height: 4, at: files.root.appending(path: "overlay.png"))
        try files.writeManifest(["version": 1, "props": ["overlay": ["image": path]]])
        #expect(throws: PackError.invalidPath) { try files.importPack() }
    }

    @Test("Plain PNG names at the pack root or directly in art import", arguments: safeArtPaths)
    func safeArtPathsImport(path: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try makePNG(width: 4, height: 4, at: files.file(path))
        try files.writeManifest(["version": 1, "props": ["overlay": ["image": path]]])
        #expect(try files.importPack().accessories.map(\.id) == ["overlay"])
    }

    @Test("Symlinks, FIFOs, folders and empty files are never read as pack files",
          arguments: HostileEntry.allCases, ["talking.png", "manifest.json", "art/glasses.png"])
    func nonRegularPackEntries(entry: HostileEntry, path: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try entry.replace(files.file(path), outside: files.root.appending(path: "outside"))
        #expect(throws: PackError.sourceUnavailable(path)) { try files.importPack() }
        #expect(try files.savedPack() == nil)
    }

    @Test("An art folder that is a symlink, FIFO or file is never opened",
          arguments: [HostileEntry.symlink, .fifo, .emptyFile])
    func hostileArtFolder(entry: HostileEntry) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        // The symlink points at the real art folder, moved outside the pack, so only no-follow stops it.
        try entry.replace(files.file("art"), outside: files.root.appending(path: "outside-art"))
        #expect(throws: PackError.sourceUnavailable("art/glasses.png")) { try files.importPack() }
    }

    @Test("Single image import never reads symlinks, FIFOs, folders or empty files", arguments: HostileEntry.allCases)
    func nonRegularSingleImages(entry: HostileEntry) throws {
        let files = try Folders()
        defer { files.remove() }
        let idle = files.file("quiet-wolf.png")
        let speaking = files.file("speaking-wolf.png")
        try makePNG(width: 16, at: idle)
        try makePNG(width: 16, at: speaking)
        try entry.replace(speaking, outside: files.root.appending(path: "outside.png"))
        #expect(throws: PackError.pickUnavailable("speaking-wolf.png (Talking image)")) {
            try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: files.storage)
        }
    }

    @Test("The chosen pack must be a real folder", arguments: FolderEntry.allCases)
    func chosenFolderMustBeReal(entry: FolderEntry) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        let chosen = files.root.appending(path: "Chosen")
        switch entry {
        case .symlink: try FileManager.default.createSymbolicLink(at: chosen, withDestinationURL: files.source)
        case .file: try Data("not a folder".utf8).write(to: chosen)
        case .missing: break
        }
        #expect(throws: PackError.folderUnavailable) {
            try CharacterPack.importFolder(chosen, storageRoot: files.storage)
        }
    }

    @Test("Missing required or referenced art names the file", arguments: ["idle.png", "talking.png", "art/glasses.png"])
    func missingArt(path: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try FileManager.default.removeItem(at: files.file(path))
        #expect(throws: PackError.sourceUnavailable(path)) { try files.importPack() }
    }

    @Test("Other image formats are rejected, even with a .png name",
          arguments: ["public.jpeg", "com.compuserve.gif", "public.tiff", "com.microsoft.bmp"])
    func otherImageFormats(type: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try imageData(width: 16, type: type).write(to: files.talking)
        #expect(throws: PackError.invalidPNG("talking.png")) { try files.importPack() }
    }

    @Test("Every pose must match the idle canvas height as well as its width",
          arguments: ["talking.png", "blinking.png", "talking-blinking.png"])
    func posesOneRowTaller(path: String) throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try makePNG(width: 16, height: 17, at: files.file(path))
        #expect(throws: PackError.canvasMismatch(path)) { try files.importPack() }
    }

    @Test("Outfit poses must match the base canvas")
    func outfitCanvasMismatch() throws {
        let files = try Folders()
        defer { files.remove() }
        try files.writeCompletePack()
        try makePNG(width: 16, at: files.file("art/coat-idle.png"))
        try makePNG(width: 16, height: 17, at: files.file("art/coat-talk.png"))
        try files.writeManifest(["version": 1, "outfits": ["coat": [
            "name": "Coat", "idle": "art/coat-idle.png", "talking": "art/coat-talk.png",
        ]]])
        #expect(throws: PackError.canvasMismatch("Coat talking")) { try files.importPack() }
    }

    // MARK: Saved pack

    @Test("A save that cannot finish keeps the previous pack and leaves no partial file")
    func failedSaveKeepsThePreviousPack() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        _ = try files.importPack()
        try files.writeManifest(["version": 1, "name": "Replacement"])
        let fileManager = FileManager.default
        try fileManager.setAttributes([.posixPermissions: 0o555], ofItemAtPath: files.storage.path)
        defer { try? fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: files.storage.path) }

        #expect(throws: PackError.saveFailed) { try files.importPack() }
        #expect(try fileManager.contentsOfDirectory(atPath: files.storage.path) == ["character.plist"])
        #expect(try files.savedPack()?.name == "Character")
    }

    @Test("A saved pack cut off halfway, or replaced with junk, fails closed", arguments: [true, false])
    func damagedSavedPack(truncated: Bool) throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        _ = try files.importPack()
        let data = try Data(contentsOf: files.savedFile)
        try (truncated ? data.prefix(data.count / 2) : Data("invalid pack".utf8)).write(to: files.savedFile)
        #expect(throws: PackError.savedUnavailable) { try files.savedPack() }
    }

    @Test("A saved pack that is a symlink, FIFO, folder or empty file fails closed", arguments: HostileEntry.allCases)
    func nonRegularSavedPack(entry: HostileEntry) throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        _ = try files.importPack()
        try entry.replace(files.savedFile, outside: files.root.appending(path: "outside.plist"))
        #expect(throws: PackError.savedUnavailable) { try files.savedPack() }
    }

    @Test("A saved pack can use exactly 80 MiB plus two manifests, and one more byte is never read")
    func savedPackByteCap() throws {
        let files = try Folders()
        defer { files.remove() }
        let pose = try imageData(width: 16)
        // An empty name leaves only the XML around it, so the name can fill the file to the cap exactly.
        try writeSavedPackXML(to: files.savedFile, pose: pose, nameBytes: 0)
        let overhead = try fileSize(of: files.savedFile)

        try writeSavedPackXML(to: files.savedFile, pose: pose, nameBytes: PackLimit.storedBytes - overhead)
        try #require(try fileSize(of: files.savedFile) == PackLimit.storedBytes)
        #expect(try files.savedPack()?.name == String(repeating: "a", count: 80))

        // Only the name grows, and long names are trimmed on load, so without the cap this would still load.
        try writeSavedPackXML(to: files.savedFile, pose: pose, nameBytes: PackLimit.storedBytes - overhead + 1)
        try #require(try fileSize(of: files.savedFile) == PackLimit.storedBytes + 1)
        #expect(throws: PackError.savedUnavailable) { try files.savedPack() }
    }

    @Test("An untampered saved wardrobe loads")
    func untamperedSavedWardrobe() throws {
        let files = try Folders()
        defer { files.remove() }
        try writeSavedPack(savedWardrobe(nil), to: files.savedFile)
        let pack = try #require(try files.savedPack())
        #expect(pack.outfits.map(\.id) == ["coat"])
        #expect(pack.accessories.map(\.id) == ["glasses"])
    }

    @Test("A tampered saved wardrobe is checked again and fails closed", arguments: SavedWardrobeTamper.allCases)
    func tamperedSavedWardrobe(tamper: SavedWardrobeTamper) throws {
        let files = try Folders()
        defer { files.remove() }
        try writeSavedPack(savedWardrobe(tamper), to: files.savedFile)
        #expect(throws: PackError.savedUnavailable) { try files.savedPack() }
    }

    @Test("A saved prop at the scale and rotation edges loads", arguments: [(0.05, -360.0), (4.0, 360.0)])
    func savedPropOnTheEdges(scale: Double, rotation: Double) throws {
        let files = try Folders()
        defer { files.remove() }
        try writeSavedPack(savedWardrobe(nil, scale: scale, rotation: rotation), to: files.savedFile)
        let glasses = try #require(try files.savedPack()?.accessories.first)
        #expect(glasses.scale == scale)
        #expect(glasses.rotationDegrees == rotation)
    }

    @Test("A saved PNG can use exactly 16 MiB")
    func savedPNGAtTheByteCap() throws {
        let files = try Folders()
        defer { files.remove() }
        try writeSavedPack(savedWardrobe(nil, idleBytes: PackLimit.fileBytes), to: files.savedFile)
        #expect(try files.savedPack()?.idle.size == NSSize(width: 16, height: 16))
    }

    @Test("Apply images refuses a pack the saved size cap would reject and keeps the saved character")
    func applyImagesKeepsTheSavedSizeCap() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        try FileManager.default.createDirectory(at: files.file("art"), withIntermediateDirectories: false)
        try files.writeManifest(["version": 1, "outfits": ["a": ["idle": "art/a-idle.png", "talking": "art/a-talking.png"]]])
        let idle = files.root.appending(path: "quiet.png")
        let speaking = files.root.appending(path: "loud.png")
        // About 64 MiB of saved extras plus two new poses near the 16 MiB file cap. Each file is padded
        // to its own size, so no two PNGs are identical and the saved file holds every byte.
        let extras = ["blinking.png", "talking-blinking.png", "art/a-idle.png", "art/a-talking.png"].map(files.file)
        for (index, url) in (extras + [idle, speaking]).enumerated() {
            try makePNG(width: 16, at: url)
            try setSize(of: url, to: PackLimit.fileBytes - index)
        }
        _ = try files.importPack()
        let before = try Data(contentsOf: files.savedFile)

        #expect(throws: PackError.packTooLarge) {
            try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: files.storage)
        }
        #expect(try Data(contentsOf: files.savedFile) == before)
        #expect(try files.savedPack()?.outfits.map(\.id) == ["a"])
    }

    @Test("Apply images treats a saved pack that fails PackGuard like one that will not open")
    func applyImagesReplacesASavedPackThatFailsPackGuard() throws {
        let files = try Folders()
        defer { files.remove() }
        // The plist decodes, but nine props break the wardrobe limit, so launch would refuse it.
        try writeSavedPack(savedWardrobe(.nineProps), to: files.savedFile)
        let idle = files.file("quiet.png")
        let speaking = files.file("loud.png")
        try makePNG(width: 16, at: idle)
        try makePNG(width: 16, at: speaking)

        let confirmation = #expect(throws: CharacterPack.ReplacementNeedsConfirmation.self) {
            try CharacterPack.importImages(idle: idle, speaking: speaking, storageRoot: files.storage, askingFirst: true)
        }
        #expect(confirmation?.savedName == nil)
        #expect(confirmation?.removals == [])
        let pack = try CharacterPack.startCharacter(idle: idle, speaking: speaking, storageRoot: files.storage)
        #expect(pack.name == "quiet")
        #expect(pack.accessories.isEmpty)
        #expect(try files.savedPack()?.name == "quiet")
    }

    private func glassesManifest(_ prop: [String: Any] = [:], anchors: [String: Any] = [:]) -> [String: Any] {
        let glasses: [String: Any] = ["name": "Glasses", "image": "art/glasses.png"]
        return ["version": 1, "anchors": anchors, "props": ["glasses": glasses.merging(prop) { $1 }]]
    }

    /// A saved pack with one outfit, one prop and one anchor, with at most one field made hostile.
    /// `scale`, `rotation` and `idleBytes` set the untampered prop and idle pose for edge cases.
    private func savedWardrobe(_ tamper: SavedWardrobeTamper?, scale: Double = 1, rotation: Double = 0,
                               idleBytes: Int? = nil) throws -> SavedPackFixture {
        typealias Outfit = CharacterWardrobeAssets.Outfit
        typealias Accessory = CharacterWardrobeAssets.Accessory
        let pose = try imageData(width: 16)
        let poses = CharacterPoseAssets(idle: pose, talking: pose, blinking: nil, talkingBlinking: nil)
        let lens = try imageData(width: 4, height: 4)
        func glasses(image: Data? = nil, anchor: String = "eyes", scale: Double = 1, rotation: Double = 0) -> Accessory {
            Accessory(name: "Glasses", image: image ?? lens, anchor: anchor, scale: scale, rotationDegrees: rotation)
        }
        var outfits = ["coat": Outfit(name: "Coat", poses: poses, anchors: ["eyes": CharacterAnchor(x: 0.6, y: 0.4)])]
        var props = ["glasses": glasses(scale: scale, rotation: rotation)]
        var anchors = ["eyes": CharacterAnchor(x: 0.5, y: 0.4)]
        var idle = idleBytes.map { padded(pose, to: $0) } ?? pose

        switch tamper {
        case nil: break
        case .nineOutfits: for index in 1...8 { outfits["coat\(index)"] = outfits["coat"] }
        case .nineProps: for index in 1...8 { props["glasses\(index)"] = glasses() }
        case .seventeenAnchors: for index in 1...16 { anchors["eyes\(index)"] = .center }
        case .outfitIDNotASlug: outfits["Coat"] = outfits.removeValue(forKey: "coat")
        case .propIDNotASlug: props["Glasses"] = props.removeValue(forKey: "glasses")
        case .anchorOffCanvas: anchors["eyes"] = CharacterAnchor(x: 1.5, y: 0.4)
        case .anchorNaN: anchors["eyes"] = CharacterAnchor(x: .nan, y: 0.4)
        case .undeclaredOutfitAnchor: outfits["coat"] = Outfit(name: "Coat", poses: poses, anchors: ["nose": .center])
        case .undeclaredPropAnchor: props["glasses"] = glasses(anchor: "nose")
        case .scaleTooSmall: props["glasses"] = glasses(scale: 0.01)
        case .scaleTooLarge: props["glasses"] = glasses(scale: 4.01)
        case .scaleNaN: props["glasses"] = glasses(scale: .nan)
        case .rotationTooFar: props["glasses"] = glasses(rotation: 400)
        case .rotationTooNegative: props["glasses"] = glasses(rotation: -360.01)
        case .rotationInfinite: props["glasses"] = glasses(rotation: .infinity)
        case .outfitCanvasMismatch:
            let wide = CharacterPoseAssets(idle: try imageData(width: 24), talking: pose, blinking: nil, talkingBlinking: nil)
            outfits["coat"] = Outfit(name: "Coat", poses: wide, anchors: [:])
        case .oversizedProp: props["glasses"] = glasses(image: try imageData(width: PackLimit.side + 1, height: 1))
        // Well under the saved file cap, so only the per-PNG byte check can reject it.
        case .oversizedPNG: idle = padded(pose, to: PackLimit.fileBytes + 1)
        }
        return SavedPackFixture(idle: idle, talking: pose, wardrobe: CharacterWardrobeAssets(outfits: outfits, props: props, anchors: anchors))
    }
}

// MARK: - Fixtures

private let mebibyte = 1_024 * 1_024

/// PackGuard limits, mirrored from CharacterPack.swift and CharacterWardrobe.swift so each test can sit
/// exactly on a boundary. Loosening or tightening either copy alone fails a test.
private enum PackLimit {
    static let fileBytes = 16 * mebibyte
    static let packBytes = 80 * mebibyte
    static let manifestBytes = 64 * 1_024
    static let storedBytes = packBytes + 2 * manifestBytes
    static let side = 2_048
}

private let malformedIDs = ["Coat", "", String(repeating: "a", count: 49), "co at", "coat.png", "\u{E7}oat", "coat/1"]

private let unsafeArtPaths = [
    "../overlay.png", "/overlay.png", "art/../overlay.png", "./overlay.png", "art/./overlay.png",
    "art//overlay.png", "art/sub/overlay.png", "ART/overlay.png", "assets/overlay.png", "%2e%2e/overlay.png",
    ".overlay.png", "art/.overlay.png", "over lay.png", "art\\overlay.png", "C:overlay.png", "ov\u{E9}rlay.png",
    "over\u{7}lay.png", String(repeating: "a", count: 117) + ".png", "art/overlay.txt", "overlay",
]

private let safeArtPaths = [
    "overlay.png", "art/overlay.png", "art/Over_lay-1.2.png", "art/overlay.PNG",
    "art/" + String(repeating: "a", count: 116) + ".png",
]

enum WardrobeList: String, CaseIterable, Sendable {
    case outfits, props, anchors

    var limit: Int { self == .anchors ? 16 : 8 }

    func ids(count: Int) -> [String] { (0..<count).map { "item\($0)" } }

    /// A version 1 manifest with one entry per ID. Unreadable entries point at missing art, so an
    /// invalidWardrobe error proves the manifest was rejected before any art was read.
    func manifest(ids: [String], readable: Bool = true) -> [String: Any] {
        let art = readable ? "art/glasses.png" : "art/missing.png"
        let entry: [String: Any] = switch self {
        case .outfits: readable ? ["idle": "idle.png", "talking": "talking.png"] : ["idle": art, "talking": art]
        case .props: ["image": art]
        case .anchors: ["x": 0.5, "y": 0.5]
        }
        var manifest: [String: Any] = ["version": 1, rawValue: Dictionary(uniqueKeysWithValues: ids.map { ($0, entry) })]
        if self == .anchors, !readable { manifest["props"] = ["probe": ["image": art]] }
        return manifest
    }
}

/// Entries that are not plain files. The original moves outside the pack first, so a symlink points
/// at valid content and only the no-follow guard can stop it.
enum HostileEntry: CaseIterable, Sendable {
    case symlink, fifo, directory, emptyFile

    func replace(_ url: URL, outside: URL) throws {
        try FileManager.default.moveItem(at: url, to: outside)
        switch self {
        case .symlink: try FileManager.default.createSymbolicLink(at: url, withDestinationURL: outside)
        case .fifo: try #require(mkfifo(url.path, 0o600) == 0)
        case .directory: try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        case .emptyFile: try #require(FileManager.default.createFile(atPath: url.path, contents: Data()))
        }
    }
}

enum FolderEntry: CaseIterable, Sendable {
    case symlink, file, missing
}

enum SavedWardrobeTamper: CaseIterable, Sendable {
    case nineOutfits, nineProps, seventeenAnchors, outfitIDNotASlug, propIDNotASlug, anchorOffCanvas, anchorNaN
    case undeclaredOutfitAnchor, undeclaredPropAnchor, scaleTooSmall, scaleTooLarge, scaleNaN
    case rotationTooFar, rotationTooNegative, rotationInfinite, outfitCanvasMismatch, oversizedProp, oversizedPNG
}

/// Mirrors the private saved pack layout, so a test can write a saved file that import would never produce.
private struct SavedPackFixture: Encodable {
    var name = "Saved wolf"
    let idle: Data
    let talking: Data
    let wardrobe: CharacterWardrobeAssets
}

private struct Folders {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var source: URL { root.appending(path: "Character") }
    var storage: URL { root.appending(path: "Storage") }
    var idle: URL { source.appending(path: "idle.png") }
    var talking: URL { source.appending(path: "talking.png") }
    var manifest: URL { source.appending(path: "manifest.json") }
    var savedFile: URL { storage.appending(path: "character.plist") }

    init() throws {
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    }

    /// A file inside the pack, such as `art/glasses.png`.
    func file(_ path: String) -> URL { source.appending(path: path) }

    /// Writes a valid 16 px pack: all four poses, plus a 4 px Glasses prop at art/glasses.png named by the manifest.
    func writeCompletePack() throws {
        for name in ["idle.png", "talking.png", "blinking.png", "talking-blinking.png"] {
            try makePNG(width: 16, at: file(name))
        }
        try FileManager.default.createDirectory(at: file("art"), withIntermediateDirectories: false)
        try makePNG(width: 4, height: 4, at: file("art/glasses.png"))
        try writeManifest(["version": 1, "props": ["glasses": ["name": "Glasses", "image": "art/glasses.png"]]])
    }

    func writeManifest(_ manifest: [String: Any]) throws {
        try JSONSerialization.data(withJSONObject: manifest, options: .sortedKeys).write(to: self.manifest)
    }

    @MainActor func importPack() throws -> CharacterPack {
        try CharacterPack.importFolder(source, storageRoot: storage)
    }

    @MainActor func savedPack() throws -> CharacterPack? {
        try CharacterPack.saved(storageRoot: storage)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

private func imageData(
    width: Int, height: Int = 16, type: String = UTType.png.identifier, frameCount: Int = 1, fill: CGColor? = nil
) throws -> Data {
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
    let data = NSMutableData()
    let output = try #require(CGImageDestinationCreateWithData(data as CFMutableData, type as CFString, frameCount, nil))
    for _ in 0..<frameCount {
        CGImageDestinationAddImage(output, image, nil)
    }
    try #require(CGImageDestinationFinalize(output))
    return data as Data
}

private func makePNG(width: Int, height: Int = 16, at url: URL, frameCount: Int = 1, fill: CGColor? = nil) throws {
    try imageData(width: width, height: height, frameCount: frameCount, fill: fill).write(to: url)
}

/// Grows or shrinks a file in place. New bytes read as zeros and stay sparse on APFS, so a 16 MiB fixture is instant.
private func setSize(of url: URL, to size: Int) throws {
    if !FileManager.default.fileExists(atPath: url.path) {
        try #require(FileManager.default.createFile(atPath: url.path, contents: nil))
    }
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.truncate(atOffset: UInt64(size))
}

/// Appends zeros after the PNG's end. Zeros after IEND still decode, so only a byte cap can reject the result.
private func padded(_ data: Data, to size: Int) -> Data {
    data + Data(count: size - data.count)
}

private func fileSize(of url: URL) throws -> Int {
    try #require(FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
}

private func writeSavedPack(_ pack: SavedPackFixture, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    try encoder.encode(pack).write(to: url)
}

/// Streams an XML property list in the saved pack layout. The name is `nameBytes` copies of "a", written
/// 1 MiB at a time, so the file can pass the saved size cap while memory use stays flat.
private func writeSavedPackXML(to url: URL, pose: Data, nameBytes: Int) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try #require(FileManager.default.createFile(atPath: url.path, contents: nil))
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    let art = pose.base64EncodedString()
    let head = #"<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>"#
        + "<key>idle</key><data>\(art)</data><key>talking</key><data>\(art)</data><key>name</key><string>"
    try handle.write(contentsOf: Data(head.utf8))
    let chunk = Data(repeating: UInt8(ascii: "a"), count: mebibyte)
    var remaining = nameBytes
    while remaining > 0 {
        try handle.write(contentsOf: chunk.prefix(remaining))
        remaining -= min(remaining, chunk.count)
    }
    try handle.write(contentsOf: Data("</string></dict></plist>".utf8))
}

// MARK: - Blink images picked on the Character page

/// The blink frame a test picks on the Character page.
enum BlinkSlot: CaseIterable, Sendable {
    case blinking, talkingBlinking

    /// The name PackGuard reports for this frame when `file` was picked for it: the file, then its pose.
    func label(_ file: String) -> String { "\(file) (\(self == .blinking ? "Idle blink" : "Talking blink") image)" }

    @MainActor func frame(in pack: CharacterPack) -> NSImage? {
        self == .blinking ? pack.blinking : pack.talkingBlinking
    }
}

/// Whether a picked blink comes with new Idle and Talking art or goes onto the saved character alone.
enum ApplyMode: CaseIterable, Sendable {
    case withBaseArt, blinkOnly
}

/// A picked blink frame takes every PackGuard check that Idle and Talking take, whether it comes with new
/// base art or goes onto the saved character alone. Each error names the picked file and its pose, and each
/// rejection leaves the saved character byte for byte as it was.
@MainActor
@Suite("Blink images picked on the Character page", .timeLimit(.minutes(1)))
struct PickedBlinkImageTests {
    @Test("A blink on another canvas is rejected", arguments: BlinkSlot.allCases, ApplyMode.allCases)
    func canvasMismatch(slot: BlinkSlot, mode: ApplyMode) throws {
        let files = try Folders()
        defer { files.remove() }
        let before = try saveBasePack(in: files)
        let pick = files.root.appending(path: "eyes-shut.png")

        for (width, height) in [(24, 24), (16, 17)] {
            try makePNG(width: width, height: height, at: pick)
            #expect(throws: PackError.canvasMismatch(slot.label("eyes-shut.png"), base: idleName(mode))) {
                try apply(pick, as: slot, mode, in: files)
            }
            #expect(try Data(contentsOf: files.savedFile) == before)
        }
    }

    @Test("An animated PNG or another format named .png is rejected",
          arguments: BlinkSlot.allCases, ApplyMode.allCases)
    func notAStaticPNG(slot: BlinkSlot, mode: ApplyMode) throws {
        let files = try Folders()
        defer { files.remove() }
        let before = try saveBasePack(in: files)
        let pick = files.root.appending(path: "eyes-shut.png")
        let animated = try imageData(width: 16, frameCount: 2)
        let source = try #require(CGImageSourceCreateWithData(animated as CFData, nil))
        try #require(CGImageSourceGetCount(source) == 2)
        let others = try ["public.jpeg", "com.compuserve.gif", "public.tiff", "com.microsoft.bmp"].map {
            try imageData(width: 16, type: $0)
        }

        for data in [animated] + others {
            try data.write(to: pick)
            #expect(throws: PackError.invalidPNG(slot.label("eyes-shut.png"))) { try apply(pick, as: slot, mode, in: files) }
            #expect(try Data(contentsOf: files.savedFile) == before)
        }
    }

    @Test("A blink over 2048 px is rejected", arguments: BlinkSlot.allCases, ApplyMode.allCases)
    func oversizedBlink(slot: BlinkSlot, mode: ApplyMode) throws {
        let files = try Folders()
        defer { files.remove() }
        let before = try saveBasePack(in: files)
        let pick = files.root.appending(path: "eyes-shut.png")
        try makePNG(width: PackLimit.side + 1, height: 16, at: pick)

        #expect(throws: PackError.canvasTooLarge(slot.label("eyes-shut.png"))) { try apply(pick, as: slot, mode, in: files) }
        #expect(try Data(contentsOf: files.savedFile) == before)
    }

    @Test("A picked blink can use exactly 16 MiB, and one more byte is rejected",
          arguments: BlinkSlot.allCases, ApplyMode.allCases)
    func blinkByteCap(slot: BlinkSlot, mode: ApplyMode) throws {
        let files = try Folders()
        defer { files.remove() }
        _ = try saveBasePack(in: files)
        let pick = files.root.appending(path: "eyes-shut.png")
        try makePNG(width: 16, at: pick)

        // Zeros after IEND still decode, so the padded PNG is valid and only the cap is under test.
        try setSize(of: pick, to: PackLimit.fileBytes)
        let pack = try apply(pick, as: slot, mode, in: files)
        #expect(slot.frame(in: pack) != nil)
        let before = try Data(contentsOf: files.savedFile)
        try setSize(of: pick, to: PackLimit.fileBytes + 1)
        #expect(throws: PackError.fileTooLarge(slot.label("eyes-shut.png"))) { try apply(pick, as: slot, mode, in: files) }
        #expect(try Data(contentsOf: files.savedFile) == before)
    }

    @Test("A picked blink is never read through a symlink, FIFO, folder or empty file",
          arguments: BlinkSlot.allCases, ApplyMode.allCases)
    func hostileBlink(slot: BlinkSlot, mode: ApplyMode) throws {
        let files = try Folders()
        defer { files.remove() }
        let before = try saveBasePack(in: files)

        for entry in HostileEntry.allCases {
            let pick = files.root.appending(path: "eyes-shut-\(entry).png")
            try makePNG(width: 16, at: pick)
            try entry.replace(pick, outside: files.root.appending(path: "outside-\(entry).png"))
            #expect(throws: PackError.pickUnavailable(slot.label(pick.lastPathComponent))) {
                try apply(pick, as: slot, mode, in: files)
            }
            #expect(try Data(contentsOf: files.savedFile) == before)
        }
    }

    @Test("A blink alone cannot push a saved pack past 16 Mi decoded pixels", arguments: BlinkSlot.allCases)
    func blinkOnlyPixelBudget(slot: BlinkSlot) throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: PackLimit.side, height: PackLimit.side, at: files.idle)
        try FileManager.default.copyItem(at: files.idle, to: files.talking)
        let pick = files.root.appending(path: "eyes-shut.png")
        try FileManager.default.copyItem(at: files.idle, to: pick)

        // Without an outfit, the base poses and the blink decode 12 Mi pixels, so the blink fits.
        _ = try files.importPack()
        let pack = try apply(pick, as: slot, .blinkOnly, in: files)
        #expect(slot.frame(in: pack) != nil)

        // The base poses plus one outfit that reuses them already decode exactly 16 Mi pixels.
        try files.writeManifest(["version": 1, "outfits": ["twin": ["idle": "idle.png", "talking": "talking.png"]]])
        #expect(try files.importPack().outfits.map(\.id) == ["twin"])
        let before = try Data(contentsOf: files.savedFile)
        #expect(throws: PackError.packTooLarge) { try apply(pick, as: slot, .blinkOnly, in: files) }
        #expect(try Data(contentsOf: files.savedFile) == before)
    }

    @Test("Blink images alone refuse a pack the saved size cap would reject")
    func blinkOnlySavedSizeCap() throws {
        let files = try Folders()
        defer { files.remove() }
        try makePNG(width: 16, at: files.idle)
        try makePNG(width: 16, at: files.talking)
        try FileManager.default.createDirectory(at: files.file("art"), withIntermediateDirectories: false)
        let poses = ["idle", "talking", "blinking", "talkingBlinking"]
        try files.writeManifest(["version": 1, "outfits": ["a": Dictionary(uniqueKeysWithValues: poses.map {
            ($0, "art/a-\($0).png")
        })]])
        let blink = files.root.appending(path: "eyes-shut.png")
        let talkingBlink = files.root.appending(path: "talk-shut.png")
        // About 64 MiB of saved outfit frames plus two blinks near the 16 MiB file cap. Each file is padded
        // to its own size, so no two PNGs are identical and the saved file holds every byte.
        for (index, url) in (poses.map { files.file("art/a-\($0).png") } + [blink, talkingBlink]).enumerated() {
            try makePNG(width: 16, at: url)
            try setSize(of: url, to: PackLimit.fileBytes - index)
        }
        _ = try files.importPack()
        let before = try Data(contentsOf: files.savedFile)

        #expect(throws: PackError.packTooLarge) {
            try CharacterPack.importImages(idle: nil, speaking: nil, blinking: blink, talkingBlinking: talkingBlink,
                                           storageRoot: files.storage)
        }
        #expect(try Data(contentsOf: files.savedFile) == before)

        try makePNG(width: 16, at: blink)
        try makePNG(width: 16, at: talkingBlink)
        let pack = try CharacterPack.importImages(idle: nil, speaking: nil, blinking: blink,
                                                  talkingBlinking: talkingBlink, storageRoot: files.storage)
        #expect(pack.blinking != nil && pack.talkingBlinking != nil)
        #expect(pack.outfits.map(\.id) == ["a"])
    }

    @Test("Blink images alone need a saved character, and Idle and Talking only apply together")
    func baseImagesNeeded() throws {
        let files = try Folders()
        defer { files.remove() }
        let idle = files.file("quiet.png")
        let speaking = files.file("loud.png")
        let blink = files.file("eyes-shut.png")
        for url in [idle, speaking, blink] {
            try makePNG(width: 16, at: url)
        }
        let picks: [(idle: URL?, speaking: URL?, blinking: URL?, talkingBlinking: URL?)] = [
            (nil, nil, blink, nil), (nil, nil, nil, blink), (nil, nil, blink, blink),
            (idle, nil, nil, nil), (nil, speaking, nil, nil), (idle, nil, blink, nil), (nil, speaking, nil, blink),
            (nil, nil, nil, nil),
        ]

        for pick in picks {
            #expect(throws: PackError.baseImagesNeeded) {
                try CharacterPack.importImages(idle: pick.idle, speaking: pick.speaking, blinking: pick.blinking,
                                               talkingBlinking: pick.talkingBlinking, storageRoot: files.storage)
            }
            #expect(!FileManager.default.fileExists(atPath: files.savedFile.path))
        }
    }

    @Test("Blink images alone refuse a saved character that will not open or fails PackGuard",
          arguments: [false, true])
    func blinkOnlyNeedsAWorkingSavedCharacter(failsPackGuard: Bool) throws {
        let files = try Folders()
        defer { files.remove() }
        if failsPackGuard {
            // The plist decodes, but nine props break the wardrobe limit, so launch would refuse it.
            let lens = try imageData(width: 4, height: 4)
            let glasses = CharacterWardrobeAssets.Accessory(name: "Glasses", image: lens, anchor: nil, scale: 1,
                                                            rotationDegrees: 0)
            let props = Dictionary(uniqueKeysWithValues: (1...9).map { ("glasses\($0)", glasses) })
            let pose = try imageData(width: 16)
            try writeSavedPack(SavedPackFixture(idle: pose, talking: pose, wardrobe: CharacterWardrobeAssets(
                outfits: [:], props: props, anchors: [:]
            )), to: files.savedFile)
        } else {
            try FileManager.default.createDirectory(at: files.storage, withIntermediateDirectories: true)
            try Data("invalid pack".utf8).write(to: files.savedFile)
        }
        let before = try Data(contentsOf: files.savedFile)
        let pick = files.file("eyes-shut.png")
        try makePNG(width: 16, at: pick)

        for slot in BlinkSlot.allCases {
            #expect(throws: PackError.savedUnavailable) { try apply(pick, as: slot, .blinkOnly, in: files) }
            #expect(try Data(contentsOf: files.savedFile) == before)
        }
    }

    /// Saves a 16 px pack without blink frames and writes 16 px Idle and Talking picks beside it.
    /// Returns the saved bytes, so a test can show that a rejection left them alone.
    private func saveBasePack(in files: Folders) throws -> Data {
        for url in [files.idle, files.talking, files.root.appending(path: "quiet.png"),
                    files.root.appending(path: "loud.png")] {
            try makePNG(width: 16, at: url)
        }
        _ = try files.importPack()
        return try Data(contentsOf: files.savedFile)
    }

    /// The Idle frame a picked blink has to match: the picked quiet.png, or the saved character's own.
    private func idleName(_ mode: ApplyMode) -> String {
        mode == .withBaseArt ? "quiet.png (Idle image)" : "the saved Idle image"
    }

    /// Applies `pick` in `slot`, together with the Idle and Talking picks in `withBaseArt` mode.
    @discardableResult
    private func apply(_ pick: URL, as slot: BlinkSlot, _ mode: ApplyMode, in files: Folders) throws -> CharacterPack {
        let base = mode == .withBaseArt
        return try CharacterPack.importImages(
            idle: base ? files.root.appending(path: "quiet.png") : nil,
            speaking: base ? files.root.appending(path: "loud.png") : nil,
            blinking: slot == .blinking ? pick : nil,
            talkingBlinking: slot == .talkingBlinking ? pick : nil,
            storageRoot: files.storage
        )
    }
}
