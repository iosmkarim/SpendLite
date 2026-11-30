//
//  IncomeTests.swift
//  SpendLiteTests
//

import Testing
import Foundation
import CoreData
@testable import SpendLite

/// Income sources: each income's month (received, spent, to goals, left), the single-income
/// rule, storage, and "Paid from" on expenses and goal deposits.
@MainActor
struct IncomeTests {

    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    private let salary = IncomeSource(name: "Salary", createdAt: Date(timeIntervalSince1970: 1_780_000_000)) // Jun 2026
    private let freelance = IncomeSource(name: "Freelance", createdAt: Date(timeIntervalSince1970: 1_780_000_000))

    private func spend(_ amount: Double, _ day: Date, from source: UUID?, goal: UUID? = nil) -> ExpenseItem {
        ExpenseItem(id: UUID(), date: day, title: "x", amount: amount,
                    category: goal == nil ? "Food" : SavingsGoal.categoryName, goalID: goal, sourceID: source)
    }

    // MARK: - Monthly summary

    @Test func eachIncomeHasItsOwnMonth() {
        let investment = UUID(), autoRepair = UUID()
        let entries = [
            IncomeEntry(sourceID: salary.id, amount: 5000, date: date(2026, 11, 1)),
            IncomeEntry(sourceID: freelance.id, amount: 1000, date: date(2026, 11, 12)),
            IncomeEntry(sourceID: freelance.id, amount: 700, date: date(2026, 10, 12)), // last month
        ]
        let expenses = [
            spend(3700, date(2026, 11, 5), from: salary.id),
            spend(150, date(2026, 11, 6), from: freelance.id),
            spend(500, date(2026, 11, 13), from: freelance.id, goal: investment),
            spend(300, date(2026, 11, 14), from: freelance.id, goal: autoRepair),
            spend(99, date(2026, 11, 15), from: nil), // not set: no income gets it when there are two
        ]
        let s = IncomeMonthSummary.make(source: salary, month: date(2026, 11, 20), entries: entries,
                                        expenses: expenses, onlySource: false, calendar: calendar)
        #expect(s.received == 5000)
        #expect(s.spent == 3700)
        #expect(s.toGoals == 0)
        #expect(s.left == 1300)

        let f = IncomeMonthSummary.make(source: freelance, month: date(2026, 11, 20), entries: entries,
                                        expenses: expenses, onlySource: false, calendar: calendar)
        #expect(f.received == 1000)
        #expect(f.spent == 150)
        #expect(f.toGoals == 800)
        #expect(f.goals == [investment: 500, autoRepair: 300])
        #expect(f.left == 50)
    }

    @Test func withOneIncomeEverythingCountsAgainstIt() {
        let entries = [IncomeEntry(sourceID: salary.id, amount: 5000, date: date(2026, 11, 1))]
        let expenses = [spend(5.40, date(2026, 11, 2), from: nil)]
        let only = IncomeMonthSummary.make(source: salary, month: date(2026, 11, 20), entries: entries,
                                           expenses: expenses, onlySource: true, calendar: calendar)
        #expect(only.left == 4994.60)
    }

    @Test func takingMoneyOutGivesItBackToThatIncome() {
        let goal = UUID()
        let expenses = [spend(800, date(2026, 11, 3), from: freelance.id, goal: goal),
                        spend(-200, date(2026, 11, 20), from: freelance.id, goal: goal)]
        let s = IncomeMonthSummary.make(source: freelance, month: date(2026, 11, 25), entries: [],
                                        expenses: expenses, onlySource: false, calendar: calendar)
        #expect(s.toGoals == 800)
        #expect(s.fromGoals == 200)
        #expect(s.goals.values.first == 600)
        #expect(s.left == -600)
    }

    @Test func leftoversCarryForwardAfterGoals() {
        let goal = UUID()
        let entries = [IncomeEntry(sourceID: salary.id, amount: 5000, date: date(2026, 10, 1)),
                       IncomeEntry(sourceID: salary.id, amount: 5000, date: date(2026, 11, 1))]
        let expenses = [
            spend(3700, date(2026, 10, 5), from: salary.id),
            spend(800, date(2026, 10, 6), from: salary.id, goal: goal), // set aside, doesn't carry
            spend(5300, date(2026, 11, 5), from: salary.id),
        ]
        let november = IncomeMonthSummary.make(source: salary, month: date(2026, 11, 20), entries: entries,
                                               expenses: expenses, onlySource: false, calendar: calendar)
        #expect(november.carriedIn == 500)
        #expect(november.left == -300)
        #expect(november.available == 200)
        #expect(november.overspent == 0)
    }

    @Test func overspendingBeyondLeftoversShowsAndGoalMoneyCanCoverIt() {
        let goal = UUID()
        let entries = [IncomeEntry(sourceID: salary.id, amount: 5000, date: date(2026, 11, 1)),
                       IncomeEntry(sourceID: salary.id, amount: 5000, date: date(2026, 12, 1))]
        var expenses = [
            spend(3000, date(2026, 11, 5), from: salary.id),
            spend(1300, date(2026, 11, 6), from: salary.id, goal: goal), // Nov leaves $700
            spend(6200, date(2026, 12, 5), from: salary.id),
        ]
        func december() -> IncomeMonthSummary {
            IncomeMonthSummary.make(source: salary, month: date(2026, 12, 20), entries: entries,
                                    expenses: expenses, onlySource: false, calendar: calendar)
        }
        #expect(december().carriedIn == 700)
        #expect(december().available == -500)
        #expect(december().overspent == 500)

        // Take $300 out of the goal back to Salary.
        expenses.append(spend(-300, date(2026, 12, 10), from: salary.id, goal: goal))
        #expect(december().fromGoals == 300)
        #expect(december().available == -200)
        #expect(december().overspent == 200)
    }

    @Test func leftEachMonthStartsWhenTheIncomeDid() {
        let source = IncomeSource(name: "Salary", createdAt: date(2026, 9, 15))
        let entries = [IncomeEntry(sourceID: source.id, amount: 5000, date: date(2026, 8, 30)), // logged before adding
                       IncomeEntry(sourceID: source.id, amount: 5000, date: date(2026, 10, 1)),
                       IncomeEntry(sourceID: source.id, amount: 5000, date: date(2026, 11, 1))]
        let expenses = [spend(4000, date(2026, 10, 9), from: source.id), spend(3500, date(2026, 11, 9), from: source.id)]
        let history = IncomeMonthSummary.history(source: source, months: 6, now: date(2026, 11, 20), entries: entries,
                                                 expenses: expenses, onlySource: false, calendar: calendar)
        #expect(history.map { calendar.component(.month, from: $0.monthStart) } == [11, 10, 9, 8])
        #expect(history.map(\.left) == [1500, 1000, 0, 5000])
    }

    // MARK: - Storage and picking

    @Test func sourcesAndPaymentsAreStored() {
        let container = AppContainer(inMemory: true)
        let income = container.income
        #expect(!income.needsPicker)
        #expect(income.defaultSourceID == nil)

        income.save(salary)
        #expect(income.sources == [salary])
        #expect(!income.needsPicker) // one income: nothing to pick
        #expect(income.defaultSourceID == salary.id)

        income.save(freelance)
        #expect(income.needsPicker)
        income.remember(freelance.id)
        #expect(income.defaultSourceID == freelance.id)

        var renamed = salary
        renamed.name = "Job"
        income.save(renamed)
        #expect(income.source(salary.id)?.name == "Job")

        let payment = IncomeEntry(sourceID: freelance.id, amount: 1000, date: .now, note: "Client A")
        income.save(payment)
        #expect(income.entries(for: freelance.id) == [payment])

        income.delete(freelance)
        #expect(income.sources.map(\.id) == [salary.id])
        #expect(income.entries.isEmpty) // its payments go with it
        #expect(income.defaultSourceID == salary.id) // remembered one is gone
    }

    @Test func effectiveSourceOfAnExpense() {
        let income = AppContainer(inMemory: true).income
        income.save(salary)
        let untagged = spend(5, .now, from: nil)
        #expect(income.effectiveSource(of: untagged) == salary) // only income
        income.save(freelance)
        #expect(income.effectiveSource(of: untagged) == nil)
        #expect(income.effectiveSource(of: spend(5, .now, from: freelance.id)) == freelance)
    }

    private func waitUntil(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func expensesRememberWhereTheyWerePaidFrom() async throws {
        let container = AppContainer(inMemory: true)
        let viewModel = AddExpenseViewModel(expenses: container.expenses)
        var saved = false
        viewModel.save(amount: 12, description: "Lunch", category: "Food", date: .now, sourceID: freelance.id) { saved = true }
        await waitUntil { saved }
        let item = try #require(await container.expenses.expensesPublisher.firstValue().first)
        #expect(item.sourceID == freelance.id)
    }

    @Test func editingKeepsTheExpensesLinks() async throws {
        let container = AppContainer(inMemory: true)
        let rule = UUID()
        let original = ExpenseItem(id: UUID(), date: .now, title: "Rent", amount: 1200, category: "Home", recurringID: rule)
        try await container.expenses.addExpense(original).firstValue()

        let viewModel = AddExpenseViewModel(expenses: container.expenses, editing: original)
        var saved = false
        viewModel.save(amount: 1250, description: "Rent", category: "Home", date: original.date, sourceID: salary.id) { saved = true }
        await waitUntil { saved }
        let item = try #require(await container.expenses.expensesPublisher.firstValue().first)
        #expect(item.amount == 1250)
        #expect(item.recurringID == rule) // used to be lost on edit
        #expect(item.sourceID == salary.id)
    }

    @Test func goalDepositsRecordTheirIncome() async throws {
        let container = AppContainer(inMemory: true)
        let goal = SavingsGoal(name: "Investment", target: 10_000)
        try await container.goals.add(goal).firstValue()
        let goals = GoalsViewModel(goals: container.goals, expenses: container.expenses)
        await waitUntil { goals.count == 1 }
        #expect(goals.move(800, goal: goal, withdraw: false, date: .now, sourceID: freelance.id) == nil)
        await waitUntil { !goals.entries(for: goal.id).isEmpty }
        #expect(goals.entries(for: goal.id).first?.sourceID == freelance.id)
    }

    @Test func freeUsersGetOneIncome() {
        let pro = ProStore(service: FakePurchaseService(), defaults: UserDefaults(suiteName: "test.\(UUID())")!)
        #expect(!pro.incomeLimitReached(currentCount: 0))
        #expect(pro.incomeLimitReached(currentCount: 1))
    }
}

/// Upgrading from the Savings Goals version (model 3) keeps expenses and goals.
struct IncomeMigrationTests {
    @Test func expensesAndGoalsSurviveTheUpgrade() throws {
        let bundle = Bundle(for: CoreDataStack.self)
        let oldURL = try #require(bundle.url(forResource: "SpendLite 3", withExtension: "mom", subdirectory: "SpendLite.momd"))
        let oldModel = try #require(NSManagedObjectModel(contentsOf: oldURL))
        let storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("migration-v3-\(UUID()).sqlite")
        defer { try? FileManager.default.removeItem(at: storeURL) }

        let old = NSPersistentContainer(name: "SpendLite", managedObjectModel: oldModel)
        old.persistentStoreDescriptions = [NSPersistentStoreDescription(url: storeURL)]
        old.loadPersistentStores { _, error in #expect(error == nil) }
        let goalID = UUID()
        let goal = NSEntityDescription.insertNewObject(forEntityName: "SavingsGoal", into: old.viewContext)
        goal.setValue(goalID, forKey: "id")
        goal.setValue("Vacation", forKey: "name")
        let expense = NSEntityDescription.insertNewObject(forEntityName: "Expense", into: old.viewContext)
        expense.setValue(UUID(), forKey: "id")
        expense.setValue(Date.now, forKey: "date")
        expense.setValue("Vacation", forKey: "title")
        expense.setValue(300.0, forKey: "amount")
        expense.setValue("Savings", forKey: "category")
        expense.setValue(goalID, forKey: "goalID")
        try old.viewContext.save()
        for store in old.persistentStoreCoordinator.persistentStores { try old.persistentStoreCoordinator.remove(store) }

        let current = NSPersistentContainer(name: "SpendLite", managedObjectModel: CoreDataStack(inMemory: true).container.managedObjectModel)
        current.persistentStoreDescriptions = [NSPersistentStoreDescription(url: storeURL)]
        var loadError: Error?
        current.loadPersistentStores { _, error in loadError = error }
        #expect(loadError == nil)
        let expenses = try current.viewContext.fetch(NSFetchRequest<NSManagedObject>(entityName: "Expense"))
        #expect(expenses.first?.value(forKey: "goalID") as? UUID == goalID)
        #expect(expenses.first?.value(forKey: "sourceID") == nil)
        #expect(try current.viewContext.count(for: NSFetchRequest<NSManagedObject>(entityName: "SavingsGoal")) == 1)
        #expect(try current.viewContext.count(for: NSFetchRequest<NSManagedObject>(entityName: "IncomeSource")) == 0)
    }
}
