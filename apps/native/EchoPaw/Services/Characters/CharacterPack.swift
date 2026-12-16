//
//  CharacterPack.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Darwin
import ImageIO
import UniformTypeIdentifiers

@MainActor
struct CharacterPack {
    let poses: CharacterPoses
    let name: String
    let outfits: [CharacterOutfit]
    let accessories: [CharacterAccessory]
    /// True when nearly all of the Idle image's outer edge is opaque, so OBS would show a box around the character.
    let idleHasOpaqueBorder: Bool
    private let anchors: [String: CharacterAnchor]

    var idle: NSImage { poses.idle }
    var talking: NSImage { poses.talking }
    var blinking: NSImage? { poses.blinking }
    var talkingBlinking: NSImage? { poses.talkingBlinking }

    private static let maximumPNGBytes = 16 * 1024 * 1024
    private static let maximumPackBytes = 80 * 1024 * 1024
    private static let maximumManifestBytes = 64 * 1024
    private static let maximumStoredBytes = maximumPackBytes + 2 * maximumManifestBytes
    private static let maximumDimension = 2_048
    private static let fileFlags = O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC
    private static let importedFallbackName = "Imported character"

    static func sample() throws -> Self {
        func sampleData(_ name: String) throws -> Data? {
            let bundle = Bundle.main
            let url = bundle.url(forResource: name, withExtension: "png", subdirectory: "SampleCharacter")
                ?? bundle.url(forResource: name, withExtension: "png")
            guard let url else { return nil }
            return try Data(contentsOf: url)
        }

        guard let idle = try sampleData("idle"), let talking = try sampleData("talking") else {
            throw PackError.sampleUnavailable
        }
        return try Self(StoredPack(
            name: "Blue wolf",
            idle: idle,
            talking: talking,
            blinking: sampleData("blinking"),
            talkingBlinking: sampleData("talking-blinking")
        ))
    }

    static func saved(storageRoot: URL? = nil) throws -> Self? {
        guard let stored = try savedStoredPack(storageRoot: storageRoot) else { return nil }
        do {
            return try Self(stored)
        } catch {
            throw PackError.savedUnavailable
        }
    }

    private static func savedStoredPack(storageRoot: URL?) throws -> StoredPack? {
        let url = try storageFile(in: storageRoot)
        let file = open(url.path, fileFlags)
        if file < 0, errno == ENOENT { return nil }
        guard file >= 0 else { throw PackError.savedUnavailable }
        defer { close(file) }

        do {
            let data = try read(file, maximumBytes: maximumStoredBytes, name: url.lastPathComponent)
            return try PropertyListDecoder().decode(StoredPack.self, from: data)
        } catch {
            throw PackError.savedUnavailable
        }
    }

    /// True when an imported character file exists, even one that no longer opens.
    static func hasSaved(storageRoot: URL? = nil) -> Bool {
        guard let url = try? storageFile(in: storageRoot) else { return false }
        var info = stat()
        return lstat(url.path, &info) == 0
    }

    /// Deletes the saved imported character, then its folder when nothing else is left in it.
    static func removeSaved(storageRoot: URL? = nil) throws {
        let url = try storageFile(in: storageRoot)
        // unlink never follows a link or empties a folder, so only the pack file itself goes.
        guard unlink(url.path) == 0 || errno == ENOENT else { throw PackError.removeFailed }
        // rmdir refuses a folder that still has files, so anything else in it stays put.
        _ = rmdir(url.deletingLastPathComponent().path)
    }

    static func importFolder(_ folder: URL, storageRoot: URL? = nil) throws -> Self {
        let hasScope = folder.startAccessingSecurityScopedResource()
        defer {
            if hasScope { folder.stopAccessingSecurityScopedResource() }
        }

        // Open required paths relative to one verified folder so source symlinks cannot escape it.
        let directory = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard directory >= 0 else { throw PackError.folderUnavailable }
        defer { close(directory) }

        var remainingBytes = maximumPackBytes
        func source(_ name: String, limit: Int = maximumPNGBytes) throws -> Data? {
            let components = name.split(separator: "/", omittingEmptySubsequences: false)
            guard let filename = components.last,
                  components.count == 1 || (components.count == 2 && components.first == "art"),
                  filename.utf8.count <= 120, !filename.hasPrefix("."),
                  filename.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) ||
                      (97...122).contains($0) || [45, 46, 95].contains($0) })
            else { throw PackError.invalidPath }
            let parent = components.count == 1 ? directory :
                openat(directory, "art", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard parent >= 0 else { throw PackError.sourceUnavailable(name) }
            defer { if parent != directory { close(parent) } }
            let file = openat(parent, String(filename), fileFlags)
            if file < 0, errno == ENOENT { return nil }
            guard file >= 0 else { throw PackError.sourceUnavailable(name) }
            defer { close(file) }
            let data = try read(file, maximumBytes: limit, name: name)
            remainingBytes -= data.count
            guard remainingBytes >= 0 else { throw PackError.packTooLarge }
            return data
        }

        guard let idle = try source("idle.png") else { throw PackError.sourceUnavailable("idle.png") }
        guard let talking = try source("talking.png") else { throw PackError.sourceUnavailable("talking.png") }
        var stored = try StoredPack(
            name: folder.lastPathComponent,
            idle: idle,
            talking: talking,
            blinking: source("blinking.png"),
            talkingBlinking: source("talking-blinking.png")
        )
        if let data = try source("manifest.json", limit: maximumManifestBytes) {
            guard let manifest = try? JSONDecoder().decode(CharacterWardrobeManifest.self, from: data) else {
                throw PackError.invalidWardrobe
            }
            stored.name = manifest.name ?? stored.name
            stored.wardrobe = try manifest.loadAssets { path in
                guard path.lowercased().hasSuffix(".png") else { throw PackError.invalidPath }
                guard let data = try source(path) else { throw PackError.sourceUnavailable(path) }
                return data
            }
        }
        return try save(stored, storageRoot: storageRoot)
    }

    /// Replaces only the picked art of the saved imported character. With Idle and Talking, its
    /// name, unpicked blink frames, outfits and accessories stay whenever they still fit the new
    /// images. Blink images alone go onto the saved character as it is, so it has to open and pass
    /// PackGuard first. Either way, `Self(stored)` below checks every picked frame just like Import
    /// folder. Anything that no longer fits is removed only when `approved` already names it.
    /// Otherwise this throws `ReplacementNeedsConfirmation` and leaves the saved character
    /// untouched. With `askingFirst`, nothing is written: this always throws
    /// `ReplacementNeedsConfirmation` with what would change, so the streamer can agree before a
    /// saved character they cannot see changes.
    static func importImages(idle: URL?, speaking: URL?, blinking: URL? = nil, talkingBlinking: URL? = nil,
                             storageRoot: URL? = nil, removing approved: [String] = [],
                             askingFirst: Bool = false) throws -> Self {
        var stored: StoredPack
        var removals: [String] = []
        var savedName: String?
        let names = FrameNames(idle: idle, talking: speaking, blinking: blinking, talkingBlinking: talkingBlinking)
        if let idle, let speaking {
            stored = try newStoredPack(idle: idle, speaking: speaking, blinking: blinking,
                                       talkingBlinking: talkingBlinking, names: names)
            // A saved pack that no longer opens, or no longer passes PackGuard, is replaced,
            // just like Import folder replaces it.
            if let saved = try? savedStoredPack(storageRoot: storageRoot), (try? Self(saved)) != nil {
                savedName = displayName(saved.name, fallback: importedFallbackName)
                removals = keepExtras(from: saved, in: &stored)
            }
        } else if idle == nil, speaking == nil, blinking != nil || talkingBlinking != nil {
            // Blink frames alone change the saved character, so it has to exist, open and pass PackGuard first.
            guard let saved = try savedStoredPack(storageRoot: storageRoot) else { throw PackError.baseImagesNeeded }
            guard (try? Self(saved)) != nil else { throw PackError.savedUnavailable }
            stored = saved
            savedName = displayName(saved.name, fallback: importedFallbackName)
            if let blinking { stored.blinking = try readPicked(blinking, as: names.blinking) }
            if let talkingBlinking { stored.talkingBlinking = try readPicked(talkingBlinking, as: names.talkingBlinking) }
        } else {
            throw PackError.baseImagesNeeded
        }
        // Both paths end here, so every picked frame passes the same checks, size cap and approval.
        let pack: Self
        do {
            pack = try Self(stored, names: names)
        } catch PackError.packTooLarge where stored.wardrobe?.props.isEmpty == false {
            // Larger base art can use up the pixel budget, so the accessories have to go too.
            let wardrobe = stored.wardrobe
            removals += (wardrobe?.props ?? [:]).sorted { $0.key < $1.key }.map { id, prop in
                "the \(displayName(prop.name, fallback: id)) accessory"
            }
            stored.wardrobe = wardrobe.map { .init(outfits: $0.outfits, props: [:], anchors: $0.anchors) }
            pack = try Self(stored, names: names)
        }
        // Check the size before asking, so the streamer never agrees to a pack that cannot be saved.
        let data = try encoded(stored)
        guard !askingFirst, Set(removals).isSubset(of: approved) else {
            throw ReplacementNeedsConfirmation(removals: removals, savedName: savedName)
        }
        try write(data, storageRoot: storageRoot)
        return pack
    }

    /// Starts a new character from just these images. It replaces any saved imported character,
    /// blink frames, outfits and accessories included, so ask the streamer first.
    static func startCharacter(idle: URL, speaking: URL, blinking: URL? = nil, talkingBlinking: URL? = nil,
                               storageRoot: URL? = nil) throws -> Self {
        let names = FrameNames(idle: idle, talking: speaking, blinking: blinking, talkingBlinking: talkingBlinking)
        return try save(newStoredPack(idle: idle, speaking: speaking, blinking: blinking,
                                      talkingBlinking: talkingBlinking, names: names),
                        storageRoot: storageRoot, names: names)
    }

    /// A pack with only the picked art, named by `pickedName(idle:)`.
    private static func newStoredPack(idle: URL, speaking: URL, blinking: URL?, talkingBlinking: URL?,
                                      names: FrameNames) throws -> StoredPack {
        try StoredPack(
            name: pickedName(idle: idle),
            idle: readPicked(idle, as: names.idle), talking: readPicked(speaking, as: names.talking),
            blinking: blinking.map { try readPicked($0, as: names.blinking) },
            talkingBlinking: talkingBlinking.map { try readPicked($0, as: names.talkingBlinking) }
        )
    }

    /// The name for a character made from picked PNGs. The 2026-12-16 design review found art picked as idle.png
    /// made a heading that read "idle", so a file named after a pose takes its folder's name instead, unless that
    /// folder is a generic one such as Downloads. Then it is "Imported character", as for a pack with no name.
    static func pickedName(idle: URL) -> String {
        let file = idle.deletingPathExtension().lastPathComponent
        let pose = file.lowercased().replacing(/[ _]+/, with: "-")
        guard poseWords.contains(pose) else { return file }
        let parent = idle.deletingLastPathComponent().standardizedFileURL
        let folder = parent.lastPathComponent
        let home = URL(filePath: NSHomeDirectory(), directoryHint: .isDirectory).standardizedFileURL
        guard !genericFolders.contains(folder.lowercased()), folder != "/", parent.path != home.path else {
            return importedFallbackName
        }
        return folder
    }

    /// File names that describe a pose rather than a character, after lowercasing and joining words with dashes.
    private static let poseWords: Set = [
        "idle", "talking", "talk", "speaking", "blinking", "blink", "idle-blink", "idle-blinking",
        "talking-blink", "talking-blinking", "talk-blink",
    ]

    /// Folders that hold anything, so their names say nothing about the character.
    private static let genericFolders: Set = ["downloads", "desktop", "documents", "pictures"]

    /// Reads one PNG the streamer picked, with the same per-file cap as a pack file. Errors use `label`, which names
    /// the picked file and its pose.
    private static func readPicked(_ url: URL, as label: String) throws -> Data {
        let hasScope = url.startAccessingSecurityScopedResource()
        defer { if hasScope { url.stopAccessingSecurityScopedResource() } }
        let file = open(url.path, fileFlags)
        guard file >= 0 else { throw PackError.pickUnavailable(label) }
        defer { close(file) }
        do {
            return try read(file, maximumBytes: maximumPNGBytes, name: label)
        } catch PackError.sourceUnavailable {
            // Folder wording asks for a file in the folder, which does not fit a picked file.
            throw PackError.pickUnavailable(label)
        }
    }

    /// What PackGuard errors call each frame. A folder pack uses its fixed filenames. Picked files can have any
    /// name, so their errors give the file and the pose, and a frame that was not picked is the saved one.
    struct FrameNames {
        var idle = "idle.png"
        var talking = "talking.png"
        var blinking = "blinking.png"
        var talkingBlinking = "talking-blinking.png"

        init() {}

        init(idle: URL?, talking: URL?, blinking: URL?, talkingBlinking: URL?) {
            func name(_ url: URL?, _ pose: String) -> String {
                url.map { "\($0.lastPathComponent) (\(pose) image)" } ?? "the saved \(pose) image"
            }
            self.idle = name(idle, "Idle")
            self.talking = name(talking, "Talking")
            self.blinking = name(blinking, "Idle blink")
            self.talkingBlinking = name(talkingBlinking, "Talking blink")
        }
    }

    /// Moves the saved name, unpicked blink frames, outfits and accessories onto new base art, and
    /// returns what does not fit the new canvas in plain words. A picked blink frame replaces the
    /// saved one, so it is never listed.
    private static func keepExtras(from saved: StoredPack, in stored: inout StoredPack) -> [String] {
        guard let canvas = canvasSize(of: stored.idle) else { return [] }
        func fits(_ data: Data) -> Bool { canvasSize(of: data) == canvas }

        var removals: [String] = []
        stored.name = saved.name
        if let blinking = saved.blinking, stored.blinking == nil {
            if fits(blinking) { stored.blinking = blinking } else { removals.append("the blink frame") }
        }
        if let talkingBlinking = saved.talkingBlinking, stored.talkingBlinking == nil {
            if fits(talkingBlinking) {
                stored.talkingBlinking = talkingBlinking
            } else {
                removals.append("the talking blink frame")
            }
        }
        guard let wardrobe = saved.wardrobe else { return removals }
        var outfits: [String: CharacterWardrobeAssets.Outfit] = [:]
        for (id, outfit) in wardrobe.outfits.sorted(by: { $0.key < $1.key }) {
            let poses = outfit.poses
            let frames = [poses.idle, poses.talking] + [poses.blinking, poses.talkingBlinking].compactMap { $0 }
            if frames.allSatisfy(fits) {
                outfits[id] = outfit
            } else {
                removals.append("the \(displayName(outfit.name, fallback: id)) outfit")
            }
        }
        // Accessories and anchors are placed relative to the canvas, so they fit any size.
        stored.wardrobe = CharacterWardrobeAssets(outfits: outfits, props: wardrobe.props, anchors: wardrobe.anchors)
        return removals
    }

    private static func canvasSize(of data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return CGSize(width: width, height: height)
    }

    private static func save(_ stored: StoredPack, storageRoot: URL?, names: FrameNames = FrameNames()) throws -> Self {
        let pack = try Self(stored, names: names)
        try write(encoded(stored), storageRoot: storageRoot)
        return pack
    }

    /// The saved file's bytes. Apply images carries saved extras onto new art without reading
    /// them again, so this checks the encoded size: saved() refuses anything larger, and writing
    /// it would replace a working character with one that never opens.
    private static func encoded(_ stored: StoredPack) throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data: Data
        do {
            data = try encoder.encode(stored)
        } catch {
            throw PackError.saveFailed
        }
        guard data.count <= maximumStoredBytes else { throw PackError.packTooLarge }
        return data
    }

    private static func write(_ data: Data, storageRoot: URL?) throws {
        let url = try storageFile(in: storageRoot)

        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            // Both original PNGs are committed together, so a partial import cannot replace a pack.
            try data.write(to: url, options: .atomic)
        } catch {
            throw PackError.saveFailed
        }
    }

    func image(isTalking: Bool, isBlinking: Bool) -> NSImage {
        poses.image(isTalking: isTalking, isBlinking: isBlinking)
    }

    /// The outfit's poses, or the pack's own poses when the outfit is nil or no longer part of the pack.
    func poses(outfitID: String?) -> CharacterPoses {
        outfits.first { $0.id == outfitID }?.poses ?? poses
    }

    /// What `look` draws over its outfit's poses, or nil when those poses already are the look. Building it only reads
    /// images PackGuard already decoded, so `CharacterLookComposer` can draw it off the main actor.
    func recipe(for look: CharacterLook) throws -> CharacterLookRecipe? {
        let outfit = outfits.first { $0.id == look.outfitID }
        let selected = accessories.filter { look.accessoryIDs.contains($0.id) }
        guard look.mirrored || !selected.isEmpty else { return nil }
        let layout = anchors.merging(outfit?.anchors ?? [:]) { _, override in override }
        let base = outfit?.poses ?? poses
        func image(_ pose: NSImage) throws -> CGImage {
            guard let image = pose.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw PackError.renderFailed
            }
            return image
        }
        return try CharacterLookRecipe(
            poses: .init(idle: image(base.idle), talking: image(base.talking),
                         blinking: base.blinking.map(image), talkingBlinking: base.talkingBlinking.map(image)),
            size: base.idle.size,
            layers: selected.map { accessory in
                .init(image: accessory.image, anchor: accessory.anchor.flatMap { layout[$0] } ?? .center,
                      scale: accessory.scale, rotationDegrees: accessory.rotationDegrees)
            },
            mirrored: look.mirrored
        )
    }

    private init(_ stored: StoredPack, names: FrameNames = FrameNames()) throws {
        var remainingPixels = 16 * 1024 * 1024
        let idle = try Self.decodePNG(stored.idle, name: names.idle, remainingPixels: &remainingPixels)
        let size = NSSize(width: idle.width, height: idle.height)
        func poseImage(_ data: Data, named name: String) throws -> NSImage {
            let image = try Self.decodePNG(data, name: name, remainingPixels: &remainingPixels)
            guard image.width == idle.width, image.height == idle.height else {
                throw PackError.canvasMismatch(name, base: names.idle)
            }
            return NSImage(cgImage: image, size: size)
        }
        poses = try CharacterPoses(
            idle: NSImage(cgImage: idle, size: size), talking: poseImage(stored.talking, named: names.talking),
            blinking: stored.blinking.map { try poseImage($0, named: names.blinking) },
            talkingBlinking: stored.talkingBlinking.map { try poseImage($0, named: names.talkingBlinking) }
        )
        idleHasOpaqueBorder = Self.hasOpaqueBorder(idle)
        name = Self.displayName(stored.name, fallback: Self.importedFallbackName)
        let outfitAssets = stored.wardrobe?.outfits ?? [:]
        let accessoryAssets = stored.wardrobe?.props ?? [:]
        let commonAnchors = stored.wardrobe?.anchors ?? [:]
        guard outfitAssets.count <= 8, accessoryAssets.count <= 8,
              CharacterWardrobeAssets.validAnchors(commonAnchors)
        else { throw PackError.invalidWardrobe }
        anchors = commonAnchors
        outfits = try outfitAssets.sorted { $0.key < $1.key }.map { id, outfit in
            guard CharacterWardrobeAssets.validID(id),
                  CharacterWardrobeAssets.validAnchors(outfit.anchors, overriding: commonAnchors) else {
                throw PackError.invalidWardrobe
            }
            let title = Self.displayName(outfit.name, fallback: id)
            let assets = outfit.poses
            let frames = try CharacterPoses(
                idle: poseImage(assets.idle, named: "\(title) idle"), talking: poseImage(assets.talking, named: "\(title) talking"),
                blinking: assets.blinking.map { try poseImage($0, named: "\(title) blink") },
                talkingBlinking: assets.talkingBlinking.map { try poseImage($0, named: "\(title) talking blink") }
            )
            return CharacterOutfit(id: id, name: title, poses: frames, anchors: outfit.anchors)
        }
        accessories = try accessoryAssets.sorted { $0.key < $1.key }.map { id, asset in
            guard CharacterWardrobeAssets.validID(id), (0.05...4).contains(asset.scale),
                  (-360...360).contains(asset.rotationDegrees), asset.anchor.map({ commonAnchors[$0] != nil }) ?? true
            else { throw PackError.invalidWardrobe }
            let title = Self.displayName(asset.name, fallback: id)
            let image = try Self.decodePNG(asset.image, name: title, remainingPixels: &remainingPixels)
            return CharacterAccessory(id: id, name: title, image: image, anchor: asset.anchor,
                                      scale: asset.scale, rotationDegrees: asset.rotationDegrees)
        }
    }

    /// Samples the alpha of every pixel on the image's outer edge, which costs one pass over about 8,000 pixels at
    /// the 2048-pixel limit. It runs only on art PackGuard already decoded. Art that touches one or two edges, such
    /// as a body cut off at the bottom, stays well under the 90 percent line, while a solid background fills it.
    static func hasOpaqueBorder(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return true
        default: break
        }
        let width = image.width
        let height = image.height
        let edges = [
            CGRect(x: 0, y: 0, width: width, height: 1), CGRect(x: 0, y: height - 1, width: width, height: 1),
            CGRect(x: 0, y: 1, width: 1, height: height - 2), CGRect(x: width - 1, y: 1, width: 1, height: height - 2),
        ]
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return false }
        var opaque = 0
        var total = 0
        for edge in edges where edge.size.width > 0 && edge.size.height > 0 {
            guard let strip = image.cropping(to: edge),
                  let context = CGContext(data: nil, width: strip.width, height: strip.height, bitsPerComponent: 8,
                                          bytesPerRow: strip.width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { continue }
            context.draw(strip, in: CGRect(x: 0, y: 0, width: strip.width, height: strip.height))
            guard let data = context.data else { continue }
            let count = strip.width * strip.height
            let pixels = data.bindMemory(to: UInt8.self, capacity: count * 4)
            for pixel in 0..<count where pixels[pixel * 4 + 3] >= 250 { opaque += 1 }
            total += count
        }
        return total > 0 && opaque * 10 >= total * 9
    }

    private static func displayName(_ name: String?, fallback: String) -> String {
        let cleaned = (name ?? "")
            .components(separatedBy: .controlCharacters)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? fallback : String(cleaned.prefix(80))
    }

    private static func decodePNG(_ data: Data, name: String, remainingPixels: inout Int) throws -> CGImage {
        guard data.count <= maximumPNGBytes,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.png.identifier,
              CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0
        else { throw PackError.invalidPNG(name) }

        guard width <= maximumDimension, height <= maximumDimension else {
            throw PackError.canvasTooLarge(name)
        }
        remainingPixels -= width * height
        guard remainingPixels >= 0 else { throw PackError.packTooLarge }

        let container = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
        let png = container?[kCGImagePropertyPNGDictionary] as? [CFString: Any]
        let frame = properties[kCGImagePropertyPNGDictionary] as? [CFString: Any]
        guard png?[kCGImagePropertyAPNGLoopCount] == nil,
              png?[kCGImagePropertyAPNGFrameInfoArray] == nil,
              frame?[kCGImagePropertyAPNGDelayTime] == nil,
              let image = CGImageSourceCreateImageAtIndex(
                source,
                0,
                [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
              ),
              CGImageSourceGetStatus(source) == .statusComplete,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              image.width == width, image.height == height
        else { throw PackError.invalidPNG(name) }

        return image
    }

    private static func read(_ file: Int32, maximumBytes: Int, name: String) throws -> Data {
        var info = stat()
        guard fstat(file, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size > 0 else {
            throw PackError.sourceUnavailable(name)
        }
        guard info.st_size <= maximumBytes else { throw PackError.fileTooLarge(name) }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: false)
        guard let data = try? handle.read(upToCount: Int(info.st_size) + 1),
              data.count == info.st_size
        else { throw PackError.sourceUnavailable(name) }
        return data
    }

    private static func storageFile(in root: URL?) throws -> URL {
        if let root { return root.appending(path: "character.plist") }
        guard let support = try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false
        ) else { throw PackError.savedUnavailable }

        let identifier = Bundle.main.bundleIdentifier ?? "com.mrdemonwolf.echopaw.dev"
        return support
            .appending(path: identifier, directoryHint: .isDirectory)
            .appending(path: "Characters", directoryHint: .isDirectory)
            .appending(path: "character.plist")
    }

    private struct StoredPack: Codable {
        var name: String
        let idle: Data
        let talking: Data
        var blinking: Data?
        var talkingBlinking: Data?
        var wardrobe: CharacterWardrobeAssets? = nil
    }

    /// Apply images would change the saved character in a way the streamer has not agreed to yet.
    struct ReplacementNeedsConfirmation: LocalizedError {
        /// Saved art that no longer fits the new images, in plain words.
        let removals: [String]
        /// The saved character the new images go to, or nil when none could be opened.
        let savedName: String?

        var errorDescription: String? {
            guard !removals.isEmpty else { return "Confirm replacing your saved character's art before applying these images." }
            return "Confirm removing \(removals.formatted(.list(type: .and))) before applying these images."
        }
    }
}

enum PackError: LocalizedError, Equatable {
    case sampleUnavailable
    case savedUnavailable
    case folderUnavailable
    case sourceUnavailable(String)
    case fileTooLarge(String)
    case invalidPNG(String)
    case canvasTooLarge(String)
    /// The frame, then the Idle frame it has to match.
    case canvasMismatch(String, base: String = "idle.png")
    case unsupportedManifest
    case invalidWardrobe
    case invalidPath
    case packTooLarge
    case renderFailed
    case saveFailed
    case removeFailed
    case baseImagesNeeded
    /// A PNG picked on the Character page could not be read.
    case pickUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .sampleUnavailable:
            "The starter wolf is missing from this build."
        case .savedUnavailable:
            "The saved character could not be opened. Import it again, or remove it from Change character."
        case .folderUnavailable:
            "Choose a regular folder containing idle.png and talking.png."
        case let .sourceUnavailable(name):
            "Add a readable \(name) file to the folder. Aliases and symbolic links cannot be imported."
        case let .fileTooLarge(name):
            name == "manifest.json" ? "The manifest must be 64 KiB or smaller." : "\(name) must be 16 MiB or smaller."
        case let .invalidPNG(name):
            "\(name) could not be opened as a static PNG."
        case let .canvasTooLarge(name):
            "\(name) must be 2048 × 2048 pixels or smaller."
        case let .canvasMismatch(name, base):
            "Export \(name) with the same canvas size as \(base)."
        case .unsupportedManifest:
            "Use version 1 of the character manifest."
        case .invalidWardrobe:
            "Check the outfit, accessory and anchor entries in manifest.json."
        case .invalidPath:
            "Use plain PNG filenames at the pack root or in art/."
        case .packTooLarge:
            "Use fewer or smaller PNGs. A pack can contain up to 80 MiB of source art and 16 million decoded pixels."
        case .renderFailed:
            "The character layers could not be drawn. Try smaller artwork."
        case .saveFailed:
            "The character could not be saved. Free some space or check folder permissions and try again."
        case .removeFailed:
            "The saved character could not be removed. Check folder permissions and try again."
        case .baseImagesNeeded:
            "Choose both Idle and Talking images. To add only blink images, switch to your imported character first."
        case let .pickUnavailable(name):
            "\(name) could not be read. Choose a regular PNG file, not an alias or symbolic link."
        }
    }
}
