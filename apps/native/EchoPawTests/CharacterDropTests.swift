//
//  CharacterDropTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Darwin
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import EchoPaw

/// Drag and drop on the Character page. The stage takes exactly one folder, through the same import as Import
/// Character Folder, and a pose row takes exactly one regular PNG as a pending pick. Nothing a drop brings in is
/// decoded before PackGuard checks it. Every file here is synthetic.
@MainActor
@Suite("Character drag and drop")
struct CharacterDropTests {
    @Test("A folder dropped on the stage is imported and clears the pending picks")
    func folderOnStage() throws {
        let drop = try DropWorkspace()
        defer { drop.remove() }
        try drop.writePack()
        drop.characterImport.picks[.idle] = try drop.writePNG("loose/quiet.png")

        #expect(drop.characterImport.dropOnStage([drop.pack]))
        #expect(drop.session.character?.name == "Fixture Otter")
        #expect(!drop.session.usesStarterWolf)
        #expect(drop.session.characterError == nil)
        #expect(drop.characterImport.picks.isEmpty)
    }

    @Test("A PNG dropped on a pose row is only a pending pick until Apply images")
    func pngOnPose() throws {
        let drop = try DropWorkspace()
        defer { drop.remove() }
        let quiet = try drop.writePNG("loose/quiet.png")

        for slot in CharacterImport.Slot.allCases {
            #expect(drop.characterImport.dropOnPose([quiet], slot: slot))
            #expect(drop.characterImport.picks[slot] == quiet)
        }
        #expect(drop.session.usesStarterWolf)
        #expect(drop.session.characterError == nil)
        #expect(!FileManager.default.fileExists(atPath: drop.savedFile.path))
    }

    @Test("A dropped PNG is not opened until PackGuard checks it at Apply images")
    func droppedPNGWaitsForPackGuard() throws {
        let drop = try DropWorkspace()
        defer { drop.remove() }
        // Not a PNG inside. A drop that decoded anything would fail here instead of at Apply images.
        let fake = drop.root.appending(path: "loose/fake.png")
        try FileManager.default.createDirectory(at: fake.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not a png".utf8).write(to: fake)
        let loud = try drop.writePNG("loose/loud.png")
        let before = drop.session.image

        #expect(drop.characterImport.dropOnPose([fake], slot: .idle))
        #expect(drop.characterImport.dropOnPose([loud], slot: .talking))
        #expect(drop.session.characterError == nil)
        #expect(drop.session.image === before)

        drop.characterImport.applyPicks()
        #expect(drop.session.characterError == PackError.invalidPNG("fake.png (Idle image)").errorDescription)
        #expect(drop.session.usesStarterWolf)
        #expect(drop.session.image === before)
        #expect(!FileManager.default.fileExists(atPath: drop.savedFile.path))
        // A failed Apply keeps the picks, so the streamer can fix one and try again.
        #expect(drop.characterImport.picks.count == 2)
    }

    @Test("A dropped folder goes through PackGuard, which refuses a pose that is a symbolic link")
    func droppedFolderGoesThroughPackGuard() throws {
        let drop = try DropWorkspace()
        defer { drop.remove() }
        try drop.writePack()
        let talking = drop.pack.appending(path: "talking.png")
        let outside = drop.root.appending(path: "outside.png")
        try FileManager.default.moveItem(at: talking, to: outside)
        try FileManager.default.createSymbolicLink(at: talking, withDestinationURL: outside)
        let before = drop.session.image

        // The drop itself is one real folder, so it is accepted and PackGuard gives the reason.
        #expect(drop.characterImport.dropOnStage([drop.pack]))
        #expect(drop.session.characterError == PackError.sourceUnavailable("talking.png").errorDescription)
        #expect(drop.session.usesStarterWolf)
        #expect(drop.session.image === before)
        #expect(!FileManager.default.fileExists(atPath: drop.savedFile.path))
    }

    enum Refused: String, CaseIterable, Sendable {
        case nothing, twoFolders, folderAndPNG, png, textFile, jpegFile, symlinkToFolder, webAddress, missing
    }

    @Test("The stage refuses anything but exactly one folder, before opening it", arguments: Refused.allCases)
    func stageRefuses(_ refused: Refused) throws {
        let drop = try DropWorkspace()
        defer { drop.remove() }
        try drop.writePack()
        let before = drop.session.image

        #expect(!drop.characterImport.dropOnStage(try drop.urls(for: refused)))
        #expect(drop.session.characterError == DropRefusal.stage.errorDescription)
        #expect(drop.session.usesStarterWolf)
        #expect(drop.session.image === before)
        #expect(!FileManager.default.fileExists(atPath: drop.savedFile.path))
    }

    enum RefusedPose: String, CaseIterable, Sendable {
        case nothing, twoPNGs, folder, textFile, jpegFile, symlinkToPNG, aliasToPNG, fifo, webAddress, missing
    }

    @Test("A pose row refuses anything but exactly one regular PNG", arguments: RefusedPose.allCases)
    func poseRefuses(_ refused: RefusedPose) throws {
        let drop = try DropWorkspace()
        defer { drop.remove() }
        let urls = try drop.urls(for: refused)

        #expect(!drop.characterImport.dropOnPose(urls, slot: .talking))
        #expect(drop.characterImport.picks.isEmpty)
        #expect(drop.session.characterError == DropRefusal.pose.errorDescription)
        #expect(drop.session.usesStarterWolf)
    }

    @Test("A refused drop keeps the picks already waiting")
    func refusedDropKeepsPicks() throws {
        let drop = try DropWorkspace()
        defer { drop.remove() }
        let quiet = try drop.writePNG("loose/quiet.png")
        drop.characterImport.picks[.idle] = quiet

        #expect(!drop.characterImport.dropOnPose([quiet, quiet], slot: .idle))
        #expect(!drop.characterImport.dropOnStage([quiet]))
        #expect(drop.characterImport.picks == [.idle: quiet])
    }
}

/// A throwaway pack folder, loose files, storage folder and preferences suite, with a session showing the starter
/// wolf and its import model.
@MainActor
private struct DropWorkspace {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "EchoPawDrop-" + UUID().uuidString, directoryHint: .isDirectory)
    /// Keeps the plist inside `root`, so `remove()` deletes it with the folder.
    var suite: String { TestPreferences.domain(in: root) }
    let session: PreviewSession
    let characterImport: CharacterImport

    var pack: URL { root.appending(path: "Fixture Otter", directoryHint: .isDirectory) }
    var storage: URL { root.appending(path: "Characters", directoryHint: .isDirectory) }
    var savedFile: URL { storage.appending(path: "character.plist") }

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let preferences = try #require(UserDefaults(suiteName: TestPreferences.domain(in: root)))
        let session = PreviewSession(preferences: preferences,
                                     characterStorage: root.appending(path: "Characters", directoryHint: .isDirectory))
        try #require(session.usesStarterWolf)
        self.session = session
        characterImport = CharacterImport(session: session)
    }

    func writePack() throws {
        try writePNG("Fixture Otter/idle.png")
        try writePNG("Fixture Otter/talking.png")
    }

    /// Writes a transparent 16 px PNG with a small filled square.
    @discardableResult
    func writePNG(_ path: String) throws -> URL {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let context = try #require(CGContext(
            data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 4, y: 4, width: 8, height: 8))
        let image = try #require(context.makeImage())
        let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, nil)
        try #require(CGImageDestinationFinalize(output))
        return url
    }

    func urls(for refused: CharacterDropTests.Refused) throws -> [URL] {
        switch refused {
        case .nothing: return []
        case .twoFolders:
            let second = root.appending(path: "Second", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)
            return [pack, second]
        case .folderAndPNG: return [pack, pack.appending(path: "idle.png")]
        case .png: return [pack.appending(path: "idle.png")]
        case .textFile: return [try writeText("notes.txt")]
        case .jpegFile: return [try writeJPEG()]
        case .symlinkToFolder:
            let link = root.appending(path: "Linked Otter")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: pack)
            return [link]
        case .webAddress: return [try #require(URL(string: "https://example.com/otter/"))]
        case .missing: return [root.appending(path: "Gone", directoryHint: .isDirectory)]
        }
    }

    func urls(for refused: CharacterDropTests.RefusedPose) throws -> [URL] {
        switch refused {
        case .nothing: return []
        case .twoPNGs: return [try writePNG("loose/quiet.png"), try writePNG("loose/loud.png")]
        case .folder:
            try writePack()
            return [pack]
        case .textFile: return [try writeText("quiet.txt")]
        case .jpegFile: return [try writeJPEG()]
        case .symlinkToPNG:
            let target = try writePNG("loose/quiet.png")
            let link = root.appending(path: "linked.png")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
            return [link]
        case .aliasToPNG:
            let target = try writePNG("loose/quiet.png")
            let alias = root.appending(path: "alias.png")
            try URL.writeBookmarkData(try target.bookmarkData(options: .suitableForBookmarkFile), to: alias)
            return [alias]
        case .fifo:
            let fifo = root.appending(path: "pipe.png")
            try #require(mkfifo(fifo.path, 0o600) == 0)
            return [fifo]
        case .webAddress: return [try #require(URL(string: "https://example.com/quiet.png"))]
        case .missing: return [root.appending(path: "gone.png")]
        }
    }

    private func writeText(_ name: String) throws -> URL {
        let url = root.appending(path: name)
        try Data("idle".utf8).write(to: url)
        return url
    }

    private func writeJPEG() throws -> URL {
        let png = try writePNG("loose/photo.png")
        let source = try #require(CGImageSourceCreateWithURL(png as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let url = root.appending(path: "photo.jpg")
        let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, nil)
        try #require(CGImageDestinationFinalize(output))
        return url
    }

    func remove() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: root)
    }
}
