//
//  CharacterLook.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit

/// What the streamer picked on the Character page: an outfit, the accessories that are on, and mirroring.
struct CharacterLook: Hashable, Sendable {
    var outfitID: String?
    var accessoryIDs: Set<String>
    var mirrored: Bool

    /// The pack's own poses, unmirrored, with nothing on.
    static let base = Self(outfitID: nil, accessoryIDs: [], mirrored: false)
}

/// One look's drawing work, as plain images, so it can be drawn off the main actor. The same recipe always draws the
/// same pixels, whichever thread draws it.
struct CharacterLookRecipe: Sendable {
    /// The four pose slots, as images that can cross to another thread.
    struct Poses: Sendable {
        let idle: CGImage
        let talking: CGImage
        let blinking: CGImage?
        let talkingBlinking: CGImage?
    }

    struct Layer: Sendable {
        let image: CGImage
        let anchor: CharacterAnchor
        let scale: Double
        let rotationDegrees: Double
    }

    let poses: Poses
    /// Every pose shares the Idle canvas, which PackGuard checks on import.
    let size: CGSize
    let layers: [Layer]
    let mirrored: Bool

    /// Mirrors each pose, then draws the accessories over it in order. A cancelled draw stops between poses.
    func draw() throws -> Poses {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { throw PackError.renderFailed }

        func draw(_ image: CGImage) throws -> CGImage {
            try Task.checkCancellation()
            guard let canvas = CGContext(data: nil, width: image.width, height: image.height,
                                         bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw PackError.renderFailed }
            let width = CGFloat(image.width)
            let height = CGFloat(image.height)
            if mirrored {
                canvas.translateBy(x: width, y: 0)
                canvas.scaleBy(x: -1, y: 1)
            }
            canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            for layer in layers {
                let layerWidth = CGFloat(layer.image.width) * layer.scale
                let layerHeight = CGFloat(layer.image.height) * layer.scale
                canvas.saveGState()
                canvas.translateBy(x: width * layer.anchor.x, y: height * (1 - layer.anchor.y))
                canvas.rotate(by: -layer.rotationDegrees * .pi / 180)
                canvas.draw(layer.image, in: CGRect(x: -layerWidth / 2, y: -layerHeight / 2,
                                                    width: layerWidth, height: layerHeight))
                canvas.restoreGState()
            }
            guard let result = canvas.makeImage() else { throw PackError.renderFailed }
            return result
        }

        return try Poses(idle: draw(poses.idle), talking: draw(poses.talking),
                         blinking: poses.blinking.map(draw), talkingBlinking: poses.talkingBlinking.map(draw))
    }
}

/// Draws looks off the main actor and keeps the last few, so an outfit, accessory or mirror toggle never stalls the app.
/// Before this, mirroring four 2048 x 2048 poses held the main actor for 130 to 370 ms on an M-series Mac, by format
/// (benchmark, 2026-12-16), and the design review measured 690 ms (round 2, B20). Only the newest request shows: a look
/// still drawing when another is picked is dropped, whichever finishes first.
@MainActor
final class CharacterLookComposer {
    typealias Draw = @Sendable (CharacterLookRecipe) throws -> CharacterLookRecipe.Poses

    /// Drawn looks kept for the character on screen. Two cover flipping a toggle back and forth, and at the PackGuard
    /// limit each one holds 64 MB of pixels.
    static let cacheLimit = 2

    private let draw: Draw
    /// Most recently used last.
    private var cache: [(look: CharacterLook, poses: CharacterPoses)] = []
    private var generation: UInt64 = 0
    private var drawing: Task<Void, Never>?
    /// Looks that finished after a newer request or a reset and were never shown.
    private(set) var staleLooksDropped = 0

    /// Pass `draw` only in tests, to decide when each look finishes.
    init(draw: @escaping Draw = { try $0.draw() }) {
        self.draw = draw
    }

    /// Forgets every drawn look and drops any look still drawing, for a new character.
    func reset() {
        generation &+= 1
        drawing?.cancel()
        drawing = nil
        cache.removeAll()
    }

    /// Calls `show` with the look's poses. A look that needs no drawing, or that is cached, shows before this returns.
    /// Any other look is drawn off the main actor and shows later, unless a newer request or a reset comes first. With
    /// `waits`, it is drawn on this thread instead, as at launch, so the first frame already has the saved look.
    func request(_ look: CharacterLook, of character: CharacterPack, waits: Bool = false,
                 show: @escaping @MainActor (Result<CharacterPoses, any Error>) -> Void) {
        generation &+= 1
        drawing?.cancel()
        drawing = nil

        let recipe: CharacterLookRecipe?
        do {
            recipe = try character.recipe(for: look)
        } catch {
            show(.failure(error))
            return
        }
        guard let recipe else {
            show(.success(character.poses(outfitID: look.outfitID)))
            return
        }
        if let index = cache.firstIndex(where: { $0.look == look }) {
            let entry = cache.remove(at: index)
            cache.append(entry)
            show(.success(entry.poses))
            return
        }
        if waits {
            show(Result { try draw(recipe) }.map { keep(look, recipe: recipe, drawn: $0) })
            return
        }

        let expected = generation
        // A different name from the property, so the waiting path above still reads the property. Swift 6.3.3 in
        // Xcode 26.6 rejected `let draw = draw` here as a capture before declaration (CI run 49889525316, 2026-12-16).
        let drawLook = draw
        let work = Task.detached(priority: .userInitiated) { Result { try drawLook(recipe) } }
        drawing = Task { [weak self] in
            let drawn = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            guard let self else { return }
            // A newer request or a reset came first, so this look is stale.
            guard generation == expected else {
                staleLooksDropped += 1
                return
            }
            drawing = nil
            show(drawn.map { keep(look, recipe: recipe, drawn: $0) })
        }
    }

    /// Waits until no look is drawing. Tests use it, and the app never waits.
    func settle() async {
        while let drawing {
            await drawing.value
            if self.drawing == drawing { return }
        }
    }

    /// Wraps the drawn images for the views and keeps the look for a quick return.
    private func keep(_ look: CharacterLook, recipe: CharacterLookRecipe,
                      drawn: CharacterLookRecipe.Poses) -> CharacterPoses {
        func image(_ drawn: CGImage) -> NSImage { NSImage(cgImage: drawn, size: recipe.size) }
        let poses = CharacterPoses(idle: image(drawn.idle), talking: image(drawn.talking),
                                   blinking: drawn.blinking.map(image), talkingBlinking: drawn.talkingBlinking.map(image))
        cache.removeAll { $0.look == look }
        cache.append((look, poses))
        if cache.count > Self.cacheLimit { cache.removeFirst(cache.count - Self.cacheLimit) }
        return poses
    }
}
