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
    /// The narrowest Character page that shows the inspector beside the stage. The workspace collapses the inspector
    /// below it without resizing the window, and keeps the streamer's choice for when the page grows. It is the
    /// inspector and its divider, 273 points, plus the stage column's own minimum, 405 points, which the still-off row
    /// sets when each part's state and button take a line, measured offscreen on macOS 27.0.1 on 2026-12-16, rounded
    /// up. 680 is also the page at the old 864-point minimum window on the macOS 26 runner, where CI checked this
    /// layout, and it stays under the 740-point minimum window, so hiding the sidebar always makes room.
    nonisolated static let inspectorMinimumPageWidth: CGFloat = 680

    @Bindable var session: PreviewSession
    /// Whether the inspector shows. The workspace passes the streamer's choice only while the page has room for it.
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
                HStack(spacing: 0) {
                    Divider()
                    imageSettings
                        .frame(width: EP.inspectorWidth)
                }
                // Slides in from the trailing edge while the stage narrows (design review round 2, B9). The window
                // width must not change. CI runs with Reduce Motion on, so the design system checklist asks for a
                // hands-on check of the slide.
                .transition(.move(edge: .trailing))
            }
        }
        .motion(value: inspector)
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

    /// Uses the Dashboard's header, margin and spacing, so the heading and the stage top stay put between the two pages,
    /// and left-aligns the transport as the Dashboard does (design review round 2, B10).
    private var preview: some View {
        VStack(alignment: .leading, spacing: StageLayout.spacing) {
            header
            // The stopped banner, then after Resume the row that lists what is still off.
            if session.isStopped || !session.stillOffAfterResume.isEmpty {
                StopNotices(session: session)
            }
            PreviewSurface(session: session, heldPose: heldPose)
                .overlay { DropHighlight(isTargeted: stageTargeted, cornerRadius: EP.radiusPanel) }
                // One folder imports through PackGuard, the same as Import Character Folder.
                .dropDestination(for: URL.self) { urls, _ in
                    characterImport.dropOnStage(urls)
                } isTargeted: { stageTargeted = $0 }
                .frame(maxHeight: .infinity)
            // The same status as on Dashboard, shown in every state, so the reason sits beside any dimmed button.
            Text(session.playbackLabel)
                .font(.callout)
                .foregroundStyle(session.playbackIsBlocked ? HierarchicalShapeStyle.primary : .secondary)
                .accessibilityLabel("Playback")
                .accessibilityValue(session.playbackLabel)
            ViewThatFits(in: .horizontal) {
                HStack { previewButtons }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading) { previewButtons }
            }
            // Same size as the Dashboard transport, which shares Play sample line.
            .controlSize(.large)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            // The Playback line above names the state, so this adds only the fix. The banner holds Resume, and
            // while the still-off row lists speech, its Unmute speech is the one fix on the page.
            if !session.stillOffAfterResume.contains(.speech) {
                PlaybackReason(session: session, namesState: false, chooseOutput: chooseOutput)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(StageLayout.margin)
        // Notices fade and the stage and buttons slide, as on the Dashboard (design review round 2, B9). Stop and mute
        // stay instant, so the stopped banner, and the still-off row that takes its place on Resume, appear at once.
        .withoutMotion(when: session.isStopped)
        .withoutMotion(when: session.isMuted)
        .motion(value: session.characterError)
        .motion(value: session.character?.idleHasOpaqueBorder)
        .motion(value: PlaybackReason.Reason(session))
        .motion(value: session.stillOffAfterResume.isEmpty)
    }

    private var heldPose: HeldPose? {
        guard let heldSlot, let image = heldSlot.pose(in: session.character) else { return nil }
        return HeldPose(image: image, name: heldSlot.label)
    }

    /// Keeps import and load errors beside Change character, so they stay visible with the inspector hidden. The
    /// eyebrow says which character is live, where the Dashboard names its mode, so the name sits where the
    /// Dashboard's does.
    private var header: some View {
        StageHeader(title: session.character?.name ?? "Choose a character") {
            if session.character != nil {
                Label(session.usesStarterWolf ? "Starter wolf" : "Imported character",
                      systemImage: session.usesStarterWolf ? "pawprint" : "photo.artframe")
            }
        } trailing: {
            Menu("Change character") {
                ChangeCharacterMenuItems(session: session)
                Divider()
                RemoveImportedCharacterButton(session: session)
            }
            .fixedSize()
        } detail: {
            // The detail slot stacks its views, so the error and the art notice share one column.
            VStack(alignment: .leading, spacing: EP.space2) {
                if let error = session.characterError {
                    NoticeLabel(error)
                        .wrapsInFull()
                        .accessibilityIdentifier("character.error")
                }
                if session.character?.idleHasOpaqueBorder == true {
                    OpaqueArtNotice()
                }
            }
        }
        .onChange(of: session.characterError) { _, error in
            if let error { VoiceOverAnnouncer.shared.announce(error) }
        }
        .onChange(of: Self.opaqueArtKey(for: session.character)) { _, art in
            if art != nil { VoiceOverAnnouncer.shared.announce(OpaqueArtNotice.message) }
        }
    }

    /// Which art the opaque-art notice is about, or nil when it does not show. Art that replaces other opaque art gets
    /// its own key, so its notice is announced too. Before, the announcement followed the flag alone, which stayed true.
    static func opaqueArtKey(for character: CharacterPack?) -> ObjectIdentifier? {
        guard let character, character.idleHasOpaqueBorder else { return nil }
        return ObjectIdentifier(character.idle)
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
                        NoticeLabel("No blink artwork supplied", severity: .note, systemImage: "eye.slash")
                    }
                }
            }
        }
        .formStyle(.grouped)
        // The pending Apply row fades in under the picks and Look slides down to make room (design review round 2, B9).
        .motion(value: characterImport.picks.isEmpty)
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
                    .filledAccent()
                    .disabled(applyBlocker != nil)
                    .help(applyBlocker ?? "")
                    .accessibilityHint(applyBlocker ?? "")
            }
            if let applyBlocker {
                // A note: the dimmed Apply images beside it already shows that nothing can happen yet.
                NoticeLabel(applyBlocker, severity: .note)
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
            // can be held on the stage. The four thumbnails differ by a few pixels, so this is how to check each frame.
            Group {
                if selection != nil {
                    Image(systemName: "doc")
                        .accessibilityHidden(true)
                } else if let pose {
                    PoseThumbnail(image: pose, name: slot.label, isShown: heldSlot == slot) { shown in
                        heldSlot = Self.heldSlot(heldSlot, showing: slot, shown)
                    }
                } else {
                    Image(systemName: slot.emptySymbol)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 32, height: 32)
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

    /// The pose the stage holds after a thumbnail shows or lets go of `slot`. One pose shows at a time, and letting go
    /// of a pose that is not held leaves the held one alone. Only the stage preview reads this.
    static func heldSlot(_ held: CharacterImport.Slot?, showing slot: CharacterImport.Slot,
                         _ shown: Bool) -> CharacterImport.Slot? {
        if shown { return slot }
        return held == slot ? nil : held
    }

    /// An approved pose's thumbnail, which holds that pose on the stage while the streamer asks (design review round 2,
    /// B15). The pointer holds it while pressed. With keyboard navigation on, Tab reaches the thumbnail and holding
    /// Space holds the pose, as the pointer does. VoiceOver, Voice Control and Full Keyboard Access act through the
    /// accessibility tree, which has no press and hold, so there the thumbnail is a switch that holds the pose until
    /// it is switched off. Only the stage preview changes: not the mascot window, sound, the session or anything saved.
    private struct PoseThumbnail: View {
        let image: NSImage
        /// The pose's inspector label, such as Idle blink.
        let name: String
        let isShown: Bool
        let show: @MainActor (Bool) -> Void
        @FocusState private var isFocused: Bool
        /// True while Space holds the pose, so moving focus away mid-hold lets go. A switch turned on with VoiceOver
        /// stays on as focus moves.
        @State private var spaceHolds = false

        static func switchTitle(for name: String) -> String { "Show \(name) on the stage" }

        var body: some View {
            // The button handles the pointer only. It stays out of the key view loop, so a Space press never reaches
            // its action, and the stack around it takes keyboard focus instead.
            ZStack {
                Button {} label: {
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                }
                .buttonStyle(HoldToShowStyle(onPress: show))
                .focusable(false)
            }
            .opacity(isShown ? 0.6 : 1)
            .focusable(interactions: .activate)
            .focused($isFocused)
            // Key repeats are taken too, so holding Space never beeps.
            .onKeyPress(.space, phases: .all) { press in
                if press.phase != .repeat {
                    spaceHolds = press.phase == .down
                    show(spaceHolds)
                }
                return .handled
            }
            .onChange(of: isFocused) { _, focused in
                if !focused, spaceHolds {
                    spaceHolds = false
                    show(false)
                }
            }
            .help("Hold to show \(name) on the stage")
            .accessibilityRepresentation {
                // The setter wraps `show` in a closure. Passing `show` itself crashed the Swift 6.3.3 compiler in
                // Xcode 26.6 while it converted the main actor function for Binding (CI run 49878683756, 2026-12-16).
                Toggle(Self.switchTitle(for: name), isOn: Binding(get: { isShown }, set: { show($0) }))
            }
        }
    }

    /// Reports press and release, so a thumbnail holds its pose on the stage only while the pointer is down on it.
    private struct HoldToShowStyle: ButtonStyle {
        let onPress: @MainActor (Bool) -> Void

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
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
                NoticeLabel(Self.message)
                    .wrapsInFull()
                    .accessibilityIdentifier("character.opaqueArt")
                Link("PNG requirements", destination: Self.guide)
                    .font(.callout)
                    .help("Open the PNG requirements guide in your browser")
            }
        }
    }
}

#if DEBUG
#Preview("Character") { CharacterStagePreview(.ready) }
#Preview("Character, stopped") { CharacterStagePreview(.stopped) }
#Preview("Character, after Resume") { CharacterStagePreview(.resumed) }

/// The Character page with its inspector, at the default window's detail size.
private struct CharacterStagePreview: View {
    let fixture: PreviewFixture

    init(_ state: PreviewFixture.State) { fixture = PreviewFixture(state) }

    var body: some View {
        CharacterView(session: fixture.session, inspector: .constant(true))
            .previewFixture(fixture)
            .frame(width: 764, height: 620)
    }
}
#endif
