//
//  IncomeActivity.swift
//  SpendLite
//

import Foundation
import Combine

/// Expenses and goal names, kept current for the income screens.
final class IncomeActivity: ObservableObject {
    @Published private(set) var expenses: [ExpenseItem] = []
    @Published private(set) var goalNames: [UUID: String] = [:]

    private var cancellables = Set<AnyCancellable>()

    init(expenses: ExpenseRepository, goals: SavingsGoalRepository?) {
        expenses.expensesPublisher
            .receive(on: ImmediateMainScheduler.shared)
            .sink { [weak self] in self?.expenses = $0 }
            .store(in: &cancellables)
        goals?.goalsPublisher
            .map { Dictionary(uniqueKeysWithValues: $0.map { ($0.id, $0.name) }) }
            .receive(on: ImmediateMainScheduler.shared)
            .sink { [weak self] in self?.goalNames = $0 }
            .store(in: &cancellables)
    }

    func summary(for source: IncomeSource, month: Date, store: IncomeStore, debts: DebtStore) -> IncomeMonthSummary {
        IncomeMonthSummary.make(source: source, month: month, entries: store.entries, expenses: expenses,
                                debtPayments: debts.payments, onlySource: store.sources.count == 1)
    }
}
