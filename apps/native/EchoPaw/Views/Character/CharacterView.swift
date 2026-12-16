//
//  CharacterView.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import SwiftUI
import UniformTypeIdentifiers

struct CharacterView: View {
    @Bindable var session: PreviewSession
    @Binding var inspector: Bool
    /// Opens the Output page when the selected output is missing.
    var chooseOutput: (() -> Void)? = nil
    @State private var choosingImage = false
    @State private var choosingSlot = Slot.idle
    @State private var stageTargeted = false
    @State private var targetedSlot: Slot?
    /// The pose whose thumbnail is pressed, shown on the stage until release.
    @State private var heldSlot: Slot?

    private typealias Slot = CharacterImport.Slot
    private var characterImport: CharacterImport { session.characterImport }

    var body: some View {
        HStack(spacing: 0) {
            preview
                .frame(maxWidth: .infinity)
            if inspector {
                Divider()
                imageSettings
                    .frame(width: EP.inspectorWidth)
            }
        }
        .confirmationDialog(session.pendingImageReplacement?.title ?? "",
                            isPresented: $session.isConfirmingImageReplacement,
                            presenting: session.pendingImageReplacement) { pending in
            switch pending.hiddenCharacter {
            case .named:
                Button("Replace art", role: .destructive) { characterImport.apply(pending) }
                Button("Start new character", role: .destructive) { characterImport.startCharacter(from: pending) }
            case .unreadable:
                Button("Replace saved character", role: .destructive) { characterImport.startCharacter(from: pending) }
            case nil:
                Button("Apply and remove", role: .destructive) { characterImport.apply(pending) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            Text(pending.message)
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, EP.space4)
                .padding(.vertical, EP.space3)
            // The stopped banner, then after Resume the row that lists what is still off.
            if session.isStopped || !session.stillOffAfterResume.isEmpty {
                StopNotices(session: session)
                    .padding(.horizontal, EP.space4)
                    .padding(.bottom, EP.space3)
            }
            PreviewSurface(session: session, heldPose: heldPose)
                .overlay { DropHighlight(isTargeted: stageTargeted, cornerRadius: EP.radiusPanel) }
                // One folder imports through PackGuard, the same as Import Character Folder.
                .dropDestination(for: URL.self) { urls, _ in
                    characterImport.dropOnStage(urls)
                } isTargeted: { stageTargeted = $0 }
                .padding(.horizontal, EP.space4)
                .frame(maxHeight: .infinity)
            // The same status as on Dashboard, shown in every state, so the reason sits beside any dimmed button.
            Text(session.playbackLabel)
                .font(.callout)
                .foregroundStyle(blocksPlayback ? .primary : .secondary)
                .accessibilityLabel("Playback")
                .accessibilityValue(session.playbackLabel)
                .padding(.horizontal, EP.space4)
                .padding(.top, EP.space2)
            ViewThatFits(in: .horizontal) {
                HStack { previewButtons }.fixedSize(horizontal: true, vertical: false)
                VStack { previewButtons }
            }
            // Same size as the Dashboard transport, which shares Play sample line.
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .padding(EP.space3)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            // The Playback line above names the state, so this adds only the fix. The banner holds Resume preview.
            PlaybackReason(session: session, namesState: false, chooseOutput: chooseOutput)
                .frame(maxWidth: .infinity)
                .padding([.horizontal, .bottom], EP.space3)
        }
    }

    private var heldPose: HeldPose? {
        guard let heldSlot, let image = heldSlot.pose(in: session.character) else { return nil }
        return HeldPose(image: image, name: heldSlot.label)
    }

    /// Stopped, Muted and a missing output keep the sample line from playing, so they read in the primary color.
    private var blocksPlayback: Bool {
        session.isStopped || session.isMuted || !session.audio.isSelectedOutputAvailable
    }

    /// Keeps import and load errors beside Change character, so they stay visible with the inspector hidden.
    private var header: some View {
        VStack(alignment: .leading, spacing: EP.space2) {
            HStack(spacing: EP.space3) {
                VStack(alignment: .leading, spacing: EP.space1) {
                    // Says which character is live. Dashboard puts its mode line in the same place, so both titles
                    // sit at the same height.
                    if session.character != nil {
                        Label(session.usesStarterWolf ? "Starter wolf" : "Imported character",
                              systemImage: session.usesStarterWolf ? "pawprint" : "photo.artframe")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Text(session.character?.name ?? "Choose a character")
                        .font(BrandType.heading)
                        .accessibilityAddTraits(.isHeader)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Menu("Change character") {
                    ChangeCharacterMenuItems(session: session)
                    Divider()
                    RemoveImportedCharacterButton(session: session)
                }
                .fixedSize()
            }
            if let error = session.characterError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .wrapsInFull()
                    .accessibilityIdentifier("character.error")
            }
            if session.character?.idleHasOpaqueBorder == true {
                OpaqueArtNotice()
            }
        }
        .onChange(of: session.characterError) { _, error in
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
        .onChange(of: session.character?.idleHasOpaqueBorder) { _, opaque in
            if opaque == true { AccessibilityNotification.Announcement(OpaqueArtNotice.message).post() }
        }
    }

    private var imageSettings: some View {
        Form {
            Section {
                ForEach(Slot.allCases, id: \.self) { imagePicker($0) }
                if !characterImport.picks.isEmpty {
                    applyImages
                }
            } header: {
                Text("Character images")
            } footer: {
                Text("Blink images are optional. They show the same pose with eyes closed.")
            }
            if let character = session.character {
                Section("Look") {
                    if !character.outfits.isEmpty {
                        Picker("Outfit", selection: Binding(
                            get: { session.outfitID },
                            set: { session.selectOutfit($0) }
                        )) {
                            Text("Base outfit").tag(nil as String?)
                            ForEach(character.outfits) { outfit in
                                Text(outfit.name).tag(Optional(outfit.id))
                            }
                        }
                        .accessibilityIdentifier("character.outfit")
                    }
                    ForEach(character.accessories) { accessory in
                        Toggle(accessory.name, isOn: Binding(
                            get: { session.accessoryIDs.contains(accessory.id) },
                            set: { session.setAccessory(accessory.id, enabled: $0) }
                        ))
                        .accessibilityIdentifier("character.accessory.\(accessory.id)")
                    }
                    Toggle("Mirror horizontally", isOn: Binding(
                        get: { session.isMirrored },
                        set: { session.setMirrored($0) }
                    ))
                    if session.hasBlinkFrames {
                        // The second label line draws as the switch's secondary text, but the 2026-12-16 review
                        // measured the switch with the title "Auto-blink" and no help, so the note is also its hint.
                        Toggle(isOn: $session.blinksAutomatically) {
                            Text("Auto-blink")
                            if session.reducesMotion {
                                Text(Self.reduceMotionNote)
                            }
                        }
                        .accessibilityHint(session.reducesMotion ? Self.reduceMotionNote : "")
                    } else {
                        Label("No blink artwork supplied", systemImage: "eye.slash")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $choosingImage, allowedContentTypes: [.png]) { result in
            characterImport.pick(result, for: choosingSlot)
        }
    }

    private static let reduceMotionNote = "Paused in this preview while Reduce Motion is on. "
        + "The mascot window blinks whenever this is on."

    /// Cancel, then the prominent Apply images on the trailing side, as in a dialog.
    private var applyImages: some View {
        let applyBlocker = characterImport.applyBlocker
        return VStack(alignment: .leading, spacing: EP.space1) {
            HStack {
                Spacer(minLength: 0)
                Button("Cancel") { characterImport.picks = [:] }
                    .help("Discard the pending PNG selections")
                Button("Apply images", action: characterImport.applyPicks)
                    .buttonStyle(.borderedProminent)
                    .disabled(applyBlocker != nil)
                    .help(applyBlocker ?? "")
                    .accessibilityHint(applyBlocker ?? "")
            }
            if let applyBlocker {
                Text(applyBlocker)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("character.applyReason")
            }
        }
    }

    @ViewBuilder private var previewButtons: some View {
        TalkingButton(session: session)
        if session.hasBlinkFrames {
            Button("Preview blink", systemImage: "eye", action: session.previewBlink)
                .disabled(!session.canPreviewBlink)
        }
    }

    #if DEBUG
    /// Lets UI tests pick a PNG, since XCUITest could not see the open panel on hosted macOS 26 runners (2026-12-15).
    private var testImage: URL? {
        ProcessInfo.processInfo.environment["ECHOPAW_TEST_CHOOSE_PNG"].flatMap { $0.isEmpty ? nil : URL(filePath: $0) }
    }
    #endif

    private func imagePicker(_ slot: Slot) -> some View {
        let selection = characterImport.picks[slot]
        let pose = slot.pose(in: session.character)
        return HStack(spacing: EP.space2) {
            // A pending pick keeps the document icon, because PackGuard has not opened it yet. Only an approved pose
            // can be held on the stage. Like Hold to Talk, the hold is for the pointer and stays out of the
            // accessibility tree. The four thumbnails differ by a few pixels, so this is how to check each frame.
            Group {
                if selection != nil {
                    Image(systemName: "doc")
                } else if let pose {
                    Button {} label: {
                        Image(nsImage: pose).resizable().interpolation(.high).scaledToFit()
                    }
                    .buttonStyle(HoldToShowStyle { pressed in
                        if pressed { heldSlot = slot } else if heldSlot == slot { heldSlot = nil }
                    })
                    .focusable(false)
                    .help("Hold to show \(slot.label) on the stage")
                } else {
                    Image(systemName: slot.emptySymbol)
                }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            // The pending file name sits under the pose label, not under the thumbnail.
            VStack(alignment: .leading, spacing: 0) {
                Text(slot.label)
                    .fixedSize(horizontal: false, vertical: true)
                if let selection {
                    Text(selection.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(selection.lastPathComponent)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Choose…") {
                #if DEBUG
                if let testImage {
                    characterImport.pick(.success(testImage), for: slot)
                    return
                }
                #endif
                choosingSlot = slot
                choosingImage = true
            }
            .controlSize(.small)
            .fixedSize()
            .help(slot.help)
            .accessibilityLabel(slot.title)
            .accessibilityValue(selection?.lastPathComponent
                ?? (pose == nil ? "None supplied" : "No replacement selected"))
        }
        .overlay { DropHighlight(isTargeted: targetedSlot == slot, cornerRadius: EP.radiusControl).padding(-EP.space1) }
        // One PNG only becomes this pose's pending pick. Apply images checks it with PackGuard.
        .dropDestination(for: URL.self) { urls, _ in
            characterImport.dropOnPose(urls, slot: slot)
        } isTargeted: { targeted in
            if targeted { targetedSlot = slot } else if targetedSlot == slot { targetedSlot = nil }
        }
    }

    /// Reports press and release, so a thumbnail holds its pose on the stage only while the pointer is down on it.
    private struct HoldToShowStyle: ButtonStyle {
        let onPress: (Bool) -> Void

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .opacity(configuration.isPressed ? 0.6 : 1)
                .contentShape(.rect)
                .onChange(of: configuration.isPressed) { _, pressed in onPress(pressed) }
                // If the pose goes away mid-hold, no release arrives, so let go here instead.
                .onDisappear { onPress(false) }
        }
    }

    /// A dashed accent outline while a drag hovers a drop target.
    private struct DropHighlight: View {
        let isTargeted: Bool
        let cornerRadius: CGFloat

        var body: some View {
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(.tint, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                .opacity(isTargeted ? 1 : 0)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    /// Shown while the character's Idle image has a solid background, which OBS would show as a box. Green screen
    /// cannot fix that, because the art draws over the green, so this points to the image guide instead.
    private struct OpaqueArtNotice: View {
        static let message = "This art has no transparent background, so viewers will see a box around it. "
            + "Export it again with a transparent background."
        /// The docs site is not live yet, so this opens the guide on GitHub (owner decision C13, 2026-12-16).
        static let guide = URL(string:
            "https://github.com/MrDemonWolf/echopaw/blob/main/apps/docs/src/content/docs/character/images.md")!

        var body: some View {
            VStack(alignment: .leading, spacing: EP.space1) {
                Label(Self.message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .wrapsInFull()
                    .accessibilityIdentifier("character.opaqueArt")
                Link("PNG requirements", destination: Self.guide)
                    .font(.callout)
                    .help("Open the PNG requirements guide in your browser")
            }
        }
    }
}
