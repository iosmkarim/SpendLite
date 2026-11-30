//
//  DebtUITests.swift
//  SpendLiteUITests
//

import XCTest

/// Debts from Settings: add a card, pay some back; spending can be paid with it;
/// a second debt needs Pro.
final class DebtUITests: XCTestCase {

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"] + extra
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let row = app.buttons["settings.debts"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        return app
    }

    private func addDebt(_ name: String, owed: String, in app: XCUIApplication) {
        app.buttons["debts.add"].tap()
        let field = app.textFields["debt.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(name)
        app.textFields["debt.startingBalance"].tap()
        app.textFields["debt.startingBalance"].typeText(owed)
        app.buttons["debt.save"].tap()
    }

    @MainActor
    func testAddACardPayBackAndSpendWithIt() {
        let app = launch()
        addDebt("Credit card", owed: "500", in: app)
        let card = app.buttons["debt.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()

        app.buttons["debt.payBack"].tap()
        let amount = app.textFields["payBack.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        amount.typeText("200")
        app.buttons["payBack.save"].tap()
        let owed = app.staticTexts["debt.owed"]
        XCTAssertTrue(owed.waitForExistence(timeout: 10))
        XCTAssertTrue(owed.label.contains("300"), "Owed should drop to $300, got \(owed.label)")

        // Add Expense now offers the card as "Paid From".
        app.tabBars.buttons["Transactions"].tap()
        app.buttons["transactions.add"].tap()
        XCTAssertTrue(app.textFields["Enter amount"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !app.buttons["addExpense.paidFrom"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["addExpense.paidFrom"].exists, "Paid From appears once there's a debt")
    }

    @MainActor
    func testSecondDebtNeedsPro() {
        let app = launch()
        addDebt("Credit card", owed: "500", in: app)
        XCTAssertTrue(app.buttons["debt.card"].waitForExistence(timeout: 10))
        app.buttons["debts.add"].tap()
        XCTAssertTrue(app.otherElements["pro.paywall"].waitForExistence(timeout: 10))
    }
}
