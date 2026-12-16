//
//  LookComposeBenchmarkTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import EchoPaw

/// Where the benchmark writes its timings. Unset in CI and in normal runs, so the suite reports as skipped there.
/// xcodebuild passes TEST_RUNNER_ECHOPAW_BENCHMARK_DIR to the test process as ECHOPAW_BENCHMARK_DIR.
private enum BenchmarkOutput {
    static var directory: URL? {
        guard let path = ProcessInfo.processInfo.environment["ECHOPAW_BENCHMARK_DIR"], !path.isEmpty else { return nil }
        return URL(filePath: path, directoryHint: .isDirectory)
    }
}

/// Times a look change at the PackGuard limit: four synthetic 2048 x 2048 poses, the most pixels a pack can hold.
/// It reports how long the main actor is held by the toggle and how long until the preview shows the new look.
@MainActor
@Suite("Look compose benchmark", .serialized,
       .enabled(if: BenchmarkOutput.directory != nil, "Set ECHOPAW_BENCHMARK_DIR to run it"))
struct LookComposeBenchmarkTests {
    /// How the synthetic PNGs are stored. Art exported from design apps is often Display P3 or 16 bits per channel.
    enum Format: String, CaseIterable, Sendable {
        case sRGB8 = "sRGB, 8 bits"
        case displayP3 = "Display P3, 8 bits"
        case sRGB16 = "sRGB, 16 bits"
        case untagged = "untagged device RGB, 8 bits"
    }

    @Test("Mirroring four 2048 x 2048 poses", arguments: Format.allCases)
    func mirrorAtThePixelLimit(_ format: Format) async throws {
        let directory = try #require(BenchmarkOutput.directory)
        let root = FileManager.default.temporaryDirectory
            .appending(path: "EchoPawLookBenchmark-" + UUID().uuidString, directoryHint: .isDirectory)
        let pack = root.appending(path: "Pack", directoryHint: .isDirectory)
        let storage = root.appending(path: "Characters", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: pack, withIntermediateDirectories: true)
        let preferences = try TestPreferences()
        defer {
            preferences.remove()
            try? FileManager.default.removeItem(at: root)
        }
        for (index, name) in ["idle", "talking", "blinking", "talking-blinking"].enumerated() {
            try Self.writePose(to: pack.appending(path: name + ".png"), side: 2048, seed: index, format: format)
        }

        var lines = ["Look compose benchmark, \(Date.now.formatted(.iso8601))",
                     "Four synthetic 2048 x 2048 poses, \(format.rawValue), "
                        + ProcessInfo.processInfo.operatingSystemVersionString]
        let clock = ContinuousClock()
        let importStart = clock.now
        _ = try CharacterPack.importFolder(pack, storageRoot: storage)
        lines.append("Import folder: \(Self.milliseconds(importStart.duration(to: clock.now))) ms")

        let session = PreviewSession(preferences: preferences.defaults, characterStorage: storage)
        try #require(session.character?.idle.size == NSSize(width: 2048, height: 2048))
        // Mirror on, off, on and off again: the first change of each look draws it, and the second may reuse it.
        for (step, mirrored) in [true, false, true, false].enumerated() {
            let before = session.image
            let start = clock.now
            session.setMirrored(mirrored)
            let held = start.duration(to: clock.now)
            let deadline = start + .seconds(10)
            while session.image === before, clock.now < deadline { try await Task.sleep(for: .milliseconds(1)) }
            let shown = start.duration(to: clock.now)
            #expect(session.image !== before, "Step \(step + 1) never showed its look")
            lines.append("Step \(step + 1), mirror \(mirrored ? "on" : "off"): main actor held "
                + "\(Self.milliseconds(held)) ms, new look shown after \(Self.milliseconds(shown)) ms")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try lines.joined(separator: "\n").appending("\n")
            .write(to: directory.appending(path: "look-compose-\(String(describing: format)).txt"), atomically: true,
                   encoding: .utf8)
    }

    private static func milliseconds(_ duration: Duration) -> String {
        let (seconds, attoseconds) = duration.components
        return String(format: "%.1f", Double(seconds) * 1_000 + Double(attoseconds) / 1e15)
    }

    /// A transparent canvas with a soft colored body, so every pose has real alpha edges and no two poses match.
    static func writePose(to url: URL, side: Int, seed: Int, format: Format = .sRGB8) throws {
        let named: CGColorSpace? = switch format {
        case .sRGB8, .sRGB16: CGColorSpace(name: CGColorSpace.sRGB)
        case .displayP3: CGColorSpace(name: CGColorSpace.displayP3)
        case .untagged: CGColorSpaceCreateDeviceRGB()
        }
        let space = try #require(named)
        let bits = format == .sRGB16 ? 16 : 8
        let context = try #require(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: bits, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | (bits == 16 ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
        ))
        let size = CGFloat(side)
        let colors = [CGColor(srgbRed: 0.2, green: 0.4, blue: 0.9, alpha: 1),
                      CGColor(srgbRed: 0.9, green: 0.5, blue: 0.2, alpha: 0.6)] as CFArray
        let gradient = try #require(CGGradient(colorsSpace: nil, colors: colors, locations: [0, 1]))
        context.addEllipse(in: CGRect(x: size * 0.15, y: size * 0.05, width: size * 0.7, height: size * 0.8))
        context.clip()
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(seed) * size / 8),
                                   end: CGPoint(x: size, y: size), options: [])
        let image = try #require(context.makeImage())
        let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, nil)
        try #require(CGImageDestinationFinalize(output))
    }
}
