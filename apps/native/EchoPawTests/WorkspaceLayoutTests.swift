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
    @Test("The Rehearsal stopped banner fits the minimum window", arguments: StoppedPage.allCases)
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
            Label("Offline rehearsal", systemImage: "headphones")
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
