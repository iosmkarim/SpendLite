//
//  DemoData.swift
//  SpendLite
//

#if DEBUG
import Foundation
import Combine

/// Debug builds only: realistic data for manual testing and App Store screenshots.
/// Three months of spending, two incomes, goals funded from both, a credit card and subscriptions.
enum DemoData {

    static func load(into container: AppContainer, now: Date = .now, calendar: Calendar = .current) async throws {
        let monthStart = calendar.startOfMonth(for: now)
        func day(_ monthsAgo: Int, _ day: Int, hour: Int = 12) -> Date? {
            guard let month = calendar.date(byAdding: .month, value: -monthsAgo, to: monthStart),
                  let date = calendar.date(byAdding: DateComponents(day: day - 1, hour: hour), to: month),
                  date <= now else { return nil }
            return date
        }

        container.budget.setMonthlyBudget(5500)

        // Incomes
        let salary = IncomeSource(name: "Salary", createdAt: day(2, 1, hour: 8)!)
        let freelance = IncomeSource(name: "Freelance", createdAt: day(2, 1, hour: 8)!)
        container.income.save(salary)
        container.income.save(freelance)
        for monthsAgo in 0...2 {
            if let date = day(monthsAgo, 1, hour: 9) {
                container.income.save(IncomeEntry(sourceID: salary.id, amount: 5000, date: date, note: "Paycheck"))
            }
        }
        for (monthsAgo, dayOfMonth, amount) in [(2, 14, 1200.0), (1, 12, 800.0), (0, 10, 1000.0)] {
            if let date = day(monthsAgo, dayOfMonth) {
                container.income.save(IncomeEntry(sourceID: freelance.id, amount: amount, date: date, note: "Client project"))
            }
        }

        // Credit card
        let card = Debt(name: "Credit card", startingBalance: 450, createdAt: day(2, 1, hour: 8)!)
        container.debts.save(card)

        // Spending: (title, category, amount, day of month, paid from)
        let month: [(String, ExpenseCategory, Double, Int, UUID)] = [
            ("Rent", .home, 1600, 1, salary.id), ("Groceries", .food, 86.40, 2, salary.id), ("Coffee", .food, 4.75, 3, salary.id),
            ("Metro card", .transport, 33.00, 3, salary.id), ("Dinner out", .food, 58.20, 5, freelance.id),
            ("Electric bill", .home, 92.15, 6, salary.id), ("Movie night", .fun, 24.00, 7, freelance.id),
            ("Groceries", .food, 112.30, 9, salary.id), ("Pharmacy", .health, 18.60, 10, salary.id),
            ("Sneakers", .shopping, 129.99, 11, card.id), ("Gas", .transport, 48.00, 12, salary.id),
            ("Online course", .education, 49.00, 13, freelance.id), ("Lunch", .food, 15.80, 15, salary.id),
            ("Concert tickets", .fun, 95.00, 17, card.id), ("Groceries", .food, 97.45, 18, salary.id),
            ("Taxi", .transport, 21.30, 20, salary.id), ("Home supplies", .home, 64.25, 22, card.id),
            ("Coffee", .food, 5.25, 24, salary.id), ("Gift", .shopping, 45.00, 26, freelance.id),
        ]
        for monthsAgo in 0...2 {
            for (index, (title, category, amount, dayOfMonth, source)) in month.enumerated() {
                // Vary amounts a little month to month.
                let scale = title == "Rent" ? 1 : 1 + Double((index + monthsAgo * 3) % 5 - 2) * 0.06
                guard let date = day(monthsAgo, dayOfMonth, hour: 10 + index % 9) else { continue }
                try await container.expenses.addExpense(ExpenseItem(
                    id: UUID(), date: date, title: title, amount: (amount * scale * 100).rounded() / 100,
                    category: category.rawValue, sourceID: source)).firstValue()
            }
        }

        // Card repayment last month, from Salary.
        if let date = day(1, 25) {
            container.debts.save(DebtPayment(debtID: card.id, amount: 300, date: date, sourceID: salary.id))
        }

        // Goals, funded by hand from both incomes.
        let investment = SavingsGoal(name: "Investment", target: 10_000, icon: "banknote.fill", createdAt: day(2, 1, hour: 8)!)
        let autoRepair = SavingsGoal(name: "Auto repair", target: 2000, icon: "car.fill", createdAt: day(2, 1, hour: 8)!)
        let rainyDay = SavingsGoal(name: "Rainy day", target: 5000,
                                   targetDate: calendar.date(byAdding: .month, value: 12, to: monthStart),
                                   icon: "cross.case.fill", createdAt: day(2, 1, hour: 8)!)
        for goal in [investment, autoRepair, rainyDay] {
            try await container.goals.add(goal).firstValue()
        }
        let deposits: [(SavingsGoal, Double, Int, UUID)] = [
            (investment, 800, 15, freelance.id), (autoRepair, 300, 2, salary.id), (rainyDay, 200, 2, salary.id),
        ]
        for monthsAgo in 0...2 {
            for (goal, amount, dayOfMonth, source) in deposits {
                guard let date = day(monthsAgo, dayOfMonth, hour: 18) else { continue }
                try await container.expenses.addExpense(ExpenseItem(
                    id: UUID(), date: date, title: goal.name, amount: amount,
                    category: SavingsGoal.categoryName, goalID: goal.id, sourceID: source)).firstValue()
            }
        }

        // Subscriptions (recurring adds each month's charge itself).
        for (title, amount, category) in [("Netflix", 15.49, ExpenseCategory.fun), ("Gym", 39.99, .health)] {
            guard let start = day(2, 4) else { continue }
            try await container.recurring.add(
                RecurringExpense(title: title, amount: amount, category: category.rawValue, frequency: .monthly, startDate: start),
                now: now).firstValue()
        }
    }

    /// Removes expenses, goals, incomes, debts and recurring expenses. The budget and settings stay.
    static func eraseAll(in container: AppContainer) async throws {
        for rule in await container.recurring.recurringPublisher.firstValue() {
            try await container.recurring.delete(id: rule.id).firstValue()
        }
        for goal in await container.goals.goalsPublisher.firstValue() {
            try await container.goals.delete(id: goal.id).firstValue()
        }
        container.income.sources.forEach(container.income.delete)
        container.debts.debts.forEach(container.debts.delete)
        try await container.expenses.deleteAllExpenses().firstValue()
    }
}
#endif
