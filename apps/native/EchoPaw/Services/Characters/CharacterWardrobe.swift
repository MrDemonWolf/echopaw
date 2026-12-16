//
//  CharacterWardrobe.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit

struct CharacterAnchor: Codable {
    let x: Double
    let y: Double

    static let center = Self(x: 0.5, y: 0.5)

    var isValid: Bool { (0...1).contains(x) && (0...1).contains(y) }
}

struct CharacterPoseAssets: Codable {
    let idle: Data
    let talking: Data
    let blinking: Data?
    let talkingBlinking: Data?
}

struct CharacterWardrobeAssets: Codable {
    struct Outfit: Codable {
        let name: String?
        let poses: CharacterPoseAssets
        let anchors: [String: CharacterAnchor]
    }

    struct Accessory: Codable {
        let name: String?
        let image: Data
        let anchor: String?
        let scale: Double
        let rotationDegrees: Double
    }

    let outfits: [String: Outfit]
    let props: [String: Accessory]
    let anchors: [String: CharacterAnchor]

    static func validID(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= 48 && id.utf8.allSatisfy {
            (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }
    }

    static func validAnchors(_ anchors: [String: CharacterAnchor], overriding base: [String: CharacterAnchor]? = nil) -> Bool {
        anchors.count <= 16 && anchors.allSatisfy { key, value in
            validID(key) && value.isValid && (base.map { $0[key] != nil } ?? true)
        }
    }
}

struct CharacterWardrobeManifest: Decodable {
    struct Outfit: Decodable {
        let name: String?
        let idle: String
        let talking: String
        let blinking: String?
        let talkingBlinking: String?
        let anchors: [String: CharacterAnchor]?
    }

    struct Accessory: Decodable {
        let name: String?
        let image: String
        let anchor: String?
        let scale: Double?
        let rotationDegrees: Double?
    }

    let version: Int
    let name: String?
    let anchors: [String: CharacterAnchor]?
    let outfits: [String: Outfit]?
    let props: [String: Accessory]?

    func loadAssets(_ readPNG: (String) throws -> Data) throws -> CharacterWardrobeAssets {
        guard version == 1 else { throw PackError.unsupportedManifest }
        let outfits = outfits ?? [:]
        let props = props ?? [:]
        let anchors = anchors ?? [:]
        guard outfits.count <= 8, props.count <= 8,
              outfits.keys.allSatisfy(CharacterWardrobeAssets.validID),
              props.keys.allSatisfy(CharacterWardrobeAssets.validID),
              CharacterWardrobeAssets.validAnchors(anchors)
        else { throw PackError.invalidWardrobe }

        return try CharacterWardrobeAssets(
            outfits: outfits.mapValues { outfit in
                let overrides = outfit.anchors ?? [:]
                guard CharacterWardrobeAssets.validAnchors(overrides, overriding: anchors) else { throw PackError.invalidWardrobe }
                return try .init(name: outfit.name, poses: .init(
                    idle: readPNG(outfit.idle), talking: readPNG(outfit.talking),
                    blinking: outfit.blinking.map(readPNG), talkingBlinking: outfit.talkingBlinking.map(readPNG)
                ), anchors: overrides)
            },
            props: props.mapValues { prop in
                let scale = prop.scale ?? 1
                let rotation = prop.rotationDegrees ?? 0
                guard (0.05...4).contains(scale), (-360...360).contains(rotation),
                      prop.anchor.map({ anchors[$0] != nil }) ?? true else { throw PackError.invalidWardrobe }
                return .init(name: prop.name, image: try readPNG(prop.image), anchor: prop.anchor,
                             scale: scale, rotationDegrees: rotation)
            },
            anchors: anchors
        )
    }
}

@MainActor
struct CharacterPoses {
    let idle: NSImage
    let talking: NSImage
    let blinking: NSImage?
    let talkingBlinking: NSImage?

    func image(isTalking: Bool, isBlinking: Bool) -> NSImage {
        if isTalking { return isBlinking ? talkingBlinking ?? talking : talking }
        return isBlinking ? blinking ?? idle : idle
    }
}

struct CharacterOutfit: Identifiable {
    let id: String
    let name: String
    let poses: CharacterPoses
    let anchors: [String: CharacterAnchor]
}

struct CharacterAccessory: Identifiable {
    let id: String
    let name: String
    let image: CGImage
    let anchor: String?
    let scale: Double
    let rotationDegrees: Double
}
