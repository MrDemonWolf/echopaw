//
//  ScreenshotTourTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-12-16.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import XCTest

/// Captures every workspace page, the onboarding welcome and finish screens, the OBS mascot window, the stopped
/// banner and what stays off after Resume in light and dark, so design reviews can see the app without running it.
/// Shots are named tour-<appearance>-<size>-<page> with pages numbered in sidebar order, and CI uploads them as the
/// ui-tour-screenshots artifact. A run with ECHOPAW_TOUR_SUFFIX set adds -<suffix> to every name, so the macOS 15 job's
/// shots end in -macos15. The tour uses the starter wolf and a synthetic PNG, and it never signs in or calls a
/// provider.
@MainActor
final class ScreenshotTourTests: XCTestCase {
    private enum Page: String, CaseIterable {
        case dashboard = "Dashboard"
        case character = "Character"
        case audio = "Output"
        case microphone = "Microphone"
        case twitch = "Twitch"
        case apiKeys = "API keys"
        case general = "General"

        var slug: String {
            switch self {
            case .dashboard: "01-dashboard"
            case .character: "02-character"
            case .audio: "03-output"
            case .microphone: "04-microphone"
            case .twitch: "05-twitch"
            case .apiKeys: "06-api-keys"
            case .general: "07-general"
            }
        }
    }

    private static let defaultWidth: CGFloat = 940
    private static let defaultHeight: CGFloat = 710
    private static let minimumWidth: CGFloat = 740
    private static let minimumHeight: CGFloat = 544
    private static let fixtureName = "sample-pose.png"
    private static let imagePickers = ["Choose idle image", "Choose talking image",
                                       "Choose idle blink image", "Choose talking blink image"]

    func testDarkDefaultSize() {
        tourAtDefaultSize("dark")
    }

    func testDarkMinimumSize() throws {
        try tourAtMinimumSize("dark")
    }

    func testLightDefaultSize() {
        tourAtDefaultSize("light")
    }

    func testLightMinimumSize() throws {
        try tourAtMinimumSize("light")
    }

    /// The onboarding welcome and finish screens, every sidebar page at the default window size, then the mascot
    /// window.
    private func tourAtDefaultSize(_ appearance: String) {
        let app = launch(appearance)
        defer { quit(app) }

        let guide = app.windows["Quick Start"]
        XCTAssertTrue(guide.staticTexts["Welcome to EchoPaw"].waitForExistence(timeout: 10))
        XCTAssertTrue(guide.buttons["Get started"].waitForExistence(timeout: 5))
        keep(guide, as: "tour-\(appearance)-default-08-onboarding-welcome")
        checkAccent(of: guide.buttons["Get started"].firstMatch, named: "Get started", minimum: 400)
        // At the welcome step only the first capsule is filled: 24 x 8 points, 160 full-color pixels at 1x in runs
        // 49902097891 and 49915356605 (2026-12-16).
        checkAccent(of: guide.descendants(matching: .any).matching(identifier: "onboarding.progress").firstMatch,
                    named: "The Quick Start step capsules", minimum: 100)
        guide.buttons["Skip setup"].click()
        let openDashboard = guide.buttons["Open Dashboard"]
        XCTAssertTrue(openDashboard.waitForExistence(timeout: 5))
        // The finish screen with Practice the stop not pressed, so the pages after it keep sound on.
        XCTAssertTrue(guide.buttons["Try Emergency stop"].waitForExistence(timeout: 5))
        keep(guide, as: "tour-\(appearance)-default-08-onboarding-finish")
        openDashboard.click()
        XCTAssertTrue(guide.waitForNonExistence(timeout: 5))

        let window = app.windows["dashboard"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        XCTAssertTrue(window.wait(for: \.title, toEqual: Page.dashboard.rawValue, timeout: 5))
        moveToTop(window)
        let chrome = shrinkToMinimum(window)
        growToDefault(window, chrome: chrome)
        for page in Page.allCases {
            show(page, in: window)
            keepWorkspace(window, as: "tour-\(appearance)-default-\(page.slug)")
            if page == .dashboard {
                checkAccent(of: window.buttons["Play sample line"].firstMatch, named: "Play sample line", minimum: 400)
            }
            if page == .twitch { keepTwitchSignIn(in: window, as: "tour-\(appearance)-default-05-twitch-waiting") }
        }

        // Last, because opening the mascot window adds Recent activity to the Dashboard.
        show(.dashboard, in: window)
        window.buttons["Show mascot window"].click()
        XCTAssertTrue(window.buttons["Hide mascot window"].waitForExistence(timeout: 5))
        restPointer(in: window)
        keepMascot(of: app, as: "tour-\(appearance)-default-09-obs-mascot")

        // EchoPaw asks before quitting while the mascot window is open, so close it before the tour quits. The
        // shortcut works even when the panel covers the Dashboard button, since the panel never takes the keyboard.
        app.typeKey("o", modifierFlags: [.command, .shift])
        XCTAssertTrue(window.buttons["Show mascot window"].waitForExistence(timeout: 5))
    }

    /// Dashboard and Character at the minimum size. Character first beside the sidebar, where the inspector collapses
    /// by itself, then with the inspector shown, which hides the sidebar to make room, holding four picks, and hidden.
    /// Then both pages while Emergency stop is latched and after a double click on Resume.
    private func tourAtMinimumSize(_ appearance: String) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let fixture = folder.appending(path: Self.fixtureName)
        let sample = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "EchoPaw/Resources/SampleCharacter/idle.png")
        try FileManager.default.copyItem(at: sample, to: fixture)

        let app = launch(appearance, onboardingCompleted: true, choosing: fixture)
        defer { quit(app) }

        let window = app.windows["dashboard"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        XCTAssertTrue(window.wait(for: \.title, toEqual: Page.dashboard.rawValue, timeout: 10))
        moveToTop(window)
        let chrome = shrinkToMinimum(window)
        show(.dashboard, in: window)
        keepWorkspace(window, as: "tour-\(appearance)-minimum-01-dashboard")
        show(.character, opensInspector: false, in: window)
        let inspector = window.buttons["workspace.inspectorToggle"].firstMatch
        let idlePicker = window.buttons[Self.imagePickers[0]]
        XCTAssertTrue(inspector.wait(for: \.label, toEqual: "Show Inspector", timeout: 5),
                      "The inspector collapses beside the sidebar at the minimum width")
        XCTAssertFalse(idlePicker.exists)
        keepWorkspace(window, as: "tour-\(appearance)-minimum-02-character-inspector-collapsed")

        // Show Inspector hides the sidebar to make room, without resizing the window.
        inspector.click()
        XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
        XCTAssertTrue(window.buttons["workspace.sidebarToggle"].firstMatch
            .wait(for: \.label, toEqual: "Show Sidebar", timeout: 5))
        XCTAssertEqual(window.frame.width, Self.minimumWidth, accuracy: 4)

        // The debug hook picks the same PNG for every slot, so all four rows show a pending filename.
        for title in Self.imagePickers {
            let picker = window.buttons[title]
            XCTAssertTrue(picker.waitForExistence(timeout: 5))
            picker.click()
            let picked = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", Self.fixtureName),
                                                   object: picker)
            XCTAssertEqual(XCTWaiter.wait(for: [picked], timeout: 5), .completed, "\(title) should hold the pick")
        }
        let apply = window.buttons["Apply images"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        XCTAssertTrue(apply.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        keepWorkspace(window, as: "tour-\(appearance)-minimum-02-character-images-pending")
        window.buttons["Cancel"].click()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 5))

        app.typeKey("i", modifierFlags: [.command, .control])
        XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5))
        keepWorkspace(window, as: "tour-\(appearance)-minimum-02-character-inspector-hidden")

        // The stopped shots want the inspector shown, where the stage is narrowest. SwiftUI also saves it, the sidebar
        // and the window frame for the next launch, so leave them as a fresh run has them.
        app.typeKey("i", modifierFlags: [.command, .control])
        XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
        keepStopped(window, appearance: appearance)
        growToDefault(window, chrome: chrome)
        settle()
    }

    /// The stopped banner on Character with the inspector shown and the sidebar hidden, where the stage is narrowest,
    /// and on Dashboard. Then a double click on Resume on Character, the still-off row it leaves on both pages, and
    /// Dismiss, which hides the row without turning anything on.
    private func keepStopped(_ window: XCUIElement, appearance: String) {
        let stop = window.buttons["Emergency stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        stop.click()
        let banner = window.descendants(matching: .any).matching(identifier: "session.stoppedBanner").firstMatch
        let resume = window.buttons["Resume"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "Character should show the stopped banner")
        XCTAssertTrue(stop.wait(for: \.isEnabled, toEqual: false, timeout: 5), "Emergency stop stays, disabled")
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        XCTAssertTrue(window.frame.contains(resume.frame), "Resume should fit beside the inspector")
        keepWorkspace(window, as: "tour-\(appearance)-minimum-02-character-stopped")

        show(.dashboard, in: window)
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "Dashboard should show the stopped banner")
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        keepWorkspace(window, as: "tour-\(appearance)-minimum-01-dashboard-stopped")

        // At this size the still-off row's Show mascot window takes the leading part of Resume's place on Character,
        // so a double click there would put the character back in OBS without the guard (final check, 2026-12-16).
        // With the inspector shown at the 740-point minimum, an offscreen layout on macOS 27.0.1 (2026-12-16) put
        // Show mascot window under Resume's leading fifth and lower half, and Resume's center beside it, so the double
        // click aims there instead of at the center. Check that the second click really lands on Show mascot window.
        // If a layout change moves it, this fails instead of passing without testing the guard.
        show(.character, in: window)
        XCTAssertTrue(window.buttons["workspace.sidebarToggle"].firstMatch
            .wait(for: \.label, toEqual: "Show Sidebar", timeout: 5))
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "Character should still show the stopped banner")
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        let target = resume.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.75))
        let secondClick = target.screenPoint
        target.doubleClick()
        XCTAssertTrue(banner.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stop.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        let stillOff = window.descendants(matching: .any).matching(identifier: "session.stillOff").firstMatch
        XCTAssertTrue(stillOff.waitForExistence(timeout: 5), "Character should list what is still off after Resume")
        // The button only exists while the mascot window is hidden. Once shown, a note takes its place.
        let showWindow = window.buttons["stillOff.mascotWindow"]
        XCTAssertTrue(showWindow.waitForExistence(timeout: 5), "The second click must not show the mascot window")
        XCTAssertTrue(showWindow.frame.contains(secondClick),
                      "The second click should land on Show mascot window: \(secondClick) is outside \(showWindow.frame)")
        XCTAssertFalse(window.descendants(matching: .any).matching(identifier: "stillOff.backOn.mascotWindow").firstMatch
            .exists, "The mascot window stays hidden")
        // Character shows each part's state beside its button, beside the inspector where the stage is narrowest.
        XCTAssertTrue(window.buttons["stillOff.speech"].waitForExistence(timeout: 5))
        XCTAssertTrue(window.frame.contains(window.buttons["stillOff.speech"].frame), "The row should fit")
        keepWorkspace(window, as: "tour-\(appearance)-minimum-02-character-resumed")

        show(.dashboard, in: window)
        XCTAssertTrue(stillOff.waitForExistence(timeout: 5), "Dashboard should list what is still off after Resume")
        XCTAssertTrue(window.buttons["stillOff.speech"].waitForExistence(timeout: 5))
        keepWorkspace(window, as: "tour-\(appearance)-minimum-01-dashboard-resumed")
        let dismiss = window.buttons["stillOff.dismiss"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 5))
        dismiss.click()
        XCTAssertTrue(stillOff.waitForNonExistence(timeout: 5), "Dismiss hides the still-off row")
        XCTAssertTrue(window.buttons["Unmute speech"].waitForExistence(timeout: 5), "Dismiss turns nothing back on")
    }

    /// Quits with Command-Q, as a person does. EchoPaw asks before quitting while the mascot window is open or the
    /// microphone is listening. The tours turn both off first, but if a failed step left one on, the question would
    /// hold the quit open, so answer Quit and only then fall back to terminate.
    private func quit(_ app: XCUIApplication) {
        guard app.state != .notRunning else { return }
        app.typeKey("q", modifierFlags: .command)
        if app.wait(for: .notRunning, timeout: 5) { return }
        let answer = app.buttons["Quit"]
        if answer.waitForExistence(timeout: 2) {
            XCTContext.runActivity(named: "The quit question appeared, so answer Quit") { _ in answer.click() }
            if app.wait(for: .notRunning, timeout: 5) { return }
        }
        app.terminate()
    }

    private func launch(_ appearance: String, onboardingCompleted: Bool = false,
                        choosing image: URL? = nil) -> XCUIApplication {
        let app = makeEchoPaw()
        // Opening a page must not ask for microphone access, so a request stops the app instead of showing a prompt.
        app.launchEnvironment["ECHOPAW_TEST_FORBID_MIC_PERMISSION"] = "1"
        // Twitch sign-in gets a synthetic device code from the Debug app and never contacts Twitch. The synthetic
        // client ID turns Connect on the way the built-in ID does in a GitHub build.
        app.launchEnvironment["ECHOPAW_TEST_TWITCH_WAITING"] = "1"
        app.launchEnvironment["ECHOPAW_TEST_TWITCH_CLIENT_ID"] = "eptestclient"
        if let image {
            // 2026-12-15: XCUITest could not see the open panel on the hosted macOS 26 runner (run 49707422970).
            app.launchEnvironment["ECHOPAW_TEST_CHOOSE_PNG"] = image.path
        }
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-useSampleCharacter", "YES",
                               "-blinkAutomatically", "NO", "-windowAppearance", appearance]
        if onboardingCompleted {
            app.launchArguments += ["-onboardingCompleted", "YES"]
        }
        app.launch()
        return app
    }

    /// Opens a page from the sidebar, showing the sidebar first if the Character inspector hid it to make room. On
    /// Character, `opensInspector` shows the inspector, which hides the sidebar again where the page is too narrow.
    private func show(_ page: Page, opensInspector: Bool = true, in window: XCUIElement) {
        // Toolbar buttons use firstMatch: macOS 15 listed the sidebar toggle twice, one button inside the other, with
        // one identifier, so reading a label from the plain query failed (CI run 49910714636, 2026-12-16).
        let sidebarToggle = window.buttons["workspace.sidebarToggle"].firstMatch
        if sidebarToggle.waitForExistence(timeout: 5), sidebarToggle.label == "Show Sidebar" {
            sidebarToggle.click()
            XCTAssertTrue(sidebarToggle.wait(for: \.label, toEqual: "Hide Sidebar", timeout: 5))
        }
        let row = window.outlines.firstMatch.staticTexts[page.rawValue]
        XCTAssertTrue(row.waitForExistence(timeout: 5), "\(page.rawValue) should be in the sidebar")
        row.click()
        XCTAssertTrue(window.wait(for: \.title, toEqual: page.rawValue, timeout: 5))
        if page == .character, opensInspector {
            // CI run 49713351285 (2026-12-15) read the inspector before it drew, so wait before toggling it.
            let idlePicker = window.buttons[Self.imagePickers[0]]
            if !idlePicker.waitForExistence(timeout: 2) {
                window.buttons["workspace.inspectorToggle"].firstMatch.click()
            }
        }
        XCTAssertTrue(anchor(of: page, opensInspector: opensInspector, in: window).waitForExistence(timeout: 5),
                      "\(page.rawValue) should draw")
    }

    /// A control that shows the page has drawn.
    private func anchor(of page: Page, opensInspector: Bool, in window: XCUIElement) -> XCUIElement {
        switch page {
        case .dashboard: window.buttons["Play sample line"]
        case .character: window.buttons[opensInspector ? Self.imagePickers[0] : "Preview blink"]
        case .audio:
            window.descendants(matching: .any).matching(NSPredicate(
                format: "label == %@ OR title == %@ OR value == %@", "Use green screen", "Use green screen", "Use green screen"
            )).firstMatch
        case .microphone: window.buttons["Start listening"]
        case .twitch: window.buttons["Connect broadcaster"]
        case .apiKeys: window.buttons["Add key for OpenAI"]
        case .general: window.buttons["Reset EchoPaw…"]
        }
    }

    /// The broadcaster sign-in waiting for approval, shot with its code hidden as every new sign-in starts. Then it
    /// checks that Cancel sign-in shares the deadline's row on the trailing side, Show code, a double click on Hide
    /// code and Copy code, and cancels so the later pages are unchanged. The
    /// Debug app uses the synthetic client ID eptestclient and hands out the synthetic code TESTCODE, so this never
    /// contacts Twitch.
    private func keepTwitchSignIn(in window: XCUIElement, as name: String) {
        let connect = window.buttons["Connect broadcaster"]
        XCTAssertTrue(connect.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        connect.click()

        let code = window.descendants(matching: .any).matching(identifier: "twitch.signInCode").firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 5), "The sign-in should wait for approval")
        XCTAssertEqual(code.label, "Sign-in code")
        XCTAssertTrue(waitForValue("Hidden", of: code), "A new sign-in code starts hidden")
        let shown = window.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ OR title CONTAINS %@", "TESTCODE", "TESTCODE"))
        XCTAssertEqual(shown.count, 0, "No label or title shows the hidden code")
        keepWorkspace(window, as: name)

        // The deadline is the last row's label, with Cancel sign-in on its trailing side like every other settings
        // row, under the code row (design review round 2, C12). Before, Cancel sign-in sat alone on the leading edge.
        let deadline = window.descendants(matching: .any).matching(identifier: "twitch.approveBy").firstMatch
        let cancel = window.buttons["Cancel sign-in"]
        let copy = window.buttons["Copy code"]
        XCTAssertTrue(deadline.waitForExistence(timeout: 5), "The waiting state says when to approve by")
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(deadline.frame.minY, code.frame.maxY, "The deadline comes after the code")
        XCTAssertTrue(cancel.frame.minY < deadline.frame.maxY && cancel.frame.maxY > deadline.frame.minY,
                      "Cancel sign-in at \(cancel.frame) shares the deadline's row at \(deadline.frame)")
        XCTAssertGreaterThanOrEqual(cancel.frame.minX, deadline.frame.maxX, "Cancel sign-in follows the deadline")
        XCTAssertEqual(cancel.frame.maxX, copy.frame.maxX, accuracy: 2,
                       "Cancel sign-in lines up with Copy code on the trailing edge")

        let show = window.buttons["Show code"]
        XCTAssertTrue(show.waitForExistence(timeout: 5))
        show.click()
        XCTAssertTrue(waitForValue("T E S T C O D E", of: code), "Show code reveals the code, spelled out")
        // Show code takes Hide code's place, so the second click of a double click lands on it. The guard ignores
        // that click, and the code stays hidden.
        let hide = window.buttons["Hide code"]
        XCTAssertTrue(hide.waitForExistence(timeout: 5))
        hide.doubleClick()
        XCTAssertTrue(waitForValue("Hidden", of: code), "Hide code masks it again")
        settle()
        XCTAssertEqual(code.value as? String, "Hidden", "The second click must not show the code again")
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        copy.click()
        XCTAssertTrue(window.buttons["Copied"].waitForExistence(timeout: 5))
        XCTAssertEqual(code.value as? String, "Hidden", "Copy code keeps the code hidden")
        cancel.click()
        XCTAssertTrue(code.waitForNonExistence(timeout: 5))
        XCTAssertTrue(connect.waitForExistence(timeout: 5))
    }

    private func waitForValue(_ value: String, of element: XCUIElement) -> Bool {
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        return XCTWaiter.wait(for: [matches], timeout: 5) == .completed
    }

    /// The primary screen's visible area in XCUITest coordinates, which start at its top-left corner.
    private var visibleScreen: CGRect {
        guard let screen = NSScreen.screens.first else { return CGRect(x: 0, y: 0, width: 1024, height: 768) }
        let visible = screen.visibleFrame
        return CGRect(x: visible.minX, y: screen.frame.maxY - visible.maxY, width: visible.width, height: visible.height)
    }

    /// Puts the window where a fresh launch does: centered for the default width, just under the menu bar.
    private func moveToTop(_ window: XCUIElement) {
        let screen = visibleScreen
        let target = CGPoint(x: (screen.midX - Self.defaultWidth / 2).rounded(), y: screen.minY)
        let frame = window.frame
        guard abs(frame.minX - target.x) > 2 || abs(frame.minY - target.y) > 2 else { return }
        // Grab the empty toolbar beside the Dashboard title, as WorkspaceTests does.
        let titleBar = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 320, dy: 22))
        titleBar.click(forDuration: 0.1, thenDragTo: titleBar.withOffset(
            CGVector(dx: target.x - frame.minX, dy: target.y - frame.minY)
        ))
    }

    /// Returns the title bar and toolbar height, which the minimum frame adds to the minimum content height.
    private func shrinkToMinimum(_ window: XCUIElement) -> CGFloat {
        dragCorner(of: window, by: CGVector(dx: -700, dy: -500))
        XCTAssertEqual(window.frame.width, Self.minimumWidth, accuracy: 4)
        let chrome = window.frame.height - Self.minimumHeight
        XCTAssertTrue((0...96).contains(chrome), "The minimum frame should add only the title bar and toolbar")
        return chrome
    }

    /// SwiftUI restores the last frame at launch, so a default-size shot cannot rely on the window opening at it.
    /// 2026-12-15: the hosted macOS 26 runner screen is 1024 x 768 (run 49719650693), where AppKit fits the
    /// 940 x 710 default into a 940 x 674 frame. Grow only as far as the visible screen, as a fresh launch does.
    private func growToDefault(_ window: XCUIElement, chrome: CGFloat) {
        let height = min(Self.defaultHeight + chrome, visibleScreen.maxY - window.frame.minY)
        dragCorner(of: window, by: CGVector(dx: Self.defaultWidth - window.frame.width,
                                            dy: height - window.frame.height))
        // A size off by a few points only mislabels the shot, so note it instead of failing the tour.
        let size = window.frame.size
        if abs(size.width - Self.defaultWidth) > 4 || abs(size.height - height) > 8 {
            XCTContext.runActivity(named: "Default size is \(size.width) x \(size.height), expected \(Self.defaultWidth) x \(height)") { _ in }
        }
    }

    private func dragCorner(of window: XCUIElement, by offset: CGVector) {
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
            .withOffset(CGVector(dx: -3, dy: -3))
        corner.click(forDuration: 0.1, thenDragTo: corner.withOffset(offset))
    }

    /// The capture panel is borderless. If XCUITest does not list it, keep the screen so the tour still shows it.
    private func keepMascot(of app: XCUIApplication, as name: String) {
        let panel = app.windows.matching(NSPredicate(format: "title == %@", "EchoPaw Mascot")).firstMatch
        let image = app.images.matching(identifier: "Mascot image").firstMatch
        if panel.waitForExistence(timeout: 5) {
            keep(panel, as: name)
        } else if image.waitForExistence(timeout: 2) {
            keep(image, as: name)
        } else {
            XCTContext.runActivity(named: "The mascot panel was not in the accessibility tree, so keep the screen") { _ in
                settle()
                add(attachment(XCUIScreen.main.screenshot(), named: name))
            }
        }
    }

    /// Checks that an element draws the app accent, Blue 600 (17,120,184), and no system blue (0,122,255). The runner
    /// keeps the Multicolor accent setting, where the control accent is the app's own (design review round 2, B1).
    /// Before B1 the CI tour drew all three in system blue, and the capsules kept it through CI run 49902097891
    /// (2026-12-16). On macOS 15 a filled button is a gradient: run 49915356605 measured Play sample line within 25 of
    /// Blue 600 from top to bottom, which is why the brand radius is 40.
    private func checkAccent(of element: XCUIElement, named name: String, minimum: Int) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(name) should be on screen")
        guard element.exists else { return }
        guard let pixels = accentPixels(in: element.screenshot().image) else {
            return XCTFail("\(name) could not be read as sRGB pixels")
        }
        XCTAssertGreaterThanOrEqual(pixels.brand, minimum,
                                    "\(name) should draw Blue 600: \(pixels.brand) pixels near 17,120,184")
        XCTAssertLessThan(pixels.system, 20, "\(name) should not draw system blue: \(pixels.system) pixels near 0,122,255")
    }

    /// Counts the pixels within 40 of Blue 600 and within 24 of system blue, in sRGB. The two colors are 73 apart, so
    /// no pixel counts for both. The runner's screenshots carry the Apple Virtual profile, which converts to sRGB
    /// unchanged (checked on the run 49915356605 shots, 2026-12-16).
    private func accentPixels(in image: NSImage) -> (brand: Int, system: Int)? {
        guard let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        guard let data = context.data else { return nil }
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        func isNear(_ pixel: Int, _ red: Int, _ green: Int, _ blue: Int, within radius: Int) -> Bool {
            let dr = Int(bytes[pixel]) - red, dg = Int(bytes[pixel + 1]) - green, db = Int(bytes[pixel + 2]) - blue
            return dr * dr + dg * dg + db * db <= radius * radius
        }
        var brand = 0, system = 0
        for row in 0..<picture.height {
            for column in 0..<picture.width {
                let pixel = row * context.bytesPerRow + column * 4
                if isNear(pixel, 17, 120, 184, within: 40) { brand += 1 }
                if isNear(pixel, 0, 122, 255, within: 24) { system += 1 }
            }
        }
        return (brand, system)
    }

    private func keepWorkspace(_ window: XCUIElement, as name: String) {
        restPointer(in: window)
        keep(window, as: name)
    }

    /// Moves the pointer to the empty sidebar below the pages, so no hover state or help tag shows in a shot. While
    /// the Character inspector has hidden the sidebar, the empty toolbar middle takes its place.
    private func restPointer(in window: XCUIElement) {
        let sidebarToggle = window.buttons["workspace.sidebarToggle"].firstMatch
        if sidebarToggle.exists, sidebarToggle.label == "Show Sidebar" {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 26)).hover()
        } else {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 1)).withOffset(CGVector(dx: 60, dy: -24)).hover()
        }
    }

    private func keep(_ element: XCUIElement, as name: String) {
        settle()
        XCTAssertTrue(element.exists, "\(name) needs its window on screen")
        guard element.exists else { return }
        add(attachment(element.screenshot(), named: name))
    }

    private func attachment(_ screenshot: XCUIScreenshot, named name: String) -> XCTAttachment {
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name + nameSuffix
        attachment.lifetime = .keepAlways
        return attachment
    }

    /// Set from TEST_RUNNER_ECHOPAW_TOUR_SUFFIX, which xcodebuild passes to the test runner without its prefix. A job
    /// on another macOS version sets it so its shots never share a name with the macOS 26 tour. Lowercase letters and
    /// digits only, because the CI export keeps names that match tour-[a-z0-9-]+.
    private var nameSuffix: String {
        let suffix = ProcessInfo.processInfo.environment["ECHOPAW_TOUR_SUFFIX"] ?? ""
        guard !suffix.isEmpty else { return "" }
        guard suffix.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber) }) else {
            XCTFail("ECHOPAW_TOUR_SUFFIX must be lowercase ASCII letters and digits, not \(suffix)")
            return ""
        }
        return "-" + suffix
    }

    /// Lets window animations and late layout finish, because a wait only proves that an element exists.
    private func settle() {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Let the screen settle")], timeout: 0.5)
    }
}
