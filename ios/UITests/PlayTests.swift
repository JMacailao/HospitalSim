import XCTest

/// Starts a new hospital like a player would and keeps pictures of each step.
final class PlayTests: XCTestCase {
    private let app = XCUIApplication()

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func press(_ label: String) {
        let button = app.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", label)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 60), label + " is missing")
        button.tap()
    }

    func testNewPlayerReachesTheHospitalAndReturns() {
        continueAfterFailure = false
        app.launch()
        press("START")
        picture("1 language")
        for _ in 0..<4 { press("Next") }
        picture("2 gift")
        press("Open my hospital")
        sleep(4)
        picture("3 hospital")

        // Leave, close and open again: the hospital must still be there
        XCUIDevice.shared.press(.home)
        sleep(3)
        app.terminate()
        app.launch()
        press("START")
        sleep(3)
        XCTAssertFalse(app.webViews.buttons["Next"].exists, "The saved hospital was lost")
        picture("4 returned")
    }
}
