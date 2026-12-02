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

    /// Deletes a goal and gives its money back. Each income gets back what came from it, as a
    /// "Withdrawn" entry dated today, exactly like taking it out. It isn't spending, so the
    /// budget doesn't change. Past months stay as they were.
    func delete(_ goal: SavingsGoal) {
        let today = now()
        let returns = Self.refunds(for: entries(for: goal.id)).map { refund in
            ExpenseItem(id: UUID(), date: today, title: goal.name, amount: -refund.amount,
                        category: SavingsGoal.categoryName, goalID: goal.id, sourceID: refund.sourceID)
        }
        let goalsRepo = goals
        run(
            Publishers.MergeMany(returns.map(expenses.addExpense))
                .collect()
                .flatMap { _ in goalsRepo.delete(id: goal.id) }
                .eraseToAnyPublisher()
        )
    }

    /// What deleting the goal gives back, per income (`sourceID` nil = no income recorded).
    struct Refund: Equatable {
        let sourceID: UUID?
        let amount: Double
    }

    func refunds(for goal: SavingsGoal) -> [Refund] { Self.refunds(for: entries(for: goal.id)) }

    /// Splits what's in a goal by the income it came from. Money taken out to one income
    /// that came in from another is taken off the biggest shares, so the parts always add
    /// up to what's saved.
    static func refunds(for entries: [ExpenseItem]) -> [Refund] {
        var net: [UUID?: Double] = [:]
        for entry in entries { net[entry.sourceID, default: 0] += entry.amount }
        var owedBack = net.values.filter { $0 < 0 }.reduce(0) { $0 - $1 }
        var shares = net.filter { $0.value > 0 }
            .map { Refund(sourceID: $0.key, amount: $0.value) }
            .sorted { $0.amount > $1.amount }
        for index in shares.indices where owedBack > 0 {
            let taken = min(owedBack, shares[index].amount)
            shares[index] = Refund(sourceID: shares[index].sourceID, amount: shares[index].amount - taken)
            owedBack -= taken
        }
        return shares
            .map { Refund(sourceID: $0.sourceID, amount: ($0.amount * 100).rounded() / 100) }
            .filter { $0.amount >= 0.01 }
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

    /// Puts money into a goal (`withdraw == false`) or takes it out. The money comes out of /
    /// goes back to an income; it isn't spending, so the budget doesn't change.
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
