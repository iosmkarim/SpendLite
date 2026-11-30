//
//  DebtTests.swift
//  SpendLiteTests
//

import Testing
import Foundation
import CoreData
@testable import SpendLite

/// Debts: spending with a card counts in the budget (not against an income), paying it back
/// lowers the debt and the paying income (not the budget), storage and limits.
@MainActor
struct DebtTests {

    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    private let salary = IncomeSource(name: "Salary", createdAt: Date(timeIntervalSince1970: 1_780_000_000))
    private let card = Debt(name: "Credit card", startingBalance: 400, createdAt: Date(timeIntervalSince1970: 1_780_000_000))

    private func spend(_ amount: Double, _ day: Date, from source: UUID?) -> ExpenseItem {
        ExpenseItem(id: UUID(), date: day, title: "x", amount: amount, category: "Food", sourceID: source)
    }

    @Test func balanceIsStartingPlusSpendingMinusRepayments() {
        let expenses = [spend(150, date(2026, 11, 3), from: card.id), spend(50, date(2026, 11, 4), from: card.id),
                        spend(999, date(2026, 11, 4), from: salary.id)]
        let payments = [DebtPayment(debtID: card.id, amount: 300, date: date(2026, 11, 20), sourceID: salary.id),
                        DebtPayment(debtID: UUID(), amount: 77, date: date(2026, 11, 20))]
        let summary = DebtSummary.make(debt: card, expenses: expenses, payments: payments)
        #expect(summary.charged == 200)
        #expect(summary.paid == 300)
        #expect(summary.owed == 300) // 400 + 200 - 300
        #expect(!summary.isPaidOff)
        #expect(summary.charges.count == 2)
    }

    @Test func overpayingJustMeansPaidOff() {
        let summary = DebtSummary.make(debt: card, expenses: [], payments: [DebtPayment(debtID: card.id, amount: 500)])
        #expect(summary.owed == 0)
        #expect(summary.isPaidOff)
    }

    @Test func cardSpendingCountsInTheBudgetButNotAgainstAnIncome() {
        let expenses = [spend(200, date(2026, 11, 3), from: card.id)]
        let budget = HomeSummary.forMonth(containing: date(2026, 11, 20), expenses: expenses, monthlyBudget: 1000, calendar: calendar)
        #expect(budget.totalSpent == 200)

        // Even with a single income (where untagged spending counts against it), card spending doesn't.
        let entries = [IncomeEntry(sourceID: salary.id, amount: 5000, date: date(2026, 11, 1))]
        let s = IncomeMonthSummary.make(source: salary, month: date(2026, 11, 20), entries: entries,
                                        expenses: expenses, onlySource: true, calendar: calendar)
        #expect(s.spent == 0)
        #expect(s.left == 5000)
    }

    @Test func payingBackLowersTheIncomeButNotTheBudget() {
        let entries = [IncomeEntry(sourceID: salary.id, amount: 5000, date: date(2026, 10, 1)),
                       IncomeEntry(sourceID: salary.id, amount: 5000, date: date(2026, 11, 1))]
        let expenses = [spend(4000, date(2026, 10, 5), from: salary.id), spend(300, date(2026, 10, 6), from: card.id)]
        let payments = [DebtPayment(debtID: card.id, amount: 200, date: date(2026, 10, 25), sourceID: salary.id),
                        DebtPayment(debtID: card.id, amount: 500, date: date(2026, 11, 25), sourceID: salary.id)]

        let november = IncomeMonthSummary.make(source: salary, month: date(2026, 11, 28), entries: entries,
                                               expenses: expenses, debtPayments: payments, onlySource: false, calendar: calendar)
        #expect(november.toDebts == 500)
        #expect(november.carriedIn == 800) // 5000 - 4000 - 200 paid back in October
        #expect(november.left == 4500)
        #expect(november.available == 5300)

        // The budget only ever saw the $300 card spending, never the repayments.
        let october = HomeSummary.forMonth(containing: date(2026, 10, 20), expenses: expenses, monthlyBudget: 5000, calendar: calendar)
        #expect(october.totalSpent == 4300)
    }

    @Test func debtsAndRepaymentsAreStored() {
        let debts = AppContainer(inMemory: true).debts
        debts.save(card)
        #expect(debts.debts == [card])
        var renamed = card
        renamed.name = "Visa"
        debts.save(renamed)
        #expect(debts.debt(card.id)?.name == "Visa")

        let payment = DebtPayment(debtID: card.id, amount: 100, date: .now, sourceID: salary.id)
        debts.save(payment)
        #expect(debts.payments == [payment])

        debts.delete(card)
        #expect(debts.debts.isEmpty)
        #expect(debts.payments.isEmpty)
    }

    @Test func freeUsersGetOneDebt() {
        let pro = ProStore(service: FakePurchaseService(), defaults: UserDefaults(suiteName: "test.\(UUID())")!)
        #expect(!pro.debtLimitReached(currentCount: 0))
        #expect(pro.debtLimitReached(currentCount: 1))
    }
}

/// Upgrading from the Income version (model 4) keeps incomes and expenses.
struct DebtMigrationTests {
    @Test func incomesSurviveTheUpgrade() throws {
        let bundle = Bundle(for: CoreDataStack.self)
        let oldURL = try #require(bundle.url(forResource: "SpendLite 4", withExtension: "mom", subdirectory: "SpendLite.momd"))
        let oldModel = try #require(NSManagedObjectModel(contentsOf: oldURL))
        let storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("migration-v4-\(UUID()).sqlite")
        defer { try? FileManager.default.removeItem(at: storeURL) }

        let old = NSPersistentContainer(name: "SpendLite", managedObjectModel: oldModel)
        old.persistentStoreDescriptions = [NSPersistentStoreDescription(url: storeURL)]
        old.loadPersistentStores { _, error in #expect(error == nil) }
        let source = NSEntityDescription.insertNewObject(forEntityName: "IncomeSource", into: old.viewContext)
        source.setValue(UUID(), forKey: "id")
        source.setValue("Salary", forKey: "name")
        try old.viewContext.save()
        for store in old.persistentStoreCoordinator.persistentStores { try old.persistentStoreCoordinator.remove(store) }

        let current = NSPersistentContainer(name: "SpendLite", managedObjectModel: CoreDataStack(inMemory: true).container.managedObjectModel)
        current.persistentStoreDescriptions = [NSPersistentStoreDescription(url: storeURL)]
        var loadError: Error?
        current.loadPersistentStores { _, error in loadError = error }
        #expect(loadError == nil)
        #expect(try current.viewContext.count(for: NSFetchRequest<NSManagedObject>(entityName: "IncomeSource")) == 1)
        #expect(try current.viewContext.count(for: NSFetchRequest<NSManagedObject>(entityName: "Debt")) == 0)
    }
}
