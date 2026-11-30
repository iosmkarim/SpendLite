//
//  IncomeUITests.swift
//  SpendLiteUITests
//

import XCTest

/// Income: add one from Home and log a payment; a second income needs Pro;
/// with two incomes, expenses and goal deposits ask where the money comes from.
final class IncomeUITests: XCTestCase {

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"] + extra
        app.launch()
        let sample = app.buttons["Add sample data"] // $5.40 coffee
        XCTAssertTrue(sample.waitForExistence(timeout: 5))
        sample.tap()
        return app
    }

    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
        return element
    }

    private func addIncome(_ name: String, in app: XCUIApplication) {
        let field = app.textFields["incomeSource.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Income form opens")
        field.tap()
        field.typeText(name)
        app.buttons["incomeSource.save"].tap()
    }

    private func openSettingsIncome(_ app: XCUIApplication) {
        app.tabBars.buttons["Settings"].tap()
        let row = app.buttons["settings.income"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
    }

    @MainActor
    func testAddIncomeLogPaymentAndSeeWhatsLeft() {
        let app = launch()
        scrollTo(app.buttons["home.income.add"], in: app).tap()
        addIncome("Salary", in: app)

        let card = app.buttons["income.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 10), "The income shows on Home")
        card.tap()

        app.buttons["income.log"].tap()
        let amount = app.textFields["logIncome.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        amount.typeText("5000")
        app.buttons["logIncome.save"].tap()

        // One income: the $5.40 coffee counts against it.
        let left = app.staticTexts["income.left"]
        XCTAssertTrue(left.waitForExistence(timeout: 10))
        XCTAssertTrue(left.label.contains("4,994.60"), "Left should be $4,994.60, got \(left.label)")
    }

    @MainActor
    func testSecondIncomeNeedsPro() {
        let app = launch()
        openSettingsIncome(app)
        app.buttons["income.add"].tap()
        addIncome("Salary", in: app)
        XCTAssertTrue(app.buttons["income.card"].waitForExistence(timeout: 10))

        app.buttons["income.add"].tap()
        XCTAssertTrue(app.otherElements["pro.paywall"].waitForExistence(timeout: 10), "Second income asks for Pro")
    }

    @MainActor
    func testWithTwoIncomesExpensesAndGoalsAskWhereFrom() {
        let app = launch(["-ui-testing-pro"])
        openSettingsIncome(app)
        app.buttons["income.add"].tap()
        addIncome("Salary", in: app)
        XCTAssertTrue(app.buttons["income.card"].waitForExistence(timeout: 10))
        app.buttons["income.add"].tap()
        addIncome("Freelance", in: app)
        XCTAssertTrue(app.buttons.matching(identifier: "income.card").element(boundBy: 1).waitForExistence(timeout: 10))

        // Add Expense now has "Paid From".
        app.tabBars.buttons["Home"].tap()
        app.buttons["home.quickAction.addExpense"].tap()
        XCTAssertTrue(scrollTo(app.buttons["addExpense.paidFrom"], in: app).waitForExistence(timeout: 10),
                      "Add Expense asks which income paid")
        app.buttons["Cancel"].tap()

        // Goal deposits ask too.
        scrollTo(app.buttons["home.goals.create"], in: app).tap()
        let name = app.textFields["goalEdit.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Investment")
        app.textFields["goalEdit.target"].tap()
        app.textFields["goalEdit.target"].typeText("10000")
        app.buttons["goalEdit.save"].tap()
        app.buttons["goal.card"].tap()
        app.buttons["goal.addMoney"].tap()
        XCTAssertTrue(app.buttons["money.source"].waitForExistence(timeout: 10), "Add Money asks which income")
    }
}
