import XCTest

/// Real touches on the system's tab bar and top buttons, in a simulator. tools/sim_touchtest.sh runs this and films it.
final class TouchTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = true }

    private func start(_ screen: String, _ theme: String) {
        app.launchArguments = ["-demoScreen", screen, "-demoTheme", theme]
        app.launch()
        XCTAssert(app.tabBars.firstMatch.waitForExistence(timeout: 30), "no system tab bar")
    }

    /// Keeps a picture for looking at afterwards.
    private func look(_ name: String) {
        let folder = ProcessInfo.processInfo.environment["PICTURES"] ?? NSTemporaryDirectory()
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("touch-\(name).png"))
    }

    private func point(_ x: Double) -> XCUICoordinate {
        app.tabBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
    }

    private var onProgress: XCUIElement { app.staticTexts["Mood and Daily Reflection"] }
    private var onLists: XCUIElement { app.buttons["New list"] }

    func testTabs() {
        for theme in ["light", "dark"] {
            start("day", theme)
            if theme == "light" { print("BAR", app.tabBars.firstMatch.debugDescription) }
            for name in ["To-do lists", "Focus", "Progress", "Plan"] {
                let button = app.tabBars.buttons[name]
                XCTAssert(button.exists, "VoiceOver can't find \(name)")
                button.tap()
                sleep(1)
                look("\(theme)-tap-\(name.prefix(4))")
            }
            // Hold the tab you're on and drag along the bar, the way you'd push the glass around.
            app.tabBars.buttons["To-do lists"].tap()
            XCTAssert(onLists.waitForExistence(timeout: 5))
            sleep(1)
            let from = app.tabBars.buttons["To-do lists"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let to = app.tabBars.buttons["Progress"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.5, thenDragTo: to, withVelocity: 120, thenHoldForDuration: 1)
            XCTAssert(onProgress.waitForExistence(timeout: 5), "dragging along the bar didn't change the tab")
            sleep(1)
            look("\(theme)-dragged")
        }
    }

    func testBrainDumpButton() {
        start("lists", "light")
        app.tabBars.buttons["Brain dump"].tap()
        sleep(2)
        look("brain-dump")
        XCTAssertFalse(app.tabBars.firstMatch.isHittable, "the brain dump didn't open")
        app.terminate()
    }

    func testSettingsIsAPage() {
        start("progress", "light")
        app.buttons["Settings"].tap()
        XCTAssert(app.staticTexts["Settings"].waitForExistence(timeout: 5))
        sleep(1)
        look("settings")
        XCTAssert(app.tabBars.firstMatch.isHittable, "the tab bar should stay")
        app.buttons["Dark"].tap()
        sleep(2)
        look("settings-to-dark")
        app.buttons["Lexend"].tap()
        sleep(2)
        look("settings-lexend")
        XCTAssert(app.staticTexts["Settings"].exists, "another font closed Settings")
        app.buttons["Light"].tap()
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        XCTAssert(onProgress.exists, "back didn't go back")

        // A widget's link, while Settings covers another tab.
        app.buttons["Settings"].tap()
        sleep(1)
        app.open(URL(string: "orbitplanner://add")!)
        sleep(3)
        look("link-add")
        XCTAssert(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the add bar didn't open from the link")
    }

    func testTopButtons() {
        start("day", "light")
        app.buttons["More"].tap()
        sleep(1)
        look("menu")
        app.buttons["Daily reflection"].tap()
        sleep(1)
        look("menu-picked")
        XCTAssert(app.staticTexts["How are you, really?"].waitForExistence(timeout: 5))
    }

    /// Ticking a task: it waits a moment, then moves down to Done. Unticking it there brings it back.
    func testDone() {
        start("day", "light")
        let rent = app.staticTexts["Pay rent"]
        XCTAssert(rent.waitForExistence(timeout: 10))
        let before = rent.frame
        func tick() {
            app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.windows.firstMatch.frame.width - 44, dy: rent.frame.midY)).tap()
        }
        tick()
        look("done-ticked")
        let done = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'DONE (5)'")).firstMatch
        XCTAssert(done.waitForExistence(timeout: 8), "no Done section with five tasks")
        sleep(1)
        look("done-moved")
        XCTAssert(rent.frame.minY > before.minY + 200, "the task didn't move down")
        for _ in 0..<4 where !(rent.isHittable && rent.frame.maxY < app.tabBars.firstMatch.frame.minY - 10) { app.swipeUp(velocity: .slow) }
        sleep(1)
        look("done-section")
        tick()
        sleep(2)
        XCTAssert(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'DONE (4)'")).firstMatch.waitForExistence(timeout: 5), "unticking didn't bring it back")
        look("done-back")
    }
}
