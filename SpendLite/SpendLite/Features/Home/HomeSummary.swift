//
//  HomeSummary.swift
//  SpendLite
//
//  Created by Md Rezaul Karim on 1/9/26.
//

import Foundation

/// "November: you stayed $1,000 under budget." Nothing moves by itself: unspent money is
/// already in the income it came from; this only suggests saving some of it.
struct MonthReview: Equatable {
    /// How many days into the new month the card is offered.
    static let showForDays = 7

    let month: Date
    let underBy: Double
    /// Identifies the month, so "Not now" hides it until next month: "2026-11".
    let key: String

    init(month: Date, underBy: Double, calendar: Calendar = .current) {
        self.month = month
        self.underBy = underBy
        let parts = calendar.dateComponents([.year, .month], from: month)
        key = String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }
}

struct HomeSummary: Equatable {
    let monthlyBudget: Double
    /// Spending this month: what counts against the budget. Money put into savings goals
    /// comes out of income instead, so it isn't included.
    let totalSpent: Double
    /// Net money put into savings goals this month (shown on its own; negative if more was taken out).
    var saved: Double = 0

    /// Spending only (same as `totalSpent`).
    var spending: Double { totalSpent }

    /// Builds the summary for the calendar month containing `date`,
    /// counting only expenses dated in that month. The budget is a spending limit:
    /// money saved to goals is reported separately and doesn't use it up.
    static func forMonth(
        containing date: Date,
        expenses: [ExpenseItem],
        monthlyBudget: Double,
        calendar: Calendar = .current
    ) -> HomeSummary {
        let thisMonth = expenses.filter { calendar.isDate($0.date, equalTo: date, toGranularity: .month) }
        let total = thisMonth.filter { !$0.isSaving }.reduce(0) { $0 + $1.amount }
        let saved = thisMonth.filter(\.isSaving).reduce(0) { $0 + $1.amount }
        return HomeSummary(monthlyBudget: monthlyBudget, totalSpent: total, saved: saved)
    }

    /// Early in a month: how far under budget last month's spending stayed, so Home can
    /// suggest putting some of it into a goal. Nil when there's nothing to celebrate
    /// (no budget, no spending last month, over budget, or past the first week).
    static func lastMonthReview(now: Date, expenses: [ExpenseItem], monthlyBudget: Double,
                                calendar: Calendar = .current) -> MonthReview? {
        guard monthlyBudget > 0, calendar.component(.day, from: now) <= MonthReview.showForDays,
              let lastMonth = calendar.date(byAdding: .month, value: -1, to: now) else { return nil }
        let spent = expenses.filter {
            !$0.isSaving && calendar.isDate($0.date, equalTo: lastMonth, toGranularity: .month)
        }
        guard !spent.isEmpty else { return nil }
        let under = monthlyBudget - spent.reduce(0) { $0 + $1.amount }
        guard under >= 1 else { return nil }
        return MonthReview(month: calendar.startOfMonth(for: lastMonth), underBy: under, calendar: calendar)
    }

    enum Status: Equatable {
        case onTrack     // under 80% of budget used
        case nearLimit   // 80–100% used
        case overBudget  // spent more than the budget
    }

    /// Share of the budget used at which we start warning the user.
    static let nearLimitThreshold = 0.8

    /// Budget minus spending. Negative when over budget.
    var remaining: Double {
        monthlyBudget - totalSpent
    }

    /// What's left to spend, never below 0.
    var remainingClamped: Double {
        max(0, remaining)
    }

    /// How much spending is over the budget (0 when within budget).
    var amountOver: Double {
        max(0, -remaining)
    }

    var isOverBudget: Bool {
        totalSpent > monthlyBudget
    }

    /// Share of the budget spent. Can go above 1 when over budget.
    var progress: Double {
        guard monthlyBudget > 0 else { return totalSpent > 0 ? 1 : 0 }
        return totalSpent / monthlyBudget
    }

    /// Share of the budget spent, as shown in the ring: "0%", "<1%", "42%", "125%".
    /// Rounded (not truncated) so it agrees with the amounts shown next to it.
    var percentSpentLabel: String {
        let percent = progress * 100
        if percent > 0 && percent < 1 { return "<1%" }
        return "\(Int(percent.rounded()))%"
    }

    var status: Status {
        if isOverBudget { return .overBudget }
        if progress >= Self.nearLimitThreshold { return .nearLimit }
        return .onTrack
    }
}
