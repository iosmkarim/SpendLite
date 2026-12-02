//
//  SavingsGoal.swift
//  SpendLite
//

import Foundation

/// Something the user is saving for ("Vacation, $3,000 by June").
///
/// Money put in or taken out is stored as an `ExpenseItem` with `goalID` set (see
/// `ExpenseItem.isSaving`). It comes out of / goes back to an income and is never spending,
/// so it doesn't use the monthly budget.
struct SavingsGoal: Identifiable, Equatable, Hashable {
    let id: UUID
    var name: String
    var target: Double
    var targetDate: Date?
    /// SF Symbol name, one of `SavingsGoal.icons`.
    var icon: String
    var createdAt: Date

    init(id: UUID = UUID(), name: String, target: Double, targetDate: Date? = nil,
         icon: String = SavingsGoal.icons[0], createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.target = target
        self.targetDate = targetDate
        self.icon = icon
        self.createdAt = createdAt
    }

    /// Icons to choose from when creating a goal.
    static let icons = [
        "star.fill", "airplane", "house.fill", "car.fill", "gift.fill",
        "graduationcap.fill", "cross.case.fill", "laptopcomputer", "heart.fill", "banknote.fill",
    ]

    /// Category stored on savings entries (they're kept out of the spending categories).
    static let categoryName = "Savings"
}

/// How a goal is doing, worked out from its savings entries.
struct GoalProgress: Equatable {
    let goal: SavingsGoal
    /// Everything put in minus everything taken out (never below 0).
    let saved: Double
    /// Average saved per month, counted from the month of the first entry (or creation).
    let monthlyPace: Double
    let calendar: Calendar
    let now: Date

    static func make(goal: SavingsGoal, expenses: [ExpenseItem], now: Date = .now,
                     calendar: Calendar = .current) -> GoalProgress {
        let entries = expenses.filter { $0.goalID == goal.id }
        let saved = max(0, entries.reduce(0) { $0 + $1.amount })
        let firstDate = min(entries.map(\.date).min() ?? goal.createdAt, goal.createdAt)
        let months = (calendar.dateComponents([.month], from: calendar.startOfMonth(for: firstDate),
                                              to: calendar.startOfMonth(for: now)).month ?? 0) + 1
        return GoalProgress(goal: goal, saved: saved, monthlyPace: saved / Double(max(1, months)),
                            calendar: calendar, now: now)
    }

    var remaining: Double { max(0, goal.target - saved) }
    var isComplete: Bool { goal.target > 0 && saved >= goal.target }

    /// 0...1 for progress bars.
    var fraction: Double {
        guard goal.target > 0 else { return 0 }
        return min(1, saved / goal.target)
    }

    var percentLabel: String { "\(Int((fraction * 100).rounded(.down)))%" }

    /// Months left until the target date (at least 1 while it's still ahead).
    var monthsUntilTargetDate: Int? {
        guard let date = goal.targetDate else { return nil }
        let months = calendar.dateComponents([.month], from: calendar.startOfMonth(for: now),
                                             to: calendar.startOfMonth(for: date)).month ?? 0
        return max(1, months + 1)
    }

    /// What needs saving each month from now to hit the target date.
    var neededPerMonth: Double? {
        guard let months = monthsUntilTargetDate, !isComplete else { return nil }
        return remaining / Double(months)
    }

    /// When the goal will be reached at the current pace (nil if nothing saved yet).
    var projectedDate: Date? {
        guard !isComplete, monthlyPace > 0 else { return nil }
        let months = Int((remaining / monthlyPace).rounded(.up))
        return calendar.date(byAdding: .month, value: months, to: now)
    }

    /// One line for the goal card, e.g. "Save $250/month to reach it by June 2027".
    var forecast: String {
        if isComplete { return "Goal reached! 🎉" }
        let month = Date.FormatStyle.dateTime.month(.wide).year()
        if let needed = neededPerMonth, let date = goal.targetDate {
            if date < calendar.startOfMonth(for: now) {
                return "Target date passed. \(remaining.asCurrency()) to go."
            }
            return "Save \(needed.asCurrency())/month to reach it by \(date.formatted(month))"
        }
        if let projected = projectedDate {
            return "At this pace you'll reach it in \(projected.formatted(month))"
        }
        return "Add money to start this goal"
    }
}

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
    }
}
