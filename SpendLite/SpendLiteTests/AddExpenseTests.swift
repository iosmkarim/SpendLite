//
//  AddExpenseTests.swift
//  SpendLiteTests
//

import Testing
import Foundation
import Combine
@testable import SpendLite

@MainActor
struct AddExpenseTests {

    // MARK: - Repository

    @Test func addExpenseSavesAndPublishesNewList() async throws {
        let repo = CoreDataExpenseRepository(stack: CoreDataStack(inMemory: true))
        let item = ExpenseItem(id: UUID(), date: .now, title: "Lunch", amount: 12.5, category: "Food")

        try await awaitCompletion(repo.addExpense(item))

        let latest = try await firstValue(repo.expensesPublisher)
        #expect(latest == [item])
    }

    @Test func newestExpenseComesFirst() async throws {
        let repo = CoreDataExpenseRepository(stack: CoreDataStack(inMemory: true))
        let older = ExpenseItem(id: UUID(), date: .now.addingTimeInterval(-3600), title: "Bus", amount: 2, category: "Transport")
        let newer = ExpenseItem(id: UUID(), date: .now, title: "Coffee", amount: 4, category: "Food")

        try await awaitCompletion(repo.addExpense(older))
        try await awaitCompletion(repo.addExpense(newer))

        let latest = try await firstValue(repo.expensesPublisher)
        #expect(latest.map(\.title) == ["Coffee", "Bus"])
    }

    // MARK: - View model

    @Test func viewModelSavesFormInput() async throws {
        let repo = CoreDataExpenseRepository(stack: CoreDataStack(inMemory: true))
        let vm = AddExpenseViewModel(expenses: repo)

        await withCheckedContinuation { done in
            vm.save(amount: Decimal(string: "1250.50")!, description: "  New shoes  ", category: "Shopping", date: .now) {
                done.resume()
            }
        }

        let saved = try #require(try await firstValue(repo.expensesPublisher).first)
        #expect(saved.title == "New shoes")
        #expect(saved.amount == 1250.50)
        #expect(saved.category == "Shopping")
        #expect(vm.isSaving == false)
        #expect(vm.errorMessage == nil)
    }

    @Test func blankDescriptionAndNoCategoryStillSave() async throws {
        let repo = CoreDataExpenseRepository(stack: CoreDataStack(inMemory: true))
        let vm = AddExpenseViewModel(expenses: repo)

        await withCheckedContinuation { done in
            vm.save(amount: 3, description: "   ", category: nil, date: .now) { done.resume() }
        }

        let saved = try #require(try await firstValue(repo.expensesPublisher).first)
        #expect(saved.title == "Other")
        #expect(saved.category == "Other")
    }

    // MARK: - Save only when something changed

    @Test func editingStartsWithNothingToSave() throws {
        let day = Date(timeIntervalSince1970: 1_780_000_000)
        let source = UUID()
        let item = ExpenseItem(id: UUID(), date: day, title: "Lunch", amount: 7.25, category: "Food", sourceID: source)
        let vm = AddExpenseViewModel(expenses: CoreDataExpenseRepository(stack: CoreDataStack(inMemory: true)), editing: item)
        func changed(amount: Decimal? = Decimal(string: "7.25"), description: String = "Lunch",
                     category: ExpenseCategory? = .food, date: Date? = nil, sourceID: UUID?? = nil) -> Bool {
            vm.hasChanges(amount: amount, description: description, category: category,
                          date: date ?? day, sourceID: sourceID ?? source)
        }

        #expect(!changed(), "Opening an expense to edit has nothing new to save")
        #expect(!changed(description: " Lunch  "), "Extra spaces aren't a change")
        #expect(!changed(date: day.addingTimeInterval(60)), "Same day")
        #expect(!changed(amount: Decimal(string: "7.250")), "Same amount typed differently")

        #expect(changed(amount: 9))
        #expect(changed(amount: nil))
        #expect(changed(description: "Dinner"))
        #expect(changed(category: .fun))
        #expect(changed(date: day.addingTimeInterval(86_400 * 2)))
        #expect(changed(sourceID: .some(nil)))
        #expect(changed(sourceID: .some(UUID())))
    }

    @Test func blankDescriptionAndOldCategoryNamesArentChanges() {
        // Saved with no description by an older build: title and category are the old name.
        let item = ExpenseItem(id: UUID(), date: .now, title: "Food & Drink", amount: 3, category: "Food & Drink")
        let vm = AddExpenseViewModel(expenses: CoreDataExpenseRepository(stack: CoreDataStack(inMemory: true)), editing: item)
        #expect(!vm.hasChanges(amount: 3, description: AddExpenseViewModel.descriptionText(for: item),
                               category: item.categoryKind, date: item.date, sourceID: nil))
    }

    @Test func addingAlwaysCountsAsAChange() {
        let vm = AddExpenseViewModel(expenses: CoreDataExpenseRepository(stack: CoreDataStack(inMemory: true)))
        #expect(vm.hasChanges(amount: 5, description: "", category: nil, date: .now, sourceID: nil))
    }

    // MARK: - Helpers

    private func awaitCompletion(_ publisher: AnyPublisher<Void, Error>) async throws {
        var cancellable: AnyCancellable?
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            cancellable = publisher.sink { completion in
                if case .failure(let error) = completion { cont.resume(throwing: error) }
            } receiveValue: { cont.resume() }
        }
        cancellable?.cancel()
    }

    private func firstValue<T>(_ publisher: AnyPublisher<T, Never>) async throws -> T {
        for await value in publisher.values { return value }
        throw CancellationError()
    }
}
