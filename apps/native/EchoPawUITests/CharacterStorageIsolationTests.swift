import XCTest

@MainActor
final class CharacterStorageIsolationTests: XCTestCase {
    func testEachLaunchSuiteReadsOnlyItsOwnCharacter() throws {
        let suiteID = UUID().uuidString
        let storage = FileManager.default.temporaryDirectory
            .appending(path: "com.mrdemonwolf.echopaw.tests." + suiteID, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: storage) }

        let sample = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "EchoPaw/Resources/SampleCharacter")
        let pack: [String: Any] = [
            "name": "Suite rehearsal wolf",
            "idle": try Data(contentsOf: sample.appending(path: "idle.png")),
            "talking": try Data(contentsOf: sample.appending(path: "talking.png"))
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: pack, format: .binary, options: 0)
        try data.write(to: storage.appending(path: "character.plist"), options: .atomic)

        let app = XCUIApplication()
        app.launchArguments = ["-onboardingCompleted", "YES", "-useSampleCharacter", "NO",
                               "-ApplePersistenceIgnoreState", "YES"]
        for (id, character) in [(suiteID, "Suite rehearsal wolf"), (UUID().uuidString, "Blue wolf")] {
            app.launchEnvironment["ECHOPAW_CONNECTION_TEST_ID"] = id
            app.launch()
            let heading = app.windows["dashboard"].descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@ OR title == %@ OR value == %@", character, character, character))
                .firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 5), "Expected the character from this test suite.")
            app.terminate()
        }
    }
}
