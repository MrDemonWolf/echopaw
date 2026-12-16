//
//  CharacterMenuItems.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI

/// The character choices, shared by the Change character pull-down and the Character menu bar menu. Both are menus,
/// so both use Title Case (owner decision C14, 2026-12-16) and the same steps from `CharacterImport`.
struct ChangeCharacterMenuItems: View {
    @Environment(\.openWindow) private var openWindow
    let session: PreviewSession
    /// Set by the Character menu bar menu. It shows the Character page before the folder chooser opens, so the result
    /// and any error are in view, and gives Import Character Folder its Command-O shortcut.
    var showCharacterPage: (() -> Void)? = nil

    var body: some View {
        Button("Use Starter Wolf", systemImage: "pawprint", action: session.characterImport.useStarterWolf)
        Button("Use Imported Character", systemImage: "photo.artframe", action: session.useImportedCharacter)
            .disabled(!session.canUseImportedCharacter)
        Button("Import Character Folder…", systemImage: "folder") {
            if let showCharacterPage {
                showCharacterPage()
                openWindow(id: DashboardView.windowID)
            }
            session.characterImport.chooseFolder()
        }
        .keyboardShortcut(showCharacterPage == nil ? nil : KeyboardShortcut("o", modifiers: .command))
        .disabled(session.characterImport.isChoosingFolder)
    }
}

/// Remove Imported Character, shared by the Change character pull-down and the Character menu bar menu.
struct RemoveImportedCharacterButton: View {
    @Environment(\.openWindow) private var openWindow
    let session: PreviewSession

    var body: some View {
        Button("Remove Imported Character…", systemImage: "trash", role: .destructive) {
            session.requestImportedCharacterRemoval()
            // The confirmation lives in the main window, so bring it forward when the menu bar asks.
            openWindow(id: DashboardView.windowID)
        }
        .disabled(!session.hasSavedCharacter)
    }
}

/// Checkmark items in the Character menu bar menu for the same settings as the inspector's Mirror horizontally and
/// Auto-blink switches.
struct CharacterLookMenuItems: View {
    @Bindable var session: PreviewSession

    var body: some View {
        Toggle("Mirror Horizontally", isOn: Binding(
            get: { session.isMirrored },
            set: { session.setMirrored($0) }
        ))
        .disabled(session.character == nil)
        // Title Case in a menu, so the second word takes a capital. The inspector switch stays Auto-blink.
        Toggle("Auto-Blink", isOn: $session.blinksAutomatically)
            .disabled(!session.hasBlinkFrames)
    }
}
