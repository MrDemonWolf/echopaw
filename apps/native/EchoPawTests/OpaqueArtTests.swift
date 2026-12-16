//
//  OpaqueArtTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import EchoPaw

/// After PackGuard accepts and decodes a character, the Character page warns when the Idle image has a solid
/// background, because OBS shows that as a box around the character. Every fixture here is synthetic.
@MainActor
@Suite("Art with no transparent background")
struct OpaqueArtTests {
    enum Art: String, CaseIterable, Sendable {
        /// Nothing drawn.
        case empty
        /// A character in the middle of the canvas.
        case centered
        /// A body cut off by the bottom edge, which is common and fine.
        case touchesBottom
        /// A character that fills the canvas side to side and is cut off at the bottom.
        case fillsWidth
        /// A solid background.
        case solid
        /// A solid card with small rounded corners.
        case roundedCard
        /// A PNG saved without an alpha channel.
        case noAlphaChannel

        var hasOpaqueBorder: Bool { [.solid, .roundedCard, .noAlphaChannel].contains(self) }
    }

    @Test("Only art whose edge is nearly all opaque is flagged", arguments: Art.allCases)
    func flagsOnlySolidEdges(_ art: Art) throws {
        let source = try #require(CGImageSourceCreateWithData(try Self.png(art) as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(CharacterPack.hasOpaqueBorder(image) == art.hasOpaqueBorder)
    }

    @Test("The starter wolf has a transparent background")
    func starterWolfIsTransparent() throws {
        #expect(try !CharacterPack.sample().idleHasOpaqueBorder)
    }

    @Test("Folder import, picked images and the saved copy all carry the check", arguments: [Art.solid, .centered])
    func everyImportPathChecks(_ art: Art) throws {
        let files = try ArtFolders()
        defer { files.remove() }
        try files.writePack(idle: art)

        #expect(try CharacterPack.importFolder(files.pack, storageRoot: files.storage).idleHasOpaqueBorder
            == art.hasOpaqueBorder)
        #expect(try CharacterPack.saved(storageRoot: files.storage)?.idleHasOpaqueBorder == art.hasOpaqueBorder)
        try FileManager.default.removeItem(at: files.storage)
        let picked = try CharacterPack.importImages(idle: files.pack.appending(path: "idle.png"),
                                                    speaking: files.pack.appending(path: "talking.png"),
                                                    storageRoot: files.storage)
        #expect(picked.idleHasOpaqueBorder == art.hasOpaqueBorder)
    }

    /// The announcement used to follow the flag alone, so opaque art that replaced opaque art was silent.
    @Test("Each opaque art gets its own announcement key, and transparent art none")
    func announcementFollowsTheArt() throws {
        let files = try ArtFolders()
        defer { files.remove() }
        try files.writePack(idle: .solid)
        let session = files.session()
        #expect(CharacterView.opaqueArtKey(for: session.character) == nil, "The starter wolf is transparent")

        session.importCharacter(.success(files.pack))
        let first = try #require(CharacterView.opaqueArtKey(for: session.character))
        #expect(CharacterView.opaqueArtKey(for: session.character) == first, "Reading it again is no change")
        session.importCharacter(.success(files.pack))
        let second = try #require(CharacterView.opaqueArtKey(for: session.character))
        #expect(second != first, "New opaque art is a new change")

        session.useSample()
        #expect(CharacterView.opaqueArtKey(for: session.character) == nil)
    }

    @Test("Only the Idle image is sampled")
    func onlyIdleCounts() throws {
        let files = try ArtFolders()
        defer { files.remove() }
        try files.writePack(idle: .centered, talking: .solid)
        #expect(try !CharacterPack.importFolder(files.pack, storageRoot: files.storage).idleHasOpaqueBorder)
    }

    @Test("The notice fits the minimum window beside a load error", arguments: [true, false])
    func noticeFits(inspector: Bool) throws {
        let files = try ArtFolders()
        defer { files.remove() }
        try files.writePack(idle: .solid)
        let session = files.session()
        session.importCharacter(.success(files.pack))
        try #require(session.character?.idleHasOpaqueBorder == true)
        // A rejected folder keeps the opaque character on screen and adds an error above the notice.
        session.importCharacter(.success(files.root.appending(path: "missing")))
        try #require(session.characterError != nil)

        let minimum = NSHostingController(rootView: CharacterView(session: session, inspector: .constant(inspector)))
            .sizeThatFits(in: .zero)
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= EP.workspaceMinWidth - EP.sidebarWidth)
    }

    /// A 64 px synthetic PNG for each case. Core Graphics puts y = 0 at the bottom.
    private static func png(_ art: Art) throws -> Data {
        let side = 64
        let alpha: CGImageAlphaInfo = art == .noAlphaChannel ? .noneSkipLast : .premultipliedLast
        let context = try #require(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: alpha.rawValue
        ))
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.7, alpha: 1))
        switch art {
        case .empty: break
        case .centered: context.fill(CGRect(x: 12, y: 12, width: 40, height: 40))
        case .touchesBottom: context.fill(CGRect(x: 16, y: 0, width: 32, height: 40))
        case .fillsWidth: context.fill(CGRect(x: 0, y: 0, width: side, height: 48))
        case .solid, .noAlphaChannel: context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        case .roundedCard:
            context.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: side, height: side),
                                   cornerWidth: 2, cornerHeight: 2, transform: nil))
            context.fillPath()
        }
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let output = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, nil)
        try #require(CGImageDestinationFinalize(output))
        return data as Data
    }

    /// A throwaway pack folder, storage folder and preferences suite.
    @MainActor
    private struct ArtFolders {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "EchoPawOpaqueArt-" + UUID().uuidString, directoryHint: .isDirectory)
        /// Keeps the plist inside `root`, so `remove()` deletes it with the folder.
        var suite: String { TestPreferences.domain(in: root) }
        var pack: URL { root.appending(path: "Fixture Otter", directoryHint: .isDirectory) }
        var storage: URL { root.appending(path: "Characters", directoryHint: .isDirectory) }

        init() throws {
            try FileManager.default.createDirectory(at: pack, withIntermediateDirectories: true)
        }

        func writePack(idle: Art, talking: Art? = nil) throws {
            try OpaqueArtTests.png(idle).write(to: pack.appending(path: "idle.png"))
            try OpaqueArtTests.png(talking ?? idle).write(to: pack.appending(path: "talking.png"))
        }

        func session() -> PreviewSession {
            PreviewSession(preferences: UserDefaults(suiteName: suite) ?? .standard, characterStorage: storage)
        }

        func remove() {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
    }
}
