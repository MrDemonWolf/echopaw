//
//  LookComposeTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import ImageIO
import os
import Testing
@testable import EchoPaw

/// Outfit, accessory and mirror looks draw off the main actor, a newer pick always wins, and a drawn look comes back
/// from the cache unchanged (design review round 2, B20). Every pack here is synthetic.
@MainActor
@Suite("Character looks", .timeLimit(.minutes(1)))
struct LookComposeTests {
    private static let mirrored = CharacterLook(outfitID: nil, accessoryIDs: [], mirrored: true)
    private static let hat = CharacterLook(outfitID: nil, accessoryIDs: ["hat"], mirrored: false)

    @Test("A toggle takes the pick at once, and the look shows once it is drawn off the main actor")
    func drawsOffTheMainActor() async throws {
        let pack = try LookPack()
        defer { pack.remove() }
        let threads = DrawThreads()
        pack.preferences.defaults.set(true, forKey: "mirrorCharacter")
        // At launch the saved look is drawn before the first frame, on the main thread.
        let session = pack.session(draw: threads.draw)
        #expect(session.isMirrored)
        #expect(threads.onMain == [true])
        #expect(try pixel(session, x: 14, y: 1).redComponent > 0.9, "The saved look shows from the first frame")

        let before = session.image
        session.setMirrored(false)
        #expect(session.image !== before, "Unmirrored needs no drawing, so it shows at once")
        let unmirrored = session.image
        session.setAccessory("hat", enabled: true)
        #expect(session.accessoryIDs == ["hat"], "The pick changes at once")
        #expect(session.image === unmirrored, "The look shows only once it is drawn")
        await session.waitForLook()
        #expect(session.image !== unmirrored)
        #expect(threads.onMain == [true, false], "A toggle draws off the main thread")
        #expect(try pixel(session, x: 8, y: 8).greenComponent > 0.9)
        #expect(pack.preferences.defaults.stringArray(forKey: "accessoryIDs") == ["hat"])
    }

    @Test("A newer pick wins, whichever look finishes first", arguments: [true, false])
    func newestPickWins(olderFinishesFirst: Bool) async throws {
        let pack = try LookPack()
        defer { pack.remove() }
        let gate = DrawGate()
        let composer = CharacterLookComposer(draw: gate.draw)
        let character = try pack.character()
        let shown = ShownLooks()
        for look in [Self.mirrored, Self.hat] {
            composer.request(look, of: character) { result in
                if case .success = result { shown.looks.append(look) }
            }
        }
        #expect(shown.looks.isEmpty)

        if olderFinishesFirst {
            gate.release(mirrored: true)
            try await waitUntil { composer.staleLooksDropped == 1 }
            #expect(shown.looks.isEmpty, "The older look never shows, even when it is ready first")
            gate.release(mirrored: false)
            await composer.settle()
        } else {
            gate.release(mirrored: false)
            await composer.settle()
            gate.release(mirrored: true)
            try await waitUntil { composer.staleLooksDropped == 1 }
        }
        #expect(shown.looks == [Self.hat])
    }

    @Test("A drawn look comes back from the cache at once and matches a fresh draw")
    func cacheReturnsTheSameLook() async throws {
        let pack = try LookPack()
        defer { pack.remove() }
        let threads = DrawThreads()
        let session = pack.session(draw: threads.draw)
        session.setMirrored(true)
        await session.waitForLook()
        let mirrored = try #require(session.image)
        session.setMirrored(false)
        session.setMirrored(true)
        #expect(session.image === mirrored, "The cached look shows before setMirrored returns")
        #expect(threads.onMain.count == 1, "The cached look is not drawn again")

        let recipe = try #require(try pack.character().recipe(for: Self.mirrored))
        let first = try recipe.draw()
        let second = try recipe.draw()
        for (a, b) in [(first.idle, second.idle), (first.talking, second.talking)] {
            #expect(a.dataProvider?.data as Data? == b.dataProvider?.data as Data?, "Drawing is deterministic")
        }
        let cached = try #require(mirrored.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(cached.dataProvider?.data as Data? == first.idle.dataProvider?.data as Data?)
    }

    @Test("A new character drops a look still drawing")
    func newCharacterDropsTheLook() async throws {
        let pack = try LookPack()
        defer { pack.remove() }
        let gate = DrawGate()
        let session = pack.session(draw: gate.draw)
        session.setMirrored(true)
        session.useSample()
        let starter = try #require(session.character)
        #expect(!session.isMirrored)
        gate.release(mirrored: true)
        try await waitUntil { gate.finished == 1 }
        // The stale look would land on the main actor next, so give it every chance to.
        try await Task.sleep(for: .milliseconds(100))
        #expect(session.image === starter.idle)
        #expect(!session.isMirrored)
        #expect(!pack.preferences.defaults.bool(forKey: "mirrorCharacter"))
    }

    @Test("A look that cannot be drawn puts the pick back and says why")
    func failedLookKeepsTheShownLook() async throws {
        let pack = try LookPack()
        defer { pack.remove() }
        let session = pack.session { _ in throw PackError.renderFailed }
        let before = session.image
        session.setMirrored(true)
        #expect(session.isMirrored)
        await session.waitForLook()
        #expect(!session.isMirrored)
        #expect(session.image === before)
        #expect(session.characterError == PackError.renderFailed.errorDescription)
    }

    private func pixel(_ session: PreviewSession, x: Int, y: Int) throws -> NSColor {
        let image = try #require(session.image?.cgImage(forProposedRect: nil, context: nil, hints: nil))
        return try #require(NSBitmapImageRep(cgImage: image).colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
    }

    private func waitUntil(_ predicate: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(2)) }
        try #require(predicate())
    }
}

/// A 16 px pack with a red mark at its top-left corner and a 4 px green hat at its center.
@MainActor
private struct LookPack {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "EchoPawLooks-" + UUID().uuidString, directoryHint: .isDirectory)
    let preferences: TestPreferences
    var source: URL { root.appending(path: "Pack", directoryHint: .isDirectory) }
    var storage: URL { root.appending(path: "Characters", directoryHint: .isDirectory) }

    init() throws {
        preferences = try TestPreferences()
        try FileManager.default.createDirectory(at: source.appending(path: "art"), withIntermediateDirectories: true)
        let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        for name in ["idle", "talking", "blinking", "talking-blinking"] {
            try Self.writePNG(source.appending(path: name + ".png"), side: 16, mark: red)
        }
        try Self.writePNG(source.appending(path: "art/hat.png"), side: 4,
                          mark: CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1), fills: true)
        try Data(#"{"version": 1, "props": {"hat": {"name": "Hat", "image": "art/hat.png"}}}"#.utf8)
            .write(to: source.appending(path: "manifest.json"))
        _ = try CharacterPack.importFolder(source, storageRoot: storage)
    }

    func character() throws -> CharacterPack {
        try #require(try CharacterPack.saved(storageRoot: storage))
    }

    func session(draw: @escaping CharacterLookComposer.Draw) -> PreviewSession {
        PreviewSession(preferences: preferences.defaults, characterStorage: storage, schedule: { _, _ in Task {} },
                       drawLook: draw)
    }

    func remove() {
        preferences.remove()
        try? FileManager.default.removeItem(at: root)
    }

    /// A transparent square with a 2 x 2 mark at its top-left corner, or filled with the mark.
    static func writePNG(_ url: URL, side: Int, mark: CGColor, fills: Bool = false) throws {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(mark)
        // CoreGraphics counts rows from the bottom, so the top-left corner is at the last rows.
        context.fill(fills ? CGRect(x: 0, y: 0, width: side, height: side) : CGRect(x: 0, y: side - 2, width: 2, height: 2))
        let image = try #require(context.makeImage())
        let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, nil)
        try #require(CGImageDestinationFinalize(output))
    }
}

/// The looks a composer showed, in order.
@MainActor
private final class ShownLooks {
    var looks: [CharacterLook] = []
}

/// Records whether each look was drawn on the main thread.
private final class DrawThreads: Sendable {
    private let record = OSAllocatedUnfairLock(initialState: [Bool]())

    var onMain: [Bool] { record.withLock { $0 } }

    func draw(_ recipe: CharacterLookRecipe) throws -> CharacterLookRecipe.Poses {
        record.withLock { $0.append(Thread.isMainThread) }
        return try recipe.draw()
    }
}

/// Holds the mirrored look and the unmirrored one apart until the test releases each. Its drawing ignores cancellation,
/// so only the composer's own check can keep a stale look off screen.
private final class DrawGate: Sendable {
    private let mirroredGate = DispatchSemaphore(value: 0)
    private let unmirroredGate = DispatchSemaphore(value: 0)
    private let done = OSAllocatedUnfairLock(initialState: 0)

    /// How many looks finished drawing.
    var finished: Int { done.withLock { $0 } }

    func release(mirrored: Bool) {
        (mirrored ? mirroredGate : unmirroredGate).signal()
    }

    func draw(_ recipe: CharacterLookRecipe) throws -> CharacterLookRecipe.Poses {
        _ = (recipe.mirrored ? mirroredGate : unmirroredGate).wait(timeout: .now() + 10)
        defer { done.withLock { $0 += 1 } }
        // The poses as they came, which is enough to tell a shown look from a dropped one.
        return recipe.poses
    }
}
