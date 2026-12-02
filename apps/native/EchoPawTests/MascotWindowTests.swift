//
//  MascotWindowTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-02.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Testing
@testable import EchoPaw

@MainActor
@Suite("Mascot capture panel")
struct MascotWindowTests {
    @Test("The OBS panel ignores Hide EchoPaw and Hide Others")
    func panelStaysOnScreenWhenAppHides() throws {
        let capture = MascotWindow()
        capture.show(image: NSImage(size: NSSize(width: 8, height: 8)), chromaKey: false)
        defer { capture.hide() }

        let panel = try #require(NSApp.windows.first { $0.delegate === capture })
        #expect(panel.isVisible)
        #expect(!panel.canHide)
        #expect(!panel.hidesOnDeactivate)
    }
}
