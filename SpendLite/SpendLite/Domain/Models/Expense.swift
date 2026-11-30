//
//  Expense.swift
//  SpendLite
//
//  Created by Md Rezaul Karim on 1/23/26.
//

import Foundation

struct ExpenseItem: Identifiable, Equatable {
    let id: UUID
    let date: Date
    let title: String
    let amount: Double
    let category: String
    /// The recurring expense that created this one, or nil if it was added by hand.
    var recurringID: UUID? = nil
    /// Set when this is money put into (positive) or taken out of (negative) a savings goal.
    /// Savings count against the monthly budget but aren't spending, so Insights and
    /// category budgets leave them out.
    var goalID: UUID? = nil
    /// The income this was paid from (or, for savings, came from / went back to). Nil = not set.
    var sourceID: UUID? = nil

    var isRecurring: Bool { recurringID != nil }
    var isSaving: Bool { goalID != nil }
}
