//
//  Debt.swift
//  SpendLite
//

import Foundation

/// Money owed: a credit card, a loan, money borrowed from someone.
///
/// - Spending "paid from" a debt is stored as a normal expense with `sourceID` = the debt's id:
///   it counts in the budget and Insights like any spending, but not against an income.
/// - Paying it back is a `DebtPayment` from an income: it lowers the debt and that income's
///   Available, and is *not* spending (the spending was already counted).
struct Debt: Identifiable, Equatable, Hashable {
    let id: UUID
    var name: String
    /// Already owed when it was added (e.g. the card's current balance).
    var startingBalance: Double
    var createdAt: Date

    init(id: UUID = UUID(), name: String, startingBalance: Double = 0, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.startingBalance = startingBalance
        self.createdAt = createdAt
    }
}

/// A repayment, from an income (or not set).
struct DebtPayment: Identifiable, Equatable {
    let id: UUID
    var debtID: UUID
    var amount: Double
    var date: Date
    var sourceID: UUID?

    init(id: UUID = UUID(), debtID: UUID, amount: Double, date: Date = .now, sourceID: UUID? = nil) {
        self.id = id
        self.debtID = debtID
        self.amount = amount
        self.date = date
        self.sourceID = sourceID
    }
}

/// Where a debt stands.
struct DebtSummary: Equatable {
    let debt: Debt
    /// Spending paid from this debt, newest first.
    let charges: [ExpenseItem]
    /// Repayments, newest first.
    let payments: [DebtPayment]

    static func make(debt: Debt, expenses: [ExpenseItem], payments: [DebtPayment]) -> DebtSummary {
        DebtSummary(
            debt: debt,
            charges: expenses.filter { $0.sourceID == debt.id }.sorted { $0.date > $1.date },
            payments: payments.filter { $0.debtID == debt.id }.sorted { $0.date > $1.date })
    }

    var charged: Double { charges.reduce(0) { $0 + $1.amount } }
    var paid: Double { payments.reduce(0) { $0 + $1.amount } }
    /// What's still owed (never shown below zero; overpaying just means it's paid off).
    var owed: Double { max(0, debt.startingBalance + charged - paid) }
    var isPaidOff: Bool { owed < 0.005 && (debt.startingBalance + charged) > 0 }
}
