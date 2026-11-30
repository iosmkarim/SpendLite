//
//  Income.swift
//  SpendLite
//

import Foundation

/// Where money comes from ("Job", "Freelance"). Nothing happens automatically:
/// the user logs what they receive and picks the source when money goes out.
struct IncomeSource: Identifiable, Equatable, Hashable {
    let id: UUID
    var name: String
    var createdAt: Date

    init(id: UUID = UUID(), name: String, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

/// Money received from a source, logged by hand.
struct IncomeEntry: Identifiable, Equatable {
    let id: UUID
    var sourceID: UUID
    var amount: Double
    var date: Date
    var note: String

    init(id: UUID = UUID(), sourceID: UUID, amount: Double, date: Date = .now, note: String = "") {
        self.id = id
        self.sourceID = sourceID
        self.amount = amount
        self.date = date
        self.note = note
    }
}

/// One income's month: what came in, what went out of it, what's left, and what's
/// available once earlier months' leftovers are carried forward.
struct IncomeMonthSummary: Equatable {
    let source: IncomeSource
    let monthStart: Date
    let received: Double
    /// Spending paid from this income.
    let spent: Double
    /// Put into savings goals from this income.
    let toGoals: Double
    /// Taken out of goals back into this income.
    let fromGoals: Double
    /// Net per goal id (deposits minus withdrawals).
    let goals: [UUID: Double]
    /// Paid back to debts (credit card, loans) from this income.
    var toDebts: Double = 0
    /// Everything left from earlier months (after spending and goals), carried into this one.
    let carriedIn: Double

    /// What this month alone left over (can be negative).
    var left: Double { received - spent - toGoals + fromGoals - toDebts }
    /// What's really free to use now: this month plus what earlier months left.
    var available: Double { carriedIn + left }
    /// More went out than this income has had, even counting earlier leftovers.
    var overspent: Double { max(0, -available) }

    /// Builds the summary for the month containing `date`.
    /// `onlySource`: with a single income, expenses without a source count as paid from it.
    static func make(source: IncomeSource, month date: Date, entries: [IncomeEntry], expenses: [ExpenseItem],
                     debtPayments: [DebtPayment] = [], onlySource: Bool,
                     calendar: Calendar = .current) -> IncomeMonthSummary {
        let monthStart = calendar.startOfMonth(for: date)
        let nextMonth = calendar.date(byAdding: .month, value: 1, to: monthStart)!
        let mine = entries.filter { $0.sourceID == source.id && $0.date < nextMonth }
        let outgoing = expenses.filter {
            $0.date < nextMonth && ($0.sourceID == source.id || (onlySource && $0.sourceID == nil))
        }

        func net(_ received: [IncomeEntry], _ items: [ExpenseItem]) -> Double {
            received.reduce(0) { $0 + $1.amount } - items.reduce(0) { $0 + $1.amount }
        }
        let repayments = debtPayments.filter { $0.sourceID == source.id && $0.date < nextMonth }
        let carriedIn = net(mine.filter { $0.date < monthStart }, outgoing.filter { $0.date < monthStart })
            - repayments.filter { $0.date < monthStart }.reduce(0) { $0 + $1.amount }

        let thisMonth = outgoing.filter { $0.date >= monthStart }
        let saving = thisMonth.filter(\.isSaving)
        var goals: [UUID: Double] = [:]
        for item in saving { goals[item.goalID!, default: 0] += item.amount }
        return IncomeMonthSummary(
            source: source,
            monthStart: monthStart,
            received: mine.filter { $0.date >= monthStart }.reduce(0) { $0 + $1.amount },
            spent: thisMonth.filter { !$0.isSaving }.reduce(0) { $0 + $1.amount },
            toGoals: saving.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount },
            fromGoals: saving.filter { $0.amount < 0 }.reduce(0) { $0 - $1.amount },
            goals: goals,
            toDebts: repayments.filter { $0.date >= monthStart }.reduce(0) { $0 + $1.amount },
            carriedIn: carriedIn)
    }

    /// The last `count` months for this income, newest first (for "Left each month").
    static func history(source: IncomeSource, months count: Int, now: Date, entries: [IncomeEntry],
                        expenses: [ExpenseItem], debtPayments: [DebtPayment] = [], onlySource: Bool,
                        calendar: Calendar = .current) -> [IncomeMonthSummary] {
        // From when the income was added, or its earliest logged payment if that's older.
        let start = ([source.createdAt] + entries.filter { $0.sourceID == source.id }.map(\.date)).min()!
        return (0..<count).compactMap { offset in
            calendar.date(byAdding: .month, value: -offset, to: calendar.startOfMonth(for: now))
        }
        .filter { $0 >= calendar.startOfMonth(for: start) }
        .map { make(source: source, month: $0, entries: entries, expenses: expenses, debtPayments: debtPayments,
                    onlySource: onlySource, calendar: calendar) }
    }
}
