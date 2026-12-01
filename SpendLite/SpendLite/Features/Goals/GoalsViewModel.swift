//
//  GoalsViewModel.swift
//  SpendLite
//

import Foundation
import Combine

/// Savings goals with their progress, and the actions on them. Shared by Home's goals card,
/// the goals list and a goal's detail screen.
final class GoalsViewModel: ObservableObject {

    @Published private(set) var progress: [GoalProgress] = []
    /// Savings entries per goal, newest first (for the detail screen's history).
    @Published private(set) var entriesByGoal: [UUID: [ExpenseItem]] = [:]
    @Published var errorMessage: String?

    private let goals: SavingsGoalRepository
    private let expenses: ExpenseRepository
    private let now: () -> Date
    private let calendar: Calendar
    private var cancellables = Set<AnyCancellable>()

    init(goals: SavingsGoalRepository, expenses: ExpenseRepository,
         now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.goals = goals
        self.expenses = expenses
        self.now = now
        self.calendar = calendar

        goals.goalsPublisher
            .combineLatest(expenses.expensesPublisher)
            .receive(on: ImmediateMainScheduler.shared)
            .sink { [weak self] goals, items in
                guard let self else { return }
                let savings = items.filter(\.isSaving)
                self.entriesByGoal = Dictionary(grouping: savings) { $0.goalID! }
                    .mapValues { $0.sorted { $0.date > $1.date } }
                self.progress = goals.map {
                    GoalProgress.make(goal: $0, expenses: savings, now: self.now(), calendar: self.calendar)
                }
            }
            .store(in: &cancellables)
    }

    var count: Int { progress.count }

    func progress(for id: UUID) -> GoalProgress? { progress.first { $0.goal.id == id } }

    func entries(for id: UUID) -> [ExpenseItem] { entriesByGoal[id] ?? [] }

    // MARK: - Goals

    func save(_ goal: SavingsGoal, isNew: Bool) {
        run(isNew ? goals.add(goal) : goals.update(goal))
    }

    func delete(_ goal: SavingsGoal) {
        run(goals.delete(id: goal.id))
    }

    // MARK: - Money

    enum MoneyError: LocalizedError, Equatable {
        case invalidAmount
        case moreThanSaved(Double)

        var errorDescription: String? {
            switch self {
            case .invalidAmount: "Enter an amount more than zero."
            case .moreThanSaved(let saved): "You can take out up to \(saved.asCurrency())."
            }
        }
    }

    /// Puts money into a goal (`withdraw == false`) or takes it out. Saved money counts
    /// against that month's budget; taking it out gives it back.
    @discardableResult
    func move(_ amount: Double, goal: SavingsGoal, withdraw: Bool, date: Date, sourceID: UUID? = nil) -> MoneyError? {
        guard amount > 0, amount.isFinite else { return .invalidAmount }
        if withdraw {
            let saved = progress(for: goal.id)?.saved ?? 0
            guard amount <= saved + 0.000_1 else { return .moreThanSaved(saved) }
        }
        let entry = ExpenseItem(id: UUID(), date: date, title: goal.name,
                                amount: withdraw ? -amount : amount,
                                category: SavingsGoal.categoryName, goalID: goal.id, sourceID: sourceID)
        run(expenses.addExpense(entry))
        return nil
    }

    func deleteEntry(_ entry: ExpenseItem) {
        run(expenses.deleteExpense(id: entry.id))
    }

    private func run(_ publisher: AnyPublisher<Void, Error>) {
        publisher
            .receive(on: ImmediateMainScheduler.shared)
            .sink { [weak self] completion in
                if case .failure(let error) = completion { self?.errorMessage = error.localizedDescription }
            } receiveValue: { _ in }
            .store(in: &cancellables)
    }
}
