//
//  TransactionRowView.swift
//  SpendLite
//

import SwiftUI

/// One expense as a card: category icon, title, category pill, date and amount.
/// Shared by Home's Recent Transactions and the Transactions tab so they look the same.
struct TransactionRowView: View {
    let item : ExpenseItem
    
    private var category: ExpenseCategory { item.categoryKind }

    // Savings entries (money put into / taken out of a goal) get their own look.
    private var icon: String { item.isSaving ? "banknote.fill" : category.systemImage }
    private var color: Color { item.isSaving ? .savings : category.color }
    private var pill: String {
        guard item.isSaving else { return category.name }
        return item.amount >= 0 ? "Saved" : "Withdrawn"
    }
    private var spokenAmount: String {
        guard item.isSaving else { return "spent \(item.amount.asCurrency())" }
        return item.amount >= 0 ? "saved \(item.amount.asCurrency())" : "took out \((-item.amount).asCurrency())"
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .iconTile(color)

            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Text(pill)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(color.opacity(0.12))
                        .clipShape(Capsule())

                    Text(ExpenseDate.label(for: item.date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if item.isRecurring {
                        // Added automatically by a recurring expense.
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.brand)
                    }
                }
            }
            
            Spacer()
            
            // Let the formatter place the minus sign (locale-correct, e.g. "-$5.40").
            Text((-item.amount).asCurrency())
                .font(.headline)
                .foregroundStyle(item.isSaving ? Color.savings : Color.primary)
        }
        .padding(14)
        .cardStyle()
        // One VoiceOver stop per row: "Coffee, Food, Today, 9:41 AM, spent $4.75"
        // (instead of separate stops and "minus 4 dollars 75").
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(item.title), \(pill), \(ExpenseDate.label(for: item.date)), \(spokenAmount)\(item.isRecurring ? ", recurring" : "")"
        )
    }
}
