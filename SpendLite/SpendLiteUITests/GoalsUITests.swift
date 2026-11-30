//
//  GoalsUITests.swift
//  SpendLiteUITests
//

import XCTest

/// Savings goals from Home: create one, add money (it counts against the budget),
/// and the second goal needs Pro.
final class GoalsUITests: XCTestCase {

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"] + extra
        app.launch()
        // Home shows goals once there's some activity.
        let sample = app.buttons["Add sample data"]
        XCTAssertTrue(sample.waitForExistence(timeout: 5))
        sample.tap()
        return app
    }

    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
        return element
    }

    private func createGoal(_ name: String, target: String, in app: XCUIApplication) {
        let nameField = app.textFields["goalEdit.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 10), "Goal form opens")
        nameField.tap()
        nameField.typeText(name)
        app.textFields["goalEdit.target"].tap()
        app.textFields["goalEdit.target"].typeText(target)
        app.buttons["goalEdit.save"].tap()
    }

    @MainActor
    func testCreateGoalAddMoneyAndItCountsAgainstTheBudget() {
        let app = launch()
        scrollTo(app.buttons["home.goals.create"], in: app).tap()
        createGoal("Vacation", target: "1000", in: app)

        let card = app.buttons["goal.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 10), "The new goal shows on Home")
        XCTAssertTrue(card.label.contains("Vacation"))
        card.tap()

        app.buttons["goal.addMoney"].tap()
        let amount = app.textFields["money.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        amount.typeText("200")
        app.buttons["money.save"].tap()

        let saved = app.staticTexts["goal.saved"]
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        XCTAssertTrue(saved.label.contains("200"), "Detail shows $200 saved, got \(saved.label)")
        XCTAssertTrue(app.buttons["goal.takeOut"].isEnabled)

        // Back on Home, the budget card shows the money set aside.
        app.navigationBars.buttons.firstMatch.tap()
        app.swipeDown()
        let budgetSaved = app.otherElements["home.budget.saved"].exists
            ? app.otherElements["home.budget.saved"] : app.staticTexts["Saved to goals"]
        XCTAssertTrue(budgetSaved.waitForExistence(timeout: 10), "Budget card shows saved money")
    }

    @MainActor
    func testFreeUsersGetOneGoalThenPro() {
        let app = launch()
        scrollTo(app.buttons["home.goals.create"], in: app).tap()
        createGoal("Laptop", target: "1500", in: app)

        let seeAll = scrollTo(app.buttons["home.goals.seeAll"], in: app)
        XCTAssertTrue(seeAll.waitForExistence(timeout: 10))
        seeAll.tap()
        app.buttons["goals.add"].tap()
        XCTAssertTrue(app.otherElements["pro.paywall"].waitForExistence(timeout: 10), "Second goal asks for Pro")
    }

    @MainActor
    func testProUsersCanAddMoreGoals() {
        let app = launch(["-ui-testing-pro"])
        scrollTo(app.buttons["home.goals.create"], in: app).tap()
        createGoal("Laptop", target: "1500", in: app)

        scrollTo(app.buttons["home.goals.seeAll"], in: app).tap()
        app.buttons["goals.add"].tap()
        createGoal("Car", target: "8000", in: app)
        XCTAssertTrue(app.buttons.matching(identifier: "goal.card").element(boundBy: 1).waitForExistence(timeout: 10))
    }
}
