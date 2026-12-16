//
//  WorkspaceTests.swift
//  EchoPaw
//
//  Created by Nathanial Henniges on 2026-11-20.
//  Copyright © 2026 MrDemonWolf, Inc. All rights reserved.
//

import AppKit
import XCTest

@MainActor
final class WorkspaceTests: XCTestCase {
    func testWorkspaceResizeLimitsAndFullScreenShortcut() throws {
        let app = makeEchoPaw()
        app.launchArguments = ["-onboardingCompleted", "YES", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        let window = app.windows["dashboard"]
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        let starter = window.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR title == %@ OR value == %@", "Blue wolf", "Blue wolf", "Blue wolf"))
            .firstMatch
        XCTAssertTrue(starter.waitForExistence(timeout: 5))
        let titleBar = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 320, dy: 22))
        let screen = try XCTUnwrap(NSScreen.main).visibleFrame
        let topLeft = window.coordinate(withNormalizedOffset: .zero)
        // Move the window to a known place only where it fits there, so its corner stays on screen for the drags
        // below. Window frames count down from the top of the screen, and the visible frame counts up from the
        // bottom. On the hosted runner's 1024 x 768 screen the 940-point window would put its corner off screen at x
        // 330, so it stays where it opened, inside the visible screen (CI run 49910714636, 2026-12-16).
        let visibleBottom = try XCTUnwrap(NSScreen.main).frame.maxY - screen.minY
        if 330 + window.frame.width + 12 <= screen.maxX, 60 + window.frame.height + 12 <= visibleBottom {
            titleBar.click(forDuration: 0.1, thenDragTo: topLeft.withOffset(
                CGVector(dx: 330 - window.frame.minX, dy: 60 - window.frame.minY)
            ))
        }

        func dragCorner(by offset: CGVector) {
            let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
                .withOffset(CGVector(dx: -3, dy: -3))
            corner.click(forDuration: 0.1, thenDragTo: corner.withOffset(offset))
        }

        dragCorner(by: CGVector(dx: -500, dy: -400))
        XCTAssertEqual(window.frame.width, 740, accuracy: 4)
        let chrome = window.frame.height - 544
        XCTAssertTrue((0...96).contains(chrome))
        let corner = CGPoint(x: window.frame.maxX, y: window.frame.maxY)
        dragCorner(by: CGVector(dx: screen.width - corner.x - 12,
                                dy: screen.height - corner.y - 12))
        XCTAssertLessThanOrEqual(window.frame.width, 1441)
        XCTAssertLessThanOrEqual(window.frame.height, 897 + chrome)
        if screen.width >= window.frame.minX + 1452 { XCTAssertEqual(window.frame.width, 1440, accuracy: 4) }
        let beforeShortcut = window.frame
        app.typeKey("f", modifierFlags: [.command, .control])
        XCTAssertTrue(window.buttons["Emergency stop"].isHittable)
        XCTAssertEqual(window.frame, beforeShortcut)
    }

    func testOfflinePreviewAndDeliberateResume() throws {
        let app = makeEchoPaw()
        // The double click on Resume below must never start listening, so a microphone request stops the app instead
        // of waiting on a permission prompt.
        app.launchEnvironment["ECHOPAW_TEST_FORBID_MIC_PERMISSION"] = "1"
        app.launchArguments = ["-useSampleCharacter", "YES", "-blinkAutomatically", "NO", "-ApplePersistenceIgnoreState", "YES", "-onboardingCompleted", "YES"]
        app.launch()
        let window = app.windows["dashboard"]
        let sidebar = window.outlines.firstMatch
        sidebar.staticTexts["Dashboard"].click()
        // The output row's name is Audio output, the visible caption, so find it by its identifier.
        let output = window.buttons["dashboard.audioOutput"]
        XCTAssertTrue(output.waitForExistence(timeout: 5))
        output.click()
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Output", timeout: 5))
        // Output offers the mascot window beside its OBS settings. Wait for a control only Output has, so the
        // Dashboard's own Show mascot window is gone before reading it. Never open the panel: on the 1024 x 768
        // runner screen it would open over this page's trailing controls.
        let greenScreen = window.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR title == %@ OR value == %@", "Use green screen", "Use green screen", "Use green screen"
        )).firstMatch
        XCTAssertTrue(greenScreen.waitForExistence(timeout: 5))
        let outputMascot = window.buttons["Show mascot window"].firstMatch
        XCTAssertTrue(outputMascot.waitForExistence(timeout: 5))
        XCTAssertTrue(outputMascot.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Output", timeout: 5))
        sidebar.staticTexts["Dashboard"].click()
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Dashboard", timeout: 5))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(window.wait(for: \.title, toEqual: "General", timeout: 5))
        sidebar.staticTexts["Dashboard"].click()
        app.menuBars.menuBarItems["Character"].click()
        XCTAssertTrue(app.menuItems["Preview Blink"].waitForExistence(timeout: 5))
        // Disabled items still exist, so Use Imported Character is listed with only the starter wolf saved.
        for title in ["Use Starter Wolf", "Use Imported Character", "Import Character Folder…",
                      "Mirror Horizontally", "Auto-Blink", "Remove Imported Character…"] {
            XCTAssertTrue(app.menuItems[title].exists, "The Character menu should offer \(title)")
        }
        app.typeKey(.escape, modifierFlags: [])
        app.menuBars.menuBarItems["Session"].click()
        XCTAssertTrue(app.menuItems["Emergency Stop"].exists)
        XCTAssertTrue(app.menuItems["Resume"].exists, "The Session menu should offer Resume, dimmed until a stop")
        // Only look: listening could ask for microphone access, which a UI test must never do.
        XCTAssertTrue(app.menuItems["Start Listening"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        app.menuBars.menuBarItems["Window"].click()
        XCTAssertTrue(app.menuItems["Use Green Screen"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        let preview = app.buttons["Play sample line"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Twitch chat and AI replies are off"].exists)
        XCTAssertFalse(app.buttons["Resume AI"].exists)
        XCTAssertTrue(sidebar.staticTexts["Connections"].exists)
        XCTAssertEqual(window.staticTexts.matching(identifier: "Connections").count, 1)
        XCTAssertFalse(app.buttons["Recent activity"].exists)
        app.buttons["Mute speech"].click()
        app.buttons["Recent activity"].click()
        XCTAssertTrue(app.staticTexts["Muted speech"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertFalse(preview.isEnabled)
        // Emergency stop stays in the toolbar, disabled while stopped, and never turns into Resume there.
        let stop = window.buttons["Emergency stop"]
        stop.click()
        let banner = window.descendants(matching: .any).matching(identifier: "session.stoppedBanner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        XCTAssertTrue(stop.wait(for: \.isEnabled, toEqual: false, timeout: 5))
        XCTAssertEqual(window.buttons.matching(NSPredicate(format: "label == %@", "Resume")).count, 1,
                       "Only the stopped banner should offer Resume")
        XCTAssertFalse(app.buttons["Unmute speech"].isEnabled)
        // Output has no banner, and its Show mascot window dims while stopped, as the Dashboard's does.
        sidebar.staticTexts["Output"].click()
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Output", timeout: 5))
        XCTAssertTrue(greenScreen.waitForExistence(timeout: 5))
        XCTAssertTrue(outputMascot.waitForExistence(timeout: 5))
        XCTAssertTrue(outputMascot.wait(for: \.isEnabled, toEqual: false, timeout: 5), "Show mascot window dims while stopped")
        sidebar.staticTexts["Character"].click()
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Character", timeout: 5))
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "Character should show the stopped banner")
        // Resume acts once on a double click. At this width the second click lands beside the still-off row's buttons
        // (headless render, 2026-12-16). The minimum size tour double-clicks Resume where Show mascot window takes its
        // place, and checks that the second click lands on it.
        let idlePicker = app.buttons["Choose idle image"]
        if !idlePicker.waitForExistence(timeout: 2) { window.buttons["workspace.inspectorToggle"].click() }
        XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
        let resume = window.buttons["Resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.doubleClick()
        XCTAssertTrue(banner.waitForNonExistence(timeout: 5))
        XCTAssertTrue(stop.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertFalse(preview.isEnabled)
        // After Resume the still-off row lists what the stop left off, each with its own button. Its buttons share
        // titles with the header and the control row, so use their identifiers.
        let stillOff = window.descendants(matching: .any).matching(identifier: "session.stillOff").firstMatch
        XCTAssertTrue(stillOff.waitForExistence(timeout: 5), "Character should list what is still off")
        for part in ["mascotWindow", "listening", "speech", "dismiss"] {
            XCTAssertTrue(window.buttons["stillOff." + part].exists, "The second click of the double click pressed \(part)")
        }
        XCTAssertFalse(window.descendants(matching: .any).matching(identifier: "stillOff.backOn.mascotWindow").firstMatch
            .exists, "The mascot window stays hidden")
        sidebar.staticTexts["Dashboard"].click()
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Dashboard", timeout: 5))
        XCTAssertTrue(stillOff.waitForExistence(timeout: 5), "Dashboard should list what is still off")
        XCTAssertTrue(window.buttons["stillOff.mascotWindow"].waitForExistence(timeout: 5))
        let startListening = window.buttons["stillOff.listening"]
        XCTAssertTrue(startListening.waitForExistence(timeout: 5))
        let unmute = window.buttons["stillOff.speech"]
        XCTAssertTrue(unmute.waitForExistence(timeout: 5))
        let listeningFrame = startListening.frame
        unmute.click()
        // Speech keeps its place as a note, so nothing in the row moves under the pointer.
        XCTAssertTrue(unmute.waitForNonExistence(timeout: 5), "Speech has no button once it is back on")
        let speechBackOn = window.descendants(matching: .any).matching(identifier: "stillOff.backOn.speech").firstMatch
        XCTAssertTrue(speechBackOn.waitForExistence(timeout: 5), "Speech keeps its place in the row")
        XCTAssertEqual(startListening.frame, listeningFrame, "The row keeps its layout")
        XCTAssertTrue(window.buttons["Mute speech"].waitForExistence(timeout: 5))
        XCTAssertTrue(stillOff.exists, "The mascot window and listening are still off")
        sidebar.staticTexts["Character"].click()
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Character", timeout: 5))
        // Character lists the same parts, then Dismiss hides the row there and on the Dashboard, turning nothing on.
        XCTAssertTrue(stillOff.waitForExistence(timeout: 5), "Character should list what is still off")
        XCTAssertTrue(window.buttons["stillOff.mascotWindow"].waitForExistence(timeout: 5))
        let dismiss = window.buttons["stillOff.dismiss"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 5))
        dismiss.click()
        XCTAssertTrue(stillOff.waitForNonExistence(timeout: 5))
        let blink = app.buttons["Preview blink"]
        XCTAssertTrue(blink.waitForExistence(timeout: 4))
        if !idlePicker.waitForExistence(timeout: 2) {
            window.buttons["workspace.inspectorToggle"].click()
        }
        for label in ["Choose idle image", "Choose talking image", "Play sample line", "Preview blink"] {
            XCTAssertTrue(app.buttons[label].isHittable, "\(label) should be reachable with the inspector open")
        }
        blink.click()
        XCTAssertFalse(app.buttons["Outfit"].exists)
        XCTAssertFalse(app.buttons["Props"].exists)
        XCTAssertTrue(app.buttons["Play sample line"].exists)
    }

    func testDashboardOpensTalkRehearsalWithMicrophoneOff() {
        let app = makeEchoPaw()
        app.launchEnvironment["ECHOPAW_TEST_FORBID_MIC_PERMISSION"] = "1"
        app.launchArguments = ["-useSampleCharacter", "YES", "-onboardingCompleted", "YES"]
        app.launch()
        openSidebarPage("Dashboard", in: app)
        let window = app.windows["dashboard"]
        XCTAssertTrue(window.buttons["Play sample line"].waitForExistence(timeout: 5))
        // Listening starts off at launch. The Dashboard offers Start listening and its state line says Off, and
        // nothing here asks for microphone access, which this launch forbids.
        XCTAssertTrue(window.buttons["Start listening"].waitForExistence(timeout: 5))
        let listening = window.descendants(matching: .any).matching(identifier: "session.state.listening").firstMatch
        XCTAssertTrue(listening.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForValue("Off", of: listening), "The state line should say the microphone is off")
        let mascot = window.descendants(matching: .any).matching(identifier: "session.state.mascotWindow").firstMatch
        XCTAssertTrue(waitForValue("Hidden", of: mascot), "The state line should say the mascot window is hidden")
        let speech = window.descendants(matching: .any).matching(identifier: "session.state.speech").firstMatch
        XCTAssertTrue(waitForValue("On", of: speech), "The state line should say speech is on")
        keepScreenshot("Dashboard rehearsal", of: window)
        window.buttons["Try Talk…"].click()
        // The Dashboard has its own Start listening, so wait for the page to change before looking for Microphone's.
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Microphone", timeout: 5))
        XCTAssertTrue(window.buttons["Start listening"].waitForExistence(timeout: 5))
        // The Talk row depends on this Mac's permissions: granted, not yet asked, or denied, which opens Settings.
        let talkTitles = ["Start Talk", "Allow microphone and speech access…", "Open Privacy & Security…"]
        let talkEntry = window.buttons
            .matching(NSPredicate(format: "label IN %@ OR title IN %@", talkTitles, talkTitles)).firstMatch
        XCTAssertTrue(talkEntry.waitForExistence(timeout: 5))
        XCTAssertFalse(window.buttons["End Talk"].exists)
        // The View menu numbers the pages in sidebar order, so Command-1 goes back to the Dashboard.
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Dashboard", timeout: 5))
        XCTAssertTrue(window.buttons["Play sample line"].waitForExistence(timeout: 5))
    }

    func testBrainProviderPersistsWithoutEnablingVoiceOrGeneration() {
        let app = makeEchoPaw()
        app.launchArguments = ["-onboardingCompleted", "YES"]
        app.launch()
        openSidebarPage("API keys", in: app)
        let soul = app.buttons["Preview starter personality"]
        soul.click()
        XCTAssertTrue(app.staticTexts["Example greeting: Hey! Saved you a spot by the mic."].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        app.popUpButtons["brain.provider"].click()
        app.menuItems["Gemini"].click()
        XCTAssertTrue(app.buttons["Add key for Google Gemini"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add key for ElevenLabs"].exists)
        XCTAssertFalse(app.buttons["Try a sample reply…"].isEnabled)
        app.terminate()
        app.launch()
        openSidebarPage("API keys", in: app)
        XCTAssertTrue(app.buttons["Add key for Google Gemini"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Try a sample reply…"].isEnabled)
        app.buttons["Add key for Google Gemini"].click()
        let field = app.secureTextFields["Paste API key"]
        field.click()
        field.typeText("ep-ui-test-google")
        app.buttons["Check and save"].click()
        let remove = app.buttons["Remove key for Google Gemini"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        keepScreenshot("Gemini Brain and ElevenLabs Voice", of: app.windows["dashboard"])
        app.buttons["Try a sample reply…"].click()
        app.windows["dashboard"].buttons["Cancel"].click()
        app.buttons["Try a sample reply…"].click()
        app.windows["dashboard"].buttons["Send sample"].click()
        let failure = app.descendants(matching: .any).matching(identifier: "brain.rehearsal.error").firstMatch
        XCTAssertTrue(failure.waitForExistence(timeout: 5))
        remove.click()
        app.windows["dashboard"].buttons["Remove key"].click()
        XCTAssertTrue(app.buttons["Add key for Google Gemini"].waitForExistence(timeout: 5))
    }

    func testAccountPreferencesAndLocalKeyLifecycle() {
        let app = makeEchoPaw()
        app.launchArguments = ["-useSampleCharacter", "YES", "-onboardingCompleted", "YES"]
        app.launch()
        openSidebarPage("API keys", in: app)
        let add = app.buttons["Add key for OpenAI"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.click()
        XCTAssertTrue(app.secureTextFields["Paste API key"].exists)
        XCTAssertFalse(app.buttons["Check and save"].isEnabled)
        let field = app.secureTextFields["Paste API key"]
        field.click()
        field.typeText("ep-test-first")
        app.buttons["Check and save"].click()
        let replace = app.buttons["Replace key for OpenAI"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        replace.click()
        field.click()
        field.typeText("ep-test-rejected")
        app.buttons["Check and save"].click()
        let checkError = app.descendants(matching: .any).matching(identifier: "key-check-error").firstMatch
        XCTAssertTrue(checkError.waitForExistence(timeout: 5))
        app.windows["dashboard"].buttons["Cancel"].click()
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        replace.click()
        XCTAssertFalse(app.buttons["Check and save"].isEnabled)
        field.click()
        field.typeText("ep-test-replacement")
        app.buttons["Check and save"].click()
        let remove = app.buttons["Remove key for OpenAI"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.click()
        app.windows["dashboard"].buttons["Remove key"].click()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        openSidebarPage("API keys", in: app)
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add key for ElevenLabs"].exists)
        // UI tests ignore the built-in client ID, so without the Twitch fixture this build has none.
        openSidebarPage("Twitch", in: app)
        XCTAssertFalse(app.buttons["Connect broadcaster"].isEnabled)
        XCTAssertFalse(app.buttons["Connect bot"].isEnabled)
        XCTAssertFalse(app.textFields["Client ID"].exists)
        XCTAssertFalse(app.links["Open Twitch developer console"].exists)
        // The reason sits under Not connected. Match it whether the row reads its texts apart or joined.
        let reason = "Twitch sign-in is not set up in this build. Use a build from GitHub to connect."
        let reasonLine = app.windows["dashboard"].descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ OR title CONTAINS %@ OR value == %@", reason, reason, reason
        )).firstMatch
        XCTAssertTrue(reasonLine.waitForExistence(timeout: 5), "Connect should say why it is off")
    }

    func testOnboardingRehearsalAndResume() {
        let app = makeEchoPaw()
        app.launchEnvironment["ECHOPAW_TEST_FORBID_MIC_PERMISSION"] = "1"
        app.launchArguments = ["-useSampleCharacter", "YES"]
        app.launch()
        let guide = app.windows["Quick Start"]
        XCTAssertTrue(guide.staticTexts["Welcome to EchoPaw"].waitForExistence(timeout: 5))
        // Static text with a name and a value, the shape the Twitch sign-in code row reads with on CI. Each step
        // name is its heading.
        let progress = guide.descendants(matching: .any).matching(identifier: "onboarding.progress").firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.label, "Setup progress")
        XCTAssertTrue(waitForValue("Step 1 of 3: Welcome to EchoPaw", of: progress))
        XCTAssertFalse(guide.buttons["Back"].exists)
        guide.buttons["Get started"].click()
        XCTAssertTrue(guide.staticTexts["Hear your character"].waitForExistence(timeout: 5))
        XCTAssertTrue(waitForValue("Step 2 of 3: Hear your character", of: progress))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(guide.staticTexts["Welcome to EchoPaw"].waitForExistence(timeout: 5))
        guide.buttons["Get started"].click()
        let play = guide.buttons["Play sample line"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.click()
        XCTAssertTrue(guide.buttons["Stop sample line"].waitForExistence(timeout: 5))
        guide.buttons["Continue"].click()
        XCTAssertTrue(guide.staticTexts["Check OBS"].waitForExistence(timeout: 5))
        XCTAssertTrue(waitForValue("Step 3 of 3: Check OBS", of: progress))
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(guide.waitForNonExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(guide.staticTexts["Check OBS"].waitForExistence(timeout: 5))
        guide.buttons["Skip OBS"].click()
        XCTAssertTrue(guide.staticTexts["Your character is ready"].waitForExistence(timeout: 5))
        XCTAssertTrue(guide.staticTexts["Sample line played"].exists)
        XCTAssertTrue(guide.staticTexts["OBS check skipped"].exists)

        // Practice the stop runs the real Emergency stop and shows the real banner, still with no microphone prompt.
        let tryStop = guide.buttons["Try Emergency stop"]
        XCTAssertTrue(tryStop.waitForExistence(timeout: 5))
        tryStop.click()
        let banner = guide.descendants(matching: .any).matching(identifier: "session.stoppedBanner").firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "Practice the stop should show the stopped banner")
        XCTAssertTrue(tryStop.wait(for: \.isEnabled, toEqual: false, timeout: 5), "The stop stays, disabled")
        let resume = guide.buttons["Resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        // A double click on Resume resumes once and leaves speech muted. Unmute speech takes the banner's place at its
        // leading edge, away from Resume, so the second click lands on the line below it (headless render, 2026-12-16).
        resume.doubleClick()
        XCTAssertTrue(banner.waitForNonExistence(timeout: 5))
        XCTAssertTrue(tryStop.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        // Resume keeps speech muted, so the finish screen offers the fix and nothing unmutes by itself.
        let unmute = guide.buttons["Unmute speech"]
        XCTAssertTrue(unmute.waitForExistence(timeout: 5), "The double click must not unmute")
        unmute.click()
        XCTAssertTrue(unmute.waitForNonExistence(timeout: 5))
        XCTAssertFalse(guide.waitForNonExistence(timeout: 2))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(guide.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.windows["dashboard"].title, "Dashboard")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.windows["dashboard"].buttons["Play sample line"].waitForExistence(timeout: 5))
        XCTAssertFalse(guide.exists)
    }

    func testSkippedOnboardingCanBeReopened() {
        let app = makeEchoPaw()
        app.launchEnvironment["ECHOPAW_TEST_FORBID_MIC_PERMISSION"] = "1"
        app.launchArguments = ["-useSampleCharacter", "YES"]
        app.launch()
        let guide = app.windows["Quick Start"]
        XCTAssertTrue(guide.buttons["Skip setup"].waitForExistence(timeout: 5))
        guide.buttons["Skip setup"].click()
        XCTAssertTrue(guide.staticTexts["Setup skipped"].waitForExistence(timeout: 5))
        XCTAssertTrue(guide.staticTexts["Sample line skipped"].exists)
        XCTAssertTrue(guide.staticTexts["OBS check skipped"].exists)
        // A link-styled button, so look it up by name whatever role it reports.
        let ownArt = guide.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR title == %@", "Use your own art", "Use your own art"))
            .firstMatch
        XCTAssertTrue(ownArt.waitForExistence(timeout: 5))
        ownArt.click()
        XCTAssertTrue(guide.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.windows["dashboard"].wait(for: \.title, toEqual: "Character", timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.windows["dashboard"].buttons["Play sample line"].waitForExistence(timeout: 5))
        XCTAssertFalse(guide.exists)
        let help = app.menuBars.menuBarItems["Help"]
        help.click()
        let quickStart = help.menuItems["Quick Start"]
        XCTAssertTrue(quickStart.waitForExistence(timeout: 5))
        // The links open a browser, so only check that they are there.
        for title in ["EchoPaw Help", "Privacy Policy", "Report an Issue"] {
            XCTAssertTrue(help.menuItems[title].exists, "Help should offer \(title)")
        }
        quickStart.click()
        XCTAssertTrue(guide.staticTexts["Welcome to EchoPaw"].waitForExistence(timeout: 5))
        guide.buttons["Get started"].click()
        guide.buttons["Continue"].click()
        // Return chooses the default button, which on the last step confirms the OBS check.
        XCTAssertTrue(guide.buttons["I saw and heard my character"].waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(guide.staticTexts["Picture and sound confirmed in OBS"].waitForExistence(timeout: 5))
        let openDashboard = guide.buttons["Open Dashboard"]
        XCTAssertTrue(openDashboard.waitForExistence(timeout: 5))
        openDashboard.click()
        XCTAssertTrue(guide.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.windows["dashboard"].title, "Dashboard")
    }

    func testCompactCharacterWorkspace() throws {
        let fixtureFolder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: fixtureFolder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: fixtureFolder) }
        let filename = String(repeating: "long-idle-pose-", count: 10) + "final.png"
        let fixture = fixtureFolder.appending(path: filename)
        let sample = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "EchoPaw/Resources/SampleCharacter/idle.png")
        try FileManager.default.copyItem(at: sample, to: fixture)

        for appearance in ["light", "dark"] {
            let app = makeEchoPaw()
            // 2026-12-15: XCUITest could not see the open panel on the hosted macOS 26 runner
            // (run 49707422970), so a debug-only hook picks the fixture through the panel's completion.
            app.launchEnvironment["ECHOPAW_TEST_CHOOSE_PNG"] = fixture.path
            app.launchArguments = [
                "-ApplePersistenceIgnoreState", "YES", "-onboardingCompleted", "YES",
                "-useSampleCharacter", "YES", "-windowAppearance", appearance
            ]
            app.launch()
            defer { app.terminate() }

            let window = app.windows["dashboard"]
            let character = window.outlines.firstMatch.staticTexts["Character"]
            XCTAssertTrue(character.waitForExistence(timeout: 5))
            // Each new app forgets the window frame the last one saved, so the dark launch no longer opens at the
            // light run's minimum width (CI run 49902097891, 2026-12-16).
            XCTAssertEqual(window.frame.width, 940, accuracy: 4, "The \(appearance) launch opens at the default width")
            character.click()

            let idlePicker = window.buttons["Choose idle image"]
            let inspector = window.buttons["workspace.inspectorToggle"]
            let sidebarToggle = window.buttons["workspace.sidebarToggle"]
            // Give the Character page time to draw before reading the inspector state.
            if !idlePicker.waitForExistence(timeout: 2) {
                inspector.click()
            }
            XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))

            let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
                .withOffset(CGVector(dx: -3, dy: -3))
            corner.click(forDuration: 0.1, thenDragTo: corner.withOffset(CGVector(dx: -350, dy: -400)))
            XCTAssertEqual(window.frame.width, 740, accuracy: 4)
            XCTAssertGreaterThanOrEqual(window.frame.height, 544)
            XCTAssertLessThanOrEqual(window.frame.height, 544 + 96)

            // Beside the sidebar the minimum window has no room for the inspector, so it collapses by itself and the
            // stage keeps its controls.
            XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5), "The inspector collapses in \(appearance)")
            XCTAssertTrue(inspector.wait(for: \.label, toEqual: "Show Inspector", timeout: 5))
            for title in ["Play sample line", "Preview blink"] {
                let control = window.buttons[title]
                XCTAssertTrue(control.isHittable, "\(title) beside the sidebar in \(appearance) appearance")
                XCTAssertTrue(window.frame.contains(control.frame), "\(title) should fit inside the window")
            }
            // Show Inspector hides the sidebar to make room, without resizing the window.
            inspector.click()
            XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
            XCTAssertTrue(sidebarToggle.wait(for: \.label, toEqual: "Show Sidebar", timeout: 5))
            XCTAssertEqual(window.frame.width, 740, accuracy: 4)

            for title in ["Choose idle image", "Choose talking image", "Choose idle blink image",
                          "Choose talking blink image", "Play sample line", "Preview blink"] {
                let control = window.buttons[title]
                XCTAssertTrue(control.isHittable, "\(title) at minimum size in \(appearance) appearance")
                XCTAssertTrue(window.frame.contains(control.frame), "\(title) should fit inside the window")
            }
            app.typeKey("i", modifierFlags: [.command, .control])
            XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5))
            app.typeKey("i", modifierFlags: [.command, .control])
            XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))

            idlePicker.click()
            let picked = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", filename),
                                                   object: idlePicker)
            XCTAssertEqual(XCTWaiter.wait(for: [picked], timeout: 5), .completed)
            XCTAssertEqual(idlePicker.value as? String, filename)
            app.typeKey("i", modifierFlags: [.command, .control])
            XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5))
            app.typeKey("i", modifierFlags: [.command, .control])
            XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
            XCTAssertEqual(idlePicker.value as? String, filename)
            XCTAssertEqual(window.frame.width, 740, accuracy: 4)
            keepScreenshot("Pending long filename " + appearance, of: window)
            XCTAssertTrue(window.buttons["Choose talking image"].isHittable)
            XCTAssertFalse(window.buttons["Apply images"].isEnabled)
            XCTAssertTrue(window.staticTexts["character.applyReason"].exists)
            window.buttons["Cancel"].click()
            // The Apply row fades out over 150 ms where Reduce Motion is off (design review round 2, B9), so wait.
            XCTAssertTrue(window.buttons["Apply images"].waitForNonExistence(timeout: 5))
            XCTAssertNotEqual(idlePicker.value as? String, filename)
            keepScreenshot("Character inspector " + appearance, of: window)

            // A blink image alone cannot apply while the starter wolf shows, and the reason stays visible.
            let blinkPicker = window.buttons["Choose idle blink image"]
            blinkPicker.click()
            let pickedBlink = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", filename),
                                                        object: blinkPicker)
            XCTAssertEqual(XCTWaiter.wait(for: [pickedBlink], timeout: 5), .completed)
            XCTAssertFalse(window.buttons["Apply images"].isEnabled)
            XCTAssertTrue(window.staticTexts["character.applyReason"].exists)
            for title in ["Choose idle image", "Choose talking image", "Choose talking blink image"] {
                window.buttons[title].click()
            }
            XCTAssertTrue(window.buttons["Apply images"].isEnabled)
            XCTAssertTrue(window.buttons["Apply images"].isHittable)
            keepScreenshot("Four pending images " + appearance, of: window)
            window.buttons["Cancel"].click()
            XCTAssertNotEqual(blinkPicker.value as? String, filename)

            openSidebarPage("Dashboard", in: app)
            for title in ["Play sample line", "Mute speech", "Start listening", "Show mascot window", "Emergency stop"] {
                let control = window.buttons[title]
                // The detail column swaps pages after the click, so wait instead of reading one snapshot. Run
                // 49784165689 (2026-12-16) read Play sample line as not hittable mid-swap in light only.
                XCTAssertTrue(control.wait(for: \.isHittable, toEqual: true, timeout: 5),
                              "\(title) at minimum size in \(appearance) appearance")
                XCTAssertTrue(window.frame.contains(control.frame), "\(title) should fit inside the window")
            }

            keepScreenshot("Dashboard " + appearance, of: window)
            openSidebarPage("Twitch", in: app)
            XCTAssertTrue(window.buttons["Connect broadcaster"].isHittable)
            XCTAssertTrue(window.buttons["Connect bot"].isHittable)
        }
    }

    func testSidebarTogglePreservesSelectionAndControls() {
        let app = makeEchoPaw()
        app.launchArguments = ["-useSampleCharacter", "YES", "-onboardingCompleted", "YES", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        let window = app.windows["dashboard"]
        let toggle = window.buttons["workspace.sidebarToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.label, "Hide Sidebar")
        // Emergency stop keeps one place in the toolbar on every page, so a streamer who reaches for it by habit on
        // Character never toggles the inspector instead.
        let stop = window.buttons["Emergency stop"]
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Dashboard", timeout: 5))
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        let dashboardStop = stop.frame
        openSidebarPage("Character", in: app)
        let row = window.outlines.firstMatch.staticTexts["Character"]
        let preview = window.buttons["Play sample line"]
        let inspector = window.buttons["workspace.inspectorToggle"]
        let idlePicker = window.buttons["Choose idle image"]
        // CI run 49713351285 read the inspector before it drew, then hid it by clicking.
        if !idlePicker.waitForExistence(timeout: 2) { inspector.click() }
        XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
        XCTAssertTrue(inspector.wait(for: \.label, toEqual: "Hide Inspector", timeout: 5))
        XCTAssertTrue(stop.wait(for: \.frame, toEqual: dashboardStop, timeout: 5),
                      "Emergency stop on Character is at \(stop.frame), on Dashboard at \(dashboardStop)")
        XCTAssertLessThan(inspector.frame.maxX, stop.frame.minX, "The inspector toggle sits before Emergency stop")

        // The View menu runs the same pane toggles as the toolbar.
        app.menuBars.menuBarItems["View"].click()
        XCTAssertTrue(app.menuItems["Hide Sidebar"].waitForExistence(timeout: 5))
        let hideInspector = app.menuItems["Hide Inspector"]
        XCTAssertTrue(hideInspector.waitForExistence(timeout: 5))
        hideInspector.click()
        XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5))
        XCTAssertTrue(inspector.wait(for: \.label, toEqual: "Show Inspector", timeout: 5))
        inspector.click()
        XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
        XCTAssertTrue(inspector.wait(for: \.label, toEqual: "Hide Inspector", timeout: 5))
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
            .withOffset(CGVector(dx: -3, dy: -3))
        corner.click(forDuration: 0.1, thenDragTo: corner.withOffset(CGVector(dx: -350, dy: -400)))
        XCTAssertEqual(window.frame.width, 740, accuracy: 4)
        // Beside the sidebar the minimum window has no room for the inspector, so it collapses by itself.
        XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5))
        XCTAssertTrue(inspector.wait(for: \.label, toEqual: "Show Inspector", timeout: 5))
        keepScreenshot("Character with sidebar, inspector collapsed", of: window)

        for _ in 0..<3 {
            // Hiding the sidebar makes room, so the inspector comes back.
            toggle.click()
            XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Show Sidebar", timeout: 5))
            XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
            XCTAssertTrue(inspector.wait(for: \.label, toEqual: "Hide Inspector", timeout: 5))
            XCTAssertFalse(row.isHittable)
            XCTAssertEqual(window.title, "Character")
            XCTAssertTrue(toggle.isHittable)
            XCTAssertTrue(preview.isHittable)
            XCTAssertTrue(inspector.isHittable)
            XCTAssertTrue(idlePicker.isHittable)
            XCTAssertEqual(window.frame.width, 740, accuracy: 4)
            // Showing the sidebar again collapses the inspector by the same rule.
            toggle.click()
            XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Hide Sidebar", timeout: 5))
            XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5))
            XCTAssertTrue(inspector.wait(for: \.label, toEqual: "Show Inspector", timeout: 5))
            XCTAssertTrue(row.isHittable)
            XCTAssertTrue(preview.isHittable)
            XCTAssertEqual(window.title, "Character")
            XCTAssertEqual(window.frame.width, 740, accuracy: 4)
        }
        // The View menu still reaches the collapsed inspector, and showing it hides the sidebar to make room.
        app.menuBars.menuBarItems["View"].click()
        let showInspector = app.menuItems["Show Inspector"]
        XCTAssertTrue(showInspector.waitForExistence(timeout: 5))
        showInspector.click()
        XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
        XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Show Sidebar", timeout: 5))
        XCTAssertFalse(row.isHittable)
        XCTAssertEqual(window.frame.width, 740, accuracy: 4)
        app.typeKey("i", modifierFlags: [.command, .control])
        XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5))
        XCTAssertTrue(inspector.wait(for: \.label, toEqual: "Show Inspector", timeout: 5))
        XCTAssertEqual(window.frame.width, 740, accuracy: 4)
        keepScreenshot("Character with both sidebars hidden", of: window)
        app.typeKey("i", modifierFlags: [.command, .control])
        XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
        app.typeKey("s", modifierFlags: [.command, .control])
        XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Hide Sidebar", timeout: 5))
        XCTAssertTrue(row.isHittable)
        XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5))
        let characterStop = stop.frame
        openSidebarPage("Twitch", in: app)
        XCTAssertTrue(window.buttons["Connect broadcaster"].isHittable)
        XCTAssertTrue(stop.wait(for: \.frame, toEqual: characterStop, timeout: 5),
                      "Emergency stop on Twitch is at \(stop.frame), on Character at \(characterStop)")
    }

    func testUnreadableSavedCharacterStaysVisible() {
        let app = makeEchoPaw()
        // This runner's sandbox cannot reach the app's storage, so the Debug app writes the bad file itself.
        app.launchEnvironment["ECHOPAW_TEST_UNREADABLE_CHARACTER"] = "1"
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES", "-onboardingCompleted", "YES"]
        app.launch()
        defer { app.terminate() }

        let window = app.windows["dashboard"]
        let notice = window.descendants(matching: .any).matching(identifier: "dashboard.characterError").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        // In CI run 49719650693 (2026-12-15) the notice existed while it was laid out above the screen, so check
        // that each message sits inside the window, not only that it exists.
        XCTAssertTrue(window.frame.contains(notice.frame), "The saved character notice should fit inside the window")
        window.buttons["Open Character"].click()
        XCTAssertTrue(window.wait(for: \.title, toEqual: "Character", timeout: 5))

        let idlePicker = window.buttons["Choose idle image"]
        if !idlePicker.waitForExistence(timeout: 2) { window.buttons["workspace.inspectorToggle"].click() }
        XCTAssertTrue(idlePicker.waitForExistence(timeout: 5))
        let error = window.descendants(matching: .any).matching(identifier: "character.error").firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(window.frame.contains(error.frame), "The Character error should fit inside the window")
        // The error belongs in the Character header, so hiding the inspector must not hide it.
        app.typeKey("i", modifierFlags: [.command, .control])
        XCTAssertTrue(idlePicker.waitForNonExistence(timeout: 5))
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(window.frame.contains(error.frame), "The Character error should fit with the inspector hidden")
    }

    private func waitForValue(_ value: String, of element: XCUIElement) -> Bool {
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        return XCTWaiter.wait(for: [matches], timeout: 5) == .completed
    }

    private func keepScreenshot(_ name: String, of window: XCUIElement) {
        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testResetClearsPreferencesAndReopensOnboarding() {
        let app = makeEchoPaw()
        app.launchArguments = ["-useSampleCharacter", "YES"]
        app.launch()
        let guide = app.windows["Quick Start"]
        XCTAssertTrue(guide.buttons["Skip setup"].waitForExistence(timeout: 5))
        guide.buttons["Skip setup"].click()
        guide.buttons["Open Dashboard"].click()
        openSidebarPage("API keys", in: app)
        app.buttons["Add key for OpenAI"].click()
        app.secureTextFields["Paste API key"].typeText("ep-test-reset-fixture")
        app.buttons["Check and save"].click()
        XCTAssertTrue(app.buttons["Replace key for OpenAI"].waitForExistence(timeout: 5))

        openSidebarPage("General", in: app)
        app.buttons["Reset EchoPaw…"].click()
        let confirm = app.buttons["Reset and quit"]
        XCTAssertFalse(confirm.isEnabled)
        app.textFields["reset.confirmation"].typeText("RESET")
        XCTAssertTrue(confirm.isEnabled)
        confirm.click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))

        app.launch()
        XCTAssertTrue(guide.staticTexts["Welcome to EchoPaw"].waitForExistence(timeout: 5))
        guide.buttons["Skip setup"].click()
        guide.buttons["Open Dashboard"].click()
        openSidebarPage("API keys", in: app)
        XCTAssertTrue(app.buttons["Add key for OpenAI"].waitForExistence(timeout: 5))
    }

    /// Opens a page from the sidebar, showing the sidebar first if the Character inspector hid it to make room.
    private func openSidebarPage(_ title: String, in app: XCUIApplication) {
        let window = app.windows["dashboard"]
        let toggle = window.buttons["workspace.sidebarToggle"]
        if toggle.waitForExistence(timeout: 5), toggle.label == "Show Sidebar" {
            toggle.click()
            XCTAssertTrue(toggle.wait(for: \.label, toEqual: "Hide Sidebar", timeout: 5))
        }
        let row = window.outlines.firstMatch.staticTexts[title]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.click()
    }
}
