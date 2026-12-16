//
//  CharacterImport.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import Darwin
import Observation
import UniformTypeIdentifiers

/// The Character page's import state: the PNGs waiting for Apply images and the folder chooser. It belongs to the
/// session instead of CharacterView, so the Change character pull-down, the Character menu, the inspector and drag
/// and drop all take the same steps. Nothing here decodes art. A folder goes to `PreviewSession.importCharacter`,
/// and a picked or dropped PNG waits for Apply images, and both of those run PackGuard before any decode.
@MainActor
@Observable
final class CharacterImport {
    /// The four PNGtuber frames, in pose order. Blink frames are optional.
    enum Slot: CaseIterable {
        case idle, talking, idleBlink, talkingBlink

        var label: String {
            switch self {
            case .idle: "Idle"
            case .talking: "Talking"
            case .idleBlink: "Idle blink"
            case .talkingBlink: "Talking blink"
            }
        }

        var title: String {
            switch self {
            case .idle: "Choose idle image"
            case .talking: "Choose talking image"
            case .idleBlink: "Choose idle blink image"
            case .talkingBlink: "Choose talking blink image"
            }
        }

        var help: String {
            switch self {
            case .idle: "Choose the idle image: eyes open, mouth closed."
            case .talking: "Choose the talking image: eyes open, mouth open."
            case .idleBlink: "Choose the idle blink image: eyes closed, mouth closed. Optional."
            case .talkingBlink: "Choose the talking blink image: eyes closed, mouth open. Optional."
            }
        }

        var emptySymbol: String {
            switch self {
            case .idle, .talking: "photo"
            case .idleBlink, .talkingBlink: "eye.slash"
            }
        }

        /// The frame PackGuard approved for this pose, or nil when the character has none.
        @MainActor func pose(in character: CharacterPack?) -> NSImage? {
            switch self {
            case .idle: character?.idle
            case .talking: character?.talking
            case .idleBlink: character?.blinking
            case .talkingBlink: character?.talkingBlinking
            }
        }
    }

    /// The session outlives this model, which it creates and keeps.
    private unowned let session: PreviewSession
    /// PNGs waiting for Apply images, by pose. PackGuard has not opened them yet.
    var picks: [Slot: URL] = [:]
    /// Set while the folder chooser is open, so a second request does not stack another one.
    private(set) var isChoosingFolder = false

    init(session: PreviewSession) {
        self.session = session
    }

    /// Why Apply images cannot use the current picks yet, or nil when it can.
    var applyBlocker: String? {
        session.applyImagesBlocker(idle: picks[.idle] != nil, speaking: picks[.talking] != nil,
                                   blinks: picks[.idleBlink] != nil || picks[.talkingBlink] != nil)
    }

    func useStarterWolf() {
        session.useSample()
        clearAfterImport()
    }

    /// Opens the folder chooser as a sheet on the workspace window, or on its own while that window is closed.
    func chooseFolder() {
        guard !isChoosingFolder else { return }
        isChoosingFolder = true
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = "Import"
        panel.message = "Choose a folder with idle.png and talking.png."
        let window = NSApp.windows.first { $0.identifier?.rawValue == DashboardView.windowID && $0.isVisible }
        Task {
            let response = if let window { await panel.beginSheetModal(for: window) } else { await panel.begin() }
            isChoosingFolder = false
            guard response == .OK, let folder = panel.url else { return }
            importFolder(.success(folder))
        }
    }

    /// Imports a chosen or dropped folder through PackGuard, the same way every time.
    func importFolder(_ result: Result<URL, any Error>) {
        if case .failure(let error) = result, (error as NSError).code == NSUserCancelledError { return }
        session.importCharacter(result)
        clearAfterImport()
    }

    /// Holds a picked PNG until Apply images, which checks it with PackGuard.
    func pick(_ result: Result<URL, any Error>, for slot: Slot) {
        switch result {
        case .success(let url):
            picks[slot] = url
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError { session.importCharacter(.failure(error)) }
        }
    }

    func applyPicks() {
        session.importCharacterImages(idle: picks[.idle], speaking: picks[.talking],
                                      blinking: picks[.idleBlink], talkingBlinking: picks[.talkingBlink])
        clearAfterImport()
    }

    func apply(_ pending: PreviewSession.ImageReplacement) {
        session.applyImageReplacement(pending)
        clearAfterImport()
    }

    func startCharacter(from pending: PreviewSession.ImageReplacement) {
        session.startCharacter(from: pending)
        clearAfterImport()
    }

    /// A folder dropped on the Character stage takes the same import as Import Character Folder. Anything else is
    /// refused before it is opened, with a reason in the Character header.
    @discardableResult
    func dropOnStage(_ urls: [URL]) -> Bool {
        guard case .folder(let folder) = CharacterDrop(urls) else {
            session.importCharacter(.failure(DropRefusal.stage))
            return false
        }
        importFolder(.success(folder))
        return true
    }

    /// A PNG dropped on a pose row only becomes that pose's pending pick, as Choose does. Apply images opens it.
    @discardableResult
    func dropOnPose(_ urls: [URL], slot: Slot) -> Bool {
        guard case .png(let file) = CharacterDrop(urls) else {
            session.importCharacter(.failure(DropRefusal.pose))
            return false
        }
        picks[slot] = file
        return true
    }

    /// Keeps the picks while an error shows or Apply images still needs an answer.
    private func clearAfterImport() {
        guard session.characterError == nil, session.pendingImageReplacement == nil else { return }
        picks = [:]
    }
}

/// What a drop holds, checked with `lstat` before anything is opened: exactly one folder, or exactly one regular file
/// with a PNG name. Several items, a symbolic link, an alias, a file promise or any other type is nil. PackGuard
/// still opens every file without following links and checks every byte before any decode.
enum CharacterDrop: Equatable {
    case folder(URL)
    case png(URL)

    init?(_ urls: [URL]) {
        guard urls.count == 1, let url = urls.first, url.isFileURL else { return nil }
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        switch info.st_mode & S_IFMT {
        case S_IFDIR:
            self = .folder(url)
        case S_IFREG where UTType(filenameExtension: url.pathExtension)?.conforms(to: .png) == true
            && (try? url.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile != true:
            self = .png(url)
        default:
            return nil
        }
    }
}

/// Why a drop was refused.
enum DropRefusal: LocalizedError {
    case stage, pose

    var errorDescription: String? {
        switch self {
        case .stage:
            "Drop one folder with idle.png and talking.png. To use one image, drop it on its pose in the inspector."
        case .pose: "Drop one PNG file on a pose."
        }
    }
}
