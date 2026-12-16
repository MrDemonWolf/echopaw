//
//  WorkspaceLayoutTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-15.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import SwiftUI
import Testing
@testable import EchoPaw

/// The workspace window sizes to its content, and its split view takes each column's minimum from a zero size proposal.
/// In CI run 49719650693 (2026-12-15) the saved character notice measured one character per line there, so the
/// dashboard was laid out 1801 pt tall and its header and Open Character button sat above the screen.
@MainActor
@Suite("Workspace minimum size")
struct WorkspaceLayoutTests {
    enum Notice: String, CaseIterable, Sendable {
        case savedCharacter, audioError, both
    }

    /// The detail column's width at the minimum window size with the sidebar shown.
    private static let detailWidth = EP.workspaceMinWidth - EP.sidebarWidth

    @Test("Dashboard notices fit the minimum window", arguments: Notice.allCases)
    func dashboardNoticesFit(_ notice: Notice) throws {
        let fixture = try Fixture(unreadableCharacter: notice != .audioError, missingOutput: notice != .savedCharacter)
        defer { fixture.remove() }
        let session = fixture.session
        try #require(session.savedCharacterFailedToLoad == (notice != .audioError))
        try #require((session.audio.lastError != nil) == (notice != .savedCharacter))

        let minimum = Self.minimumSize(of: SessionDashboard(session: session, chooseOutput: {}, tryTalk: {},
                                                            openCharacter: {}), in: fixture)
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= Self.detailWidth)
    }

    @Test("The Character header error fits the minimum window", arguments: [true, false])
    func characterErrorFits(inspector: Bool) throws {
        let fixture = try Fixture(unreadableCharacter: true, missingOutput: false)
        defer { fixture.remove() }
        try #require(fixture.session.characterError != nil)

        let minimum = Self.minimumSize(of: CharacterView(session: fixture.session, inspector: .constant(inspector)),
                                       in: fixture)
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= Self.detailWidth)
    }

    enum StoppedPage: String, CaseIterable, Sendable {
        case dashboard, characterWithInspector, characterWithoutInspector
    }

    /// The banner's message wraps, so it must not repeat the one character per line measurement above.
    @Test("The stopped banner fits the minimum window", arguments: StoppedPage.allCases)
    func stoppedBannerFits(_ page: StoppedPage) throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let session = fixture.session
        session.emergencyStop()
        try #require(session.isStopped)

        let minimum = switch page {
        case .dashboard:
            Self.minimumSize(of: SessionDashboard(session: session, chooseOutput: {}, tryTalk: {}, openCharacter: {}),
                             in: fixture)
        case .characterWithInspector:
            Self.minimumSize(of: CharacterView(session: session, inspector: .constant(true)), in: fixture)
        case .characterWithoutInspector:
            Self.minimumSize(of: CharacterView(session: session, inspector: .constant(false)), in: fixture)
        }
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= Self.detailWidth)
    }

    /// After Resume the still-off row lists all three parts, each with a button, and the OBS hint wraps. It takes the
    /// banner's place, so it must fit the minimum window too.
    @Test("The still-off row fits the minimum window", arguments: StoppedPage.allCases)
    func stillOffRowFits(_ page: StoppedPage) throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let session = fixture.session
        session.emergencyStop()
        session.resume()
        try #require(session.stillOffAfterResume == PreviewSession.SessionPart.allCases)

        let minimum = switch page {
        case .dashboard:
            Self.minimumSize(of: SessionDashboard(session: session, chooseOutput: {}, tryTalk: {}, openCharacter: {}),
                             in: fixture)
        case .characterWithInspector:
            Self.minimumSize(of: CharacterView(session: session, inspector: .constant(true)), in: fixture)
        case .characterWithoutInspector:
            Self.minimumSize(of: CharacterView(session: session, inspector: .constant(false)), in: fixture)
        }
        #expect(minimum.height <= EP.workspaceMinHeight)
        #expect(minimum.width <= Self.detailWidth)
    }

    /// Dashboard fills the eyebrow and detail lines and Character leaves them empty, so the shared header must keep its
    /// height either way, or the heading and the stage top move between the two pages (design review round 2, B10).
    @Test("The stage header keeps its height when its eyebrow and detail lines are empty")
    func stageHeaderKeepsEmptyLines() throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let filled = StageHeader(title: "Blue wolf") {
            Label(PreviewSession.modeLabel, systemImage: "bubble.left.and.bubble.right")
        } trailing: {
            Button("Show mascot window", systemImage: "macwindow.on.rectangle") {}
        } detail: {
            SessionStateLine(session: fixture.session)
        }
        let empty = StageHeader(title: "Blue wolf") {
            EmptyView()
        } trailing: {
            Menu("Change character") { Button("Import folder…") {} }.fixedSize()
        } detail: {
            EmptyView()
        }
        let width = Self.detailWidth - 2 * StageLayout.margin
        let filledHeight = Self.height(of: filled, width: width, in: fixture)
        #expect(filledHeight > 0)
        #expect(abs(filledHeight - Self.height(of: empty, width: width, in: fixture)) < 0.5)
    }

    /// Renders both pages at the detail size of the minimum window, then finds the heading, the first row of primary
    /// text, and the stage top, the first row of the light paper stage. Both must match across the two pages.
    @Test("The heading and the stage top sit at the same height on Dashboard and Character")
    func headingAndStageTopMatch() throws {
        let fixture = try Fixture(unreadableCharacter: false, missingOutput: false)
        defer { fixture.remove() }
        let session = fixture.session
        let size = CGSize(width: Self.detailWidth, height: EP.workspaceMinHeight)
        let dashboard = try Self.render(SessionDashboard(session: session, chooseOutput: {}, tryTalk: {},
                                                         openCharacter: {}), size: size, in: fixture)
        let character = try Self.render(CharacterView(session: session, inspector: .constant(false)), size: size,
                                        in: fixture)

        let margin = Int(StageLayout.margin)
        let dashboardHeading = try #require(Self.firstRow(in: dashboard, columns: margin..<(margin + 60), where: Self.isInk))
        let characterHeading = try #require(Self.firstRow(in: character, columns: margin..<(margin + 60), where: Self.isInk))
        #expect(dashboardHeading == characterHeading)
        let dashboardStage = try #require(Self.firstRow(in: dashboard, columns: 60..<61, where: Self.isPaper))
        let characterStage = try #require(Self.firstRow(in: character, columns: 60..<61, where: Self.isPaper))
        #expect(dashboardStage == characterStage)
        #expect(dashboardStage > dashboardHeading)
    }

    private static func render(_ view: some View, size: CGSize, in fixture: Fixture) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .light)
            .environment(fixture.mic)
            .defaultAppStorage(fixture.preferences))
        renderer.scale = 1
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    /// The first row, from the top, with a pixel in `columns` that matches.
    private static func firstRow(in bitmap: NSBitmapImageRep, columns: Range<Int>,
                                 where matches: (NSColor) -> Bool) -> Int? {
        (0..<bitmap.pixelsHigh).first { y in
            columns.contains { x in bitmap.colorAt(x: x, y: y).map(matches) ?? false }
        }
    }

    /// Primary label text in light appearance: nearly opaque and nearly black. Secondary text, such as the eyebrow
    /// line, draws at about half opacity and does not match.
    private static func isInk(_ color: NSColor) -> Bool {
        guard let rgb = color.usingColorSpace(.sRGB) else { return false }
        return rgb.alphaComponent > 0.7 && max(rgb.redComponent, rgb.greenComponent, rgb.blueComponent) < 0.3
    }

    /// The light stage: `EP.paper` and its quiet tiles, both opaque and blue-tinted.
    private static func isPaper(_ color: NSColor) -> Bool {
        guard let rgb = color.usingColorSpace(.sRGB) else { return false }
        return rgb.alphaComponent > 0.9 && rgb.blueComponent > 0.92 && rgb.blueComponent - rgb.redComponent > 0.03
    }

    private static func height(of view: some View, width: CGFloat, in fixture: Fixture) -> CGFloat {
        NSHostingController(rootView: view.environment(fixture.mic).defaultAppStorage(fixture.preferences))
            .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    /// Measures with the microphone and throwaway preferences the workspace window provides, so the Dashboard shows
    /// its state line, Start listening and the still-off row's listening part as in the app.
    private static func minimumSize(of view: some View, in fixture: Fixture) -> CGSize {
        NSHostingController(rootView: view.environment(fixture.mic).defaultAppStorage(fixture.preferences))
            .sizeThatFits(in: .zero)
    }
}

@MainActor
private struct Fixture {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "EchoPawLayout-" + UUID().uuidString, directoryHint: .isDirectory)
    /// Keeps the plist under `root` instead of ~/Library/Preferences. See TestPreferences.
    var suite: String { TestPreferences.domain(in: root) }
    let preferences: UserDefaults
    let session: PreviewSession
    /// Never started, and it refuses access if anything asks.
    let mic = LocalMicrophone(authorize: { false }, authorizeSpeech: { false }) { _ in }

    init(unreadableCharacter: Bool, missingOutput: Bool) throws {
        preferences = try #require(UserDefaults(suiteName: TestPreferences.domain(in: root)))
        let storage = root.appending(path: "Characters", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        if unreadableCharacter {
            try Data("not a character".utf8).write(to: storage.appending(path: "character.plist"))
        }
        if missingOutput { preferences.set("ep-test-missing-output", forKey: "outputDeviceUID") }
        session = PreviewSession(preferences: preferences, characterStorage: storage)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
        preferences.removePersistentDomain(forName: suite)
    }
}
