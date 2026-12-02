//
//  SavingsGoalTests.swift
//  SpendLiteTests
//

import Testing
import Foundation
import Combine
import CoreData
@testable import SpendLite

/// Savings goals: money saved counts against the budget, progress and forecasts,
/// storage, and the rules for adding / taking out money.
@MainActor
struct SavingsGoalTests {

    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    private func expense(_ amount: Double, on date: Date, goal: UUID? = nil) -> ExpenseItem {
        ExpenseItem(id: UUID(), date: date, title: goal == nil ? "Lunch" : "Vacation", amount: amount,
                    category: goal == nil ? "Food" : SavingsGoal.categoryName, goalID: goal)
    }

    // MARK: - Budget

    /// The budget is a spending limit: money saved to goals comes out of income instead.
    @Test func savedMoneyDoesntUseTheBudget() {
        let goal = UUID()
        let summary = HomeSummary.forMonth(
            containing: date(2026, 11, 20),
            expenses: [expense(200, on: date(2026, 11, 2)), expense(300, on: date(2026, 11, 5), goal: goal)],
            monthlyBudget: 1000, calendar: calendar)
        #expect(summary.spending == 200)
        #expect(summary.saved == 300) // shown on its own line
        #expect(summary.totalSpent == 200)
        #expect(summary.remaining == 800)
    }

    @Test func takingMoneyOutDoesntChangeTheBudget() {
        let goal = UUID()
        let items = [expense(300, on: date(2026, 10, 5), goal: goal), expense(-100, on: date(2026, 11, 3), goal: goal)]
        let november = HomeSummary.forMonth(containing: date(2026, 11, 20), expenses: items,
                                            monthlyBudget: 1000, calendar: calendar)
        #expect(november.saved == -100)
        #expect(november.remaining == 1000)
    }

    @Test func savingsDontTriggerBudgetAlerts() {
        let summary = HomeSummary.forMonth(
            containing: date(2026, 11, 20),
            expenses: [expense(500, on: date(2026, 11, 2)), expense(350, on: date(2026, 11, 3), goal: UUID())],
            monthlyBudget: 1000, calendar: calendar)
        #expect(summary.status == .onTrack) // 50% spent; the 350 saved doesn't count
    }

    // MARK: - "You stayed under budget" (first week of a month)

    @Test func lastMonthUnderBudgetIsOfferedInTheFirstWeek() {
        let items = [expense(1200, on: date(2026, 11, 10)), expense(500, on: date(2026, 11, 12), goal: UUID())]
        let review = HomeSummary.lastMonthReview(now: date(2026, 12, 3), expenses: items, monthlyBudget: 2000,
                                                 calendar: calendar)
        #expect(review?.underBy == 800) // savings aren't spending
        #expect(review?.key == "2026-11")
    }

    @Test func noReviewWhenItWouldMeanNothing() {
        let spent = [expense(1200, on: date(2026, 11, 10))]
        // After the first week.
        #expect(HomeSummary.lastMonthReview(now: date(2026, 12, 9), expenses: spent, monthlyBudget: 2000, calendar: calendar) == nil)
        // Over budget.
        #expect(HomeSummary.lastMonthReview(now: date(2026, 12, 2), expenses: spent, monthlyBudget: 1000, calendar: calendar) == nil)
        // Nothing spent last month (e.g. a new user).
        #expect(HomeSummary.lastMonthReview(now: date(2026, 12, 2), expenses: [], monthlyBudget: 2000, calendar: calendar) == nil)
        // No budget.
        #expect(HomeSummary.lastMonthReview(now: date(2026, 12, 2), expenses: spent, monthlyBudget: 0, calendar: calendar) == nil)
    }

    // MARK: - Progress

    @Test func progressAddsUpEntriesForThatGoalOnly() {
        let goal = SavingsGoal(name: "Vacation", target: 1000, createdAt: date(2026, 9, 1))
        let items = [
            expense(300, on: date(2026, 9, 10), goal: goal.id),
            expense(200, on: date(2026, 10, 10), goal: goal.id),
            expense(-100, on: date(2026, 11, 2), goal: goal.id),
            expense(999, on: date(2026, 11, 2), goal: UUID()), // another goal
            expense(50, on: date(2026, 11, 2)),               // spending
        ]
        let progress = GoalProgress.make(goal: goal, expenses: items, now: date(2026, 11, 20), calendar: calendar)
        #expect(progress.saved == 400)
        #expect(progress.remaining == 600)
        #expect(progress.fraction == 0.4)
        #expect(progress.percentLabel == "40%")
        #expect(abs(progress.monthlyPace - 400.0 / 3) < 0.001) // Sep, Oct, Nov
    }

    @Test func withATargetDateItSaysHowMuchPerMonth() {
        let goal = SavingsGoal(name: "Laptop", target: 1200, targetDate: date(2027, 4, 30), createdAt: date(2026, 11, 1))
        let progress = GoalProgress.make(goal: goal, expenses: [expense(200, on: date(2026, 11, 2), goal: goal.id)],
                                         now: date(2026, 11, 20), calendar: calendar)
        // Nov → Apr is 6 months; $1,000 to go.
        #expect(progress.monthsUntilTargetDate == 6)
        #expect(abs((progress.neededPerMonth ?? 0) - 1000.0 / 6) < 0.001)
        #expect(progress.forecast.hasPrefix("Save "))
    }

    @Test func withoutADateItProjectsFromThePace() {
        let goal = SavingsGoal(name: "Fund", target: 1000, createdAt: date(2026, 10, 1))
        let items = [expense(200, on: date(2026, 10, 5), goal: goal.id), expense(200, on: date(2026, 11, 5), goal: goal.id)]
        let progress = GoalProgress.make(goal: goal, expenses: items, now: date(2026, 11, 20), calendar: calendar)
        // $200/month, $600 to go → 3 more months.
        #expect(progress.projectedDate.map { calendar.component(.month, from: $0) } == 2)
        #expect(progress.forecast.contains("At this pace"))
    }

    @Test func reachedAndEmptyGoals() {
        let goal = SavingsGoal(name: "Done", target: 100)
        let done = GoalProgress.make(goal: goal, expenses: [expense(150, on: .now, goal: goal.id)])
        #expect(done.isComplete)
        #expect(done.fraction == 1)
        #expect(done.forecast == "Goal reached! 🎉")

        let empty = GoalProgress.make(goal: SavingsGoal(name: "New", target: 100), expenses: [])
        #expect(empty.forecast == "Add money to start this goal")
    }

    // MARK: - Storage

    @Test func goalsAreSavedEditedAndDeletedButMoneyStays() async throws {
        let container = AppContainer(inMemory: true)
        var goal = SavingsGoal(name: "Vacation", target: 3000, icon: "airplane")
        try await container.goals.add(goal).firstValue()
        try await container.expenses.addExpense(expense(250, on: .now, goal: goal.id)).firstValue()

        goal.name = "Japan trip"
        goal.targetDate = date(2027, 6, 1)
        try await container.goals.update(goal).firstValue()
        let saved = await container.goals.goalsPublisher.firstValue()
        #expect(saved == [goal])

        try await container.goals.delete(id: goal.id).firstValue()
        #expect(await container.goals.goalsPublisher.firstValue().isEmpty)
        let items = await container.expenses.expensesPublisher.firstValue()
        #expect(items.first?.goalID == goal.id) // still in history and past budgets
    }

    // MARK: - Adding and taking out money

    private func waitUntil(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func addingAndTakingOutMoney() async throws {
        let container = AppContainer(inMemory: true)
        let goal = SavingsGoal(name: "Vacation", target: 1000)
        try await container.goals.add(goal).firstValue()
        let viewModel = GoalsViewModel(goals: container.goals, expenses: container.expenses)
        await waitUntil { viewModel.count == 1 }

        #expect(viewModel.move(0, goal: goal, withdraw: false, date: .now) == .invalidAmount)
        #expect(viewModel.move(50, goal: goal, withdraw: true, date: .now) == .moreThanSaved(0))

        #expect(viewModel.move(300, goal: goal, withdraw: false, date: .now) == nil)
        await waitUntil { viewModel.progress(for: goal.id)?.saved == 300 }
        #expect(viewModel.progress(for: goal.id)?.saved == 300)

        #expect(viewModel.move(400, goal: goal, withdraw: true, date: .now) == .moreThanSaved(300))
        #expect(viewModel.move(100, goal: goal, withdraw: true, date: .now) == nil)
        await waitUntil { viewModel.progress(for: goal.id)?.saved == 200 }
        #expect(viewModel.entries(for: goal.id).map(\.amount).sorted() == [-100, 300])

        let entry = try #require(viewModel.entries(for: goal.id).first { $0.amount == 300 })
        #expect(entry.isSaving)
        #expect(entry.category == SavingsGoal.categoryName)
        viewModel.deleteEntry(entry)
        await waitUntil { viewModel.progress(for: goal.id)?.saved == 0 }
        #expect(viewModel.progress(for: goal.id)?.saved == 0) // never below zero
    }

    // MARK: - Deleting a goal gives its money back

    private func entry(_ amount: Double, goal: UUID, source: UUID?, on day: Date = .now) -> ExpenseItem {
        ExpenseItem(id: UUID(), date: day, title: "Car", amount: amount,
                    category: SavingsGoal.categoryName, goalID: goal, sourceID: source)
    }

    @Test func refundsGoBackToTheIncomeTheMoneyCameFrom() {
        let goal = UUID(), salary = UUID(), freelance = UUID()
        let refunds = GoalsViewModel.refunds(for: [
            entry(300, goal: goal, source: salary),
            entry(250, goal: goal, source: freelance),
            entry(-50, goal: goal, source: freelance),
        ])
        #expect(refunds == [.init(sourceID: salary, amount: 300), .init(sourceID: freelance, amount: 200)])
    }

    @Test func moneyTakenOutToAnotherIncomeComesOffTheBiggestShare() {
        let goal = UUID(), salary = UUID(), freelance = UUID()
        // 500 in from Salary, 100 in from Freelance, 150 taken out to Freelance: 450 left.
        let refunds = GoalsViewModel.refunds(for: [
            entry(500, goal: goal, source: salary),
            entry(100, goal: goal, source: freelance),
            entry(-250, goal: goal, source: freelance),
        ])
        #expect(refunds == [.init(sourceID: salary, amount: 350)])
        #expect(GoalsViewModel.refunds(for: [entry(100, goal: goal, source: nil), entry(-100, goal: goal, source: nil)]).isEmpty)
    }

    @Test func deletingAGoalReturnsItsMoneyToTheIncome() async throws {
        let container = AppContainer(inMemory: true)
        let goal = SavingsGoal(name: "Car", target: 1000)
        let salary = UUID()
        try await container.goals.add(goal).firstValue()
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: .now)!
        try await container.expenses.addExpense(entry(400, goal: goal.id, source: salary, on: lastMonth)).firstValue()
        try await container.expenses.addExpense(entry(100, goal: goal.id, source: salary)).firstValue()
        let viewModel = GoalsViewModel(goals: container.goals, expenses: container.expenses)
        await waitUntil { viewModel.progress(for: goal.id)?.saved == 500 }

        viewModel.delete(goal)
        await waitUntil { viewModel.count == 0 }
        #expect(viewModel.count == 0)

        let items = await container.expenses.expensesPublisher.firstValue()
        let back = try #require(items.first { $0.amount < 0 })
        #expect(back.amount == -500)
        #expect(back.sourceID == salary)
        #expect(back.isSaving) // a "Withdrawn" entry, never spending
        #expect(Calendar.current.isDate(back.date, equalTo: .now, toGranularity: .month))

        // Salary gets all 500 back this month; last month still shows the 400 put in.
        let source = IncomeSource(id: salary, name: "Salary")
        let paid = [IncomeEntry(sourceID: salary, amount: 3000, date: lastMonth)]
        let now = IncomeMonthSummary.make(source: source, month: .now, entries: paid, expenses: items, onlySource: false)
        #expect(now.toGoals == 100)
        #expect(now.fromGoals == 500)
        #expect(now.available == 3000) // as if the goal never held anything
        let before = IncomeMonthSummary.make(source: source, month: lastMonth, entries: paid, expenses: items, onlySource: false)
        #expect(before.toGoals == 400)

        // The budget never counted the savings, so it's untouched.
        #expect(HomeSummary.forMonth(containing: .now, expenses: items, monthlyBudget: 2000).remaining == 2000)
    }

    // MARK: - Kept out of spending analysis

    @Test func savingsArentSpendingCategories() {
        let saving = expense(100, on: .now, goal: UUID())
        var filter = TransactionFilter()
        filter.categories = [.other]
        #expect(!filter.matches(saving))

        var search = TransactionFilter()
        search.searchText = "savings"
        #expect(search.matches(saving))

        let csv = ExpensesCSV(expenses: [saving], currencyCode: "USD")
        #expect(csv.text.contains(",Vacation,Savings,100.00,USD"))
    }

    @Test func monthHeadersInTransactionsTotalSpendingOnly() {
        let sections = TransactionSection.byMonth(
            [expense(5.40, on: date(2026, 11, 2)), expense(450, on: date(2026, 11, 3), goal: UUID())],
            calendar: calendar)
        #expect(sections.first?.total == 5.40)
        #expect(sections.first?.items.count == 2) // still listed
    }

    @Test func insightsChartsShowSpendingOnly() async throws {
        let container = AppContainer(inMemory: true)
        try await container.expenses.addExpense(expense(40, on: .now)).firstValue()
        try await container.expenses.addExpense(expense(500, on: .now, goal: UUID())).firstValue()
        let insights = InsightsViewModel(expenses: container.expenses)
        await waitUntil { insights.summary != nil }
        #expect(insights.summary?.total == 40)
    }

    @Test func freeUsersGetOneGoal() {
        let free = ProStore(service: FakePurchaseService(), defaults: UserDefaults(suiteName: "test.\(UUID())")!)
        #expect(!free.goalLimitReached(currentCount: 0))
        #expect(free.goalLimitReached(currentCount: 1))
    }
}

/// Upgrading: a database written by the previous version (model 2) opens with the
/// current model, keeping every expense.
struct SavingsGoalMigrationTests {

    @Test func expensesSurviveTheUpgrade() throws {
        let bundle = Bundle(for: CoreDataStack.self)
        let oldModelURL = try #require(bundle.url(forResource: "SpendLite 2", withExtension: "mom", subdirectory: "SpendLite.momd"))
        let oldModel = try #require(NSManagedObjectModel(contentsOf: oldModelURL))
        let storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID()).sqlite")
        defer { try? FileManager.default.removeItem(at: storeURL) }

        // Write an expense with the old model.
        let old = NSPersistentContainer(name: "SpendLite", managedObjectModel: oldModel)
        old.persistentStoreDescriptions = [NSPersistentStoreDescription(url: storeURL)]
        old.loadPersistentStores { _, error in #expect(error == nil) }
        let expense = NSEntityDescription.insertNewObject(forEntityName: "Expense", into: old.viewContext)
        expense.setValue(UUID(), forKey: "id")
        expense.setValue(Date.now, forKey: "date")
        expense.setValue("Coffee", forKey: "title")
        expense.setValue(4.5, forKey: "amount")
        expense.setValue("Food", forKey: "category")
        try old.viewContext.save()
        for store in old.persistentStoreCoordinator.persistentStores {
            try old.persistentStoreCoordinator.remove(store)
        }

        // Open it with the current model (what the app does at launch).
        let current = NSPersistentContainer(name: "SpendLite", managedObjectModel: CoreDataStack(inMemory: true).container.managedObjectModel)
        current.persistentStoreDescriptions = [NSPersistentStoreDescription(url: storeURL)]
        var loadError: Error?
        current.loadPersistentStores { _, error in loadError = error }
        #expect(loadError == nil)

        let expenses = try current.viewContext.fetch(NSFetchRequest<NSManagedObject>(entityName: "Expense"))
        #expect(expenses.count == 1)
        #expect(expenses.first?.value(forKey: "title") as? String == "Coffee")
        #expect(expenses.first?.value(forKey: "goalID") == nil)
        #expect(try current.viewContext.count(for: NSFetchRequest<NSManagedObject>(entityName: "SavingsGoal")) == 0)
    }
}
