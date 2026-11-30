//
//  UITestHelpers.swift
//  SpendLiteUITests
//

import XCTest

// MARK: - Waiting (CI machines are slower than a dev Mac)

extension XCUIElement {
    /// Waits until `predicate` (e.g. "label == '$42.50'", "exists == false") holds.
    @discardableResult
    func wait(until predicate: String, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: self)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Scrolls `app` until this element is on screen (lists only create rows near the screen).
    @discardableResult
    func scrolledIntoView(in app: XCUIApplication, maxSwipes: Int = 8) -> XCUIElement {
        for _ in 0..<maxSwipes where !(exists && isHittable) { app.swipeUp() }
        return self
    }
}

extension XCUIApplication {
    /// Closes the keyboard with the "Done" button above it.
    func dismissKeyboard() {
        let done = buttons["keyboard.done"]
        if done.waitForExistence(timeout: 2) { done.tap() }
    }
}
