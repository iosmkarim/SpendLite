//
//  DeveloperUITests.swift
//  SpendLiteUITests
//

import XCTest

/// Settings → Developer (debug builds): unlock Pro for testing, load demo data.
final class DeveloperUITests: XCTestCase {

    private func openDeveloper() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let row = app.buttons["settings.developer"]
        for _ in 0..<8 where !(row.exists && row.isHittable) { app.swipeUp() }
        row.tap()
        return app
    }

    @MainActor
    func testUnlockProForTesting() {
        let app = openDeveloper()
        let toggle = app.switches["developer.forcePro"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.switches.firstMatch.tap()
        let state = app.descendants(matching: .any)["developer.proState"]
        XCTAssertTrue(state.waitForExistence(timeout: 10))
        let unlocked = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Unlocked'"), object: state)
        XCTAssertEqual(XCTWaiter().wait(for: [unlocked], timeout: 10), .completed, "Got: \(state.label)")

        app.navigationBars.buttons.firstMatch.tap()
        for _ in 0..<8 { app.swipeDown() }
        XCTAssertFalse(app.buttons["settings.restore"].exists, "Settings treats the app as Pro")
    }

    @MainActor
    func testLoadDemoData() {
        let app = openDeveloper()
        app.buttons["developer.loadDemo"].tap()
        XCTAssertTrue(app.alerts["Demo data loaded"].waitForExistence(timeout: 10))
        app.alerts.buttons["OK"].tap()

        app.tabBars.buttons["Home"].tap()
        let goal = app.buttons["goal.card"]
        for _ in 0..<4 where !goal.exists { app.swipeUp() }
        XCTAssertTrue(goal.waitForExistence(timeout: 10), "Demo goals show on Home")
        XCTAssertTrue(app.buttons["income.card"].exists, "Demo incomes show on Home")
    }
}
