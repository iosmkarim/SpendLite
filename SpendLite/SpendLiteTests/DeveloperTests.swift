//
//  DeveloperTests.swift
//  SpendLiteTests
//

import Testing
import Foundation
@testable import SpendLite

/// Debug-only tools: forcing Pro on for testing, demo data, erasing everything.
@MainActor
struct DeveloperTests {

    @Test func forcingProUnlocksAndTurningItOffGoesBackToTheRealState() async {
        let defaults = UserDefaults(suiteName: "test.\(UUID())")!
        let store = ProStore(service: FakePurchaseService(owns: false), defaults: defaults)
        var widgetSaw: [Bool] = []
        store.onChange = { widgetSaw.append($0) }

        store.debugForcePro = true
        #expect(store.isPro)
        #expect(!store.recurringLimitReached(currentCount: 10))
        await store.refresh() // App Store says "not bought": still forced on
        #expect(store.isPro)

        store.debugForcePro = false
        #expect(!store.isPro)
        #expect(widgetSaw.contains(true) && widgetSaw.last == false)
        #expect(!defaults.bool(forKey: ProStore.cachedKey)) // the real purchase cache is untouched
    }

    @Test func forcedProSurvivesARelaunch() {
        let defaults = UserDefaults(suiteName: "test.\(UUID())")!
        ProStore(service: FakePurchaseService(), defaults: defaults).debugForcePro = true
        #expect(ProStore(service: FakePurchaseService(), defaults: defaults).isPro)
    }

    @Test func demoDataLoadsEverythingAndEraseRemovesIt() async throws {
        let container = AppContainer(inMemory: true)
        try await DemoData.load(into: container)

        let expenses = await container.expenses.expensesPublisher.firstValue()
        #expect(expenses.count > 20)
        #expect(expenses.allSatisfy { $0.date <= .now })
        #expect(await container.goals.goalsPublisher.firstValue().count == 3)
        #expect(container.income.sources.map(\.name) == ["Salary", "Freelance"])
        #expect(!container.income.entries.isEmpty)
        #expect(container.debts.debts.count == 1)
        #expect(await container.recurring.recurringPublisher.firstValue().count == 2)
        #expect(expenses.contains { $0.isSaving })
        #expect(expenses.contains { $0.sourceID == container.debts.debts.first?.id })

        try await DemoData.eraseAll(in: container)
        #expect(await container.expenses.expensesPublisher.firstValue().isEmpty)
        #expect(await container.goals.goalsPublisher.firstValue().isEmpty)
        #expect(container.income.sources.isEmpty && container.income.entries.isEmpty)
        #expect(container.debts.debts.isEmpty && container.debts.payments.isEmpty)
        #expect(await container.recurring.recurringPublisher.firstValue().isEmpty)
        #expect(await container.budget.monthlyBudgetPublisher.firstValue() == 5500) // budget kept
    }
}
