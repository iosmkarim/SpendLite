//
//  HomeViewModelTests.swift
//  SpendLiteTests
//

import Testing
import Foundation
import Combine
@testable import SpendLite

@MainActor
struct HomeViewModelTests {

    @Test func doubleTapOnSampleDataAddsOnlyOneExpense() async throws {
        let repo = CoreDataExpenseRepository(stack: CoreDataStack(inMemory: true))
        let budget = UserDefaultsBudgetRepository(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
        let vm = HomeViewModel(expenses: repo, budget: budget)

        vm.addSampleData()
        #expect(vm.isAddingSampleData)
        vm.addSampleData() // second tap while the first is still saving

        // Wait for the save to finish.
        for await adding in vm.$isAddingSampleData.values where !adding { break }

        var items: [ExpenseItem] = []
        for await value in repo.expensesPublisher.values { items = value; break }
        #expect(items.count == 1)
        #expect(vm.errorMessage == nil)
    }

    /// Saved data must be in place as soon as the screen is made, not one run-loop later,
    /// or Home flashes its "no expenses yet" page at launch before showing the budget.
    @Test func savedDataIsReadyBeforeTheFirstFrame() async throws {
        let stack = CoreDataStack(inMemory: true)
        let seed = CoreDataExpenseRepository(stack: stack)
        for try await _ in seed.addSampleExpense().values {}

        let repo = CoreDataExpenseRepository(stack: stack)
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let budget = UserDefaultsBudgetRepository(defaults: defaults)
        budget.setMonthlyBudget(1234)

        let vm = HomeViewModel(expenses: repo, budget: budget)
        // No awaiting: this is what the first frame sees.
        #expect(vm.hasAnyExpense)
        #expect(vm.recentExpenses.count == 1)
        #expect(vm.summary?.monthlyBudget == 1234)
    }
}
