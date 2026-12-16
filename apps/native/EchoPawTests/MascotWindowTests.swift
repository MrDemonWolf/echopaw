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

    /// Round 2, B5: clicking the character to drag it made the panel key, and a stray Escape then closed it.
    @Test("Escape leaves the OBS panel on screen, because the panel never becomes key")
    func escapeLeavesPanelVisible() throws {
        let capture = MascotWindow()
        var reported = [Bool]()
        capture.onVisibilityChange = { reported.append($0) }
        capture.show(image: NSImage(size: NSSize(width: 8, height: 8)), chromaKey: false)
        defer { capture.hide() }
        let panel = try #require(NSApp.windows.first { $0.delegate === capture })

        #expect(!panel.canBecomeKey)
        panel.makeKey()
        #expect(!panel.isKeyWindow)
        #expect(NSApp.keyWindow !== panel)
        let escape = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53
        ))
        NSApp.sendEvent(escape)
        panel.sendEvent(escape)
        #expect(panel.isVisible)
        #expect(capture.isVisible)
        #expect(reported == [true], "Only the show was reported")

        // Escape and Command-W end in cancelOperation(_:) and performClose(_:). The panel keeps AppKit's versions,
        // which leave a window without a close button open. Calling them here would only sound the alert beep.
        for selector in [#selector(NSResponder.cancelOperation(_:)), #selector(NSWindow.performClose(_:))] {
            #expect(class_getMethodImplementation(type(of: panel), selector)
                == class_getMethodImplementation(NSPanel.self, selector))
        }
        // Dragging the character still moves the panel. A real drag with OBS in front needs a hand check.
        #expect(panel.isMovableByWindowBackground)
    }

    @Test("The right-click menu hides the panel and toggles green screen")
    func rightClickMenu() throws {
        let capture = MascotWindow()
        var reported = [Bool]()
        var toggles = 0
        capture.onVisibilityChange = { reported.append($0) }
        capture.show(image: NSImage(size: NSSize(width: 8, height: 8)), chromaKey: true)
        defer { capture.hide() }
        let panel = try #require(NSApp.windows.first { $0.delegate === capture })
        let menu = try #require(panel.contentView?.menu)

        menu.delegate?.menuNeedsUpdate?(menu)
        #expect(menu.items.map(\.title) == ["Hide Mascot Window"], "Green screen needs a handler")

        capture.onChromaKeyToggle = { toggles += 1 }
        menu.delegate?.menuNeedsUpdate?(menu)
        #expect(menu.items.map(\.title) == ["Hide Mascot Window", "Use Green Screen"])
        #expect(menu.items.last?.state == .on)
        menu.performActionForItem(at: 1)
        #expect(toggles == 1)

        menu.performActionForItem(at: 0)
        #expect(!panel.isVisible)
        #expect(reported == [true, false])
    }

    /// The Component Gallery's fixtures ignore clicks but stay in the accessibility tree, so VoiceOver can press a
    /// fixture's Show mascot window. That must not open a second real panel that OBS could list beside the live one.
    @Test("A preview fixture's Show mascot window opens no panel",
          arguments: PreviewFixture.State.allCases.filter { $0 != .stopped })
    func previewFixtureOpensNoPanel(state: PreviewFixture.State) {
        let fixture = PreviewFixture(state)
        defer { fixture.stop() }
        let session = fixture.session
        let panels = { NSApp.windows.filter { $0.title == MascotWindow.title }.count }
        let before = panels()

        session.toggleCapture()
        #expect(!session.isCaptureVisible)
        #expect(panels() == before)

        // The same session opens the panel once allowed, so the refusal above is the fixture's and not a missing image.
        session.opensMascotWindow = true
        session.toggleCapture()
        #expect(session.isCaptureVisible)
    }
}
