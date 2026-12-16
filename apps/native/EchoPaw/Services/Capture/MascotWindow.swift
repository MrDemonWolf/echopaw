//
//  MascotWindow.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit

@MainActor
final class MascotWindow: NSObject, NSWindowDelegate {
    static let title = "EchoPaw Mascot"
    private static let canvasSize = NSSize(width: 512, height: 512)
    private static let keyColor = NSColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)
    /// AppKit saves the panel's place under this name once the streamer moves it, so it reopens there.
    private static let frameName = "EchoPaw Mascot"

    private let imageView = CaptureImageView()
    private var panel: CapturePanel?
    private var usesChromaKey = false

    var onVisibilityChange: ((Bool) -> Void)?
    /// Runs when the streamer picks Use Green Screen from the panel's right-click menu. Without it the item is hidden.
    var onChromaKeyToggle: (() -> Void)?
    var isVisible: Bool { panel?.isVisible == true }

    func show(image: NSImage, chromaKey: Bool) {
        let panel = panel ?? makePanel()
        self.panel = panel
        update(image: image, chromaKey: chromaKey)

        let wasVisible = panel.isVisible
        panel.orderFrontRegardless()
        if panel.isVisible != wasVisible {
            onVisibilityChange?(panel.isVisible)
        }
    }

    func update(image: NSImage, chromaKey: Bool) {
        imageView.image = image
        usesChromaKey = chromaKey
        panel?.isOpaque = chromaKey
        panel?.backgroundColor = chromaKey ? Self.keyColor : .clear
    }

    func hide() {
        guard let panel, panel.isVisible else { return }
        panel.orderOut(nil)
        onVisibilityChange?(false)
    }

    func windowWillClose(_ notification: Notification) {
        onVisibilityChange?(false)
    }

    private func makePanel() -> CapturePanel {
        let panel = CapturePanel(
            contentRect: NSRect(origin: .zero, size: Self.canvasSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.collectionBehavior = [.fullScreenNone, .fullScreenDisallowsTiling]
        panel.title = Self.title
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.hidesOnDeactivate = false
        // OBS keeps capturing this panel, so Hide EchoPaw and Hide Others must leave it on screen.
        panel.canHide = false
        panel.hasShadow = false
        panel.isMovableByWindowBackground = true
        panel.delegate = self

        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.setAccessibilityLabel("Mascot image")
        imageView.menu = makeMenu()
        panel.contentView = imageView
        // The panel is not resizable, so a saved frame restores only its place and the canvas keeps its size.
        if !panel.setFrameUsingName(Self.frameName) {
            placeBesideWorkspace(panel)
        }
        panel.setFrameAutosaveName(Self.frameName)
        assert(panel.contentLayoutRect.size == Self.canvasSize)
        return panel
    }

    /// Opens the panel beside the workspace, so its character does not sit on the Dashboard preview. When neither side
    /// has room, it overlaps the side with more room as little as the screen allows. Its bottom lines up with the
    /// workspace's, whose content is always taller than the panel, so the toolbar with Emergency stop stays clear.
    /// Both are normal windows, so a click on the workspace still brings it forward. Without a visible workspace,
    /// the panel opens beside the key window, or centered. It gets no chrome, because OBS captures all of it.
    private func placeBesideWorkspace(_ panel: NSPanel) {
        let workspace = NSApp.windows.first { $0.identifier?.rawValue == DashboardView.windowID && $0.isVisible }
            ?? NSApp.keyWindow
        guard let workspace, let visible = workspace.screen?.visibleFrame else {
            panel.center()
            return
        }
        let size = panel.frame.size
        let area = workspace.frame
        let roomAfter = visible.maxX - area.maxX
        let roomBefore = area.minX - visible.minX
        let x = if roomAfter >= size.width + EP.space4 {
            area.maxX + EP.space4
        } else if roomBefore >= size.width + EP.space4 {
            area.minX - EP.space4 - size.width
        } else if roomAfter >= roomBefore {
            max(visible.minX, visible.maxX - size.width)
        } else {
            visible.minX
        }
        let y = min(max(area.minY, visible.minY), visible.maxY - size.height)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    /// The right-click menu. It opens as its own window, so OBS window capture of the panel should leave it out
    /// (reasoned from AppKit, not checked in OBS). Items are built when it opens, so the checkmark is current.
    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        return menu
    }

    @objc private func hideFromMenu() { hide() }
    @objc private func toggleChromaKeyFromMenu() { onChromaKeyToggle?() }
}

extension MascotWindow: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let hide = NSMenuItem(title: "Hide Mascot Window", action: #selector(hideFromMenu), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)
        if onChromaKeyToggle != nil {
            let chromaKey = NSMenuItem(title: "Use Green Screen", action: #selector(toggleChromaKeyFromMenu),
                                       keyEquivalent: "")
            chromaKey.target = self
            chromaKey.state = usesChromaKey ? .on : .off
            menu.addItem(chromaKey)
        }
    }
}

/// The panel never becomes key. Clicking the character to drag it used to make it key, and then a stray Escape or
/// Command-W closed it and took the character off stream (offscreen probe, 2026-12-16). Keys now stay with the app's
/// other windows. A copy that could not become key still reported `isMovableByWindowBackground` in that probe, but a
/// real drag with OBS in front needs a hand check.
///
/// It also keeps AppKit's own `performClose(_:)` and `cancelOperation(_:)`. Escape reaches `performClose(_:)`, so an
/// override that closed the panel there let Escape through even without key status (unit test, 2026-12-16). The
/// default does not close a window that has no close button.
private final class CapturePanel: NSPanel {
    override var canBecomeKey: Bool { false }
}

private final class CaptureImageView: NSImageView {
    override var mouseDownCanMoveWindow: Bool { true }
}
