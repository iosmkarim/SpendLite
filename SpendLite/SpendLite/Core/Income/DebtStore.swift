//
//  DebtStore.swift
//  SpendLite
//

import Foundation
import CoreData
import Combine

/// Debts and their repayments, stored in Core Data. Shared app-wide (environment object)
/// so "Paid From" can offer a credit card or loan.
final class DebtStore: ObservableObject {

    @Published private(set) var debts: [Debt] = []
    @Published private(set) var payments: [DebtPayment] = []
    @Published var errorMessage: String?

    private let stack: CoreDataStack
    private var cancellables = Set<AnyCancellable>()

    init(stack: CoreDataStack) {
        self.stack = stack
        reload()
        NotificationCenter.default
            .publisher(for: NSManagedObjectContext.didSaveObjectsNotification, object: stack.viewContext)
            .sink { [weak self] _ in self?.reload() }
            .store(in: &cancellables)
    }

    func debt(_ id: UUID?) -> Debt? {
        guard let id else { return nil }
        return debts.first { $0.id == id }
    }

    // MARK: - Debts

    func save(_ debt: Debt) {
        perform { context in
            let object = try Self.object("Debt", id: debt.id, in: context) ?? Self.insert("Debt", into: context)
            object.setValue(debt.id, forKey: "id")
            object.setValue(debt.name, forKey: "name")
            object.setValue(debt.startingBalance, forKey: "startingBalance")
            object.setValue(debt.createdAt, forKey: "createdAt")
        }
    }

    /// Deletes the debt and its repayments. Spending paid from it stays (without a source).
    func delete(_ debt: Debt) {
        perform { context in
            if let object = try Self.object("Debt", id: debt.id, in: context) { context.delete(object) }
            let request = NSFetchRequest<NSManagedObject>(entityName: "DebtPayment")
            request.predicate = NSPredicate(format: "debtID == %@", debt.id as CVarArg)
            try context.fetch(request).forEach(context.delete)
        }
    }

    // MARK: - Repayments

    func save(_ payment: DebtPayment) {
        perform { context in
            let object = try Self.object("DebtPayment", id: payment.id, in: context) ?? Self.insert("DebtPayment", into: context)
            object.setValue(payment.id, forKey: "id")
            object.setValue(payment.debtID, forKey: "debtID")
            object.setValue(payment.amount, forKey: "amount")
            object.setValue(payment.date, forKey: "date")
            object.setValue(payment.sourceID, forKey: "sourceID")
        }
    }

    func delete(_ payment: DebtPayment) {
        perform { context in
            if let object = try Self.object("DebtPayment", id: payment.id, in: context) { context.delete(object) }
        }
    }

    // MARK: - Core Data

    private func perform(_ change: (NSManagedObjectContext) throws -> Void) {
        let context = stack.viewContext
        do {
            try change(context)
            if context.hasChanges { try context.save() }
        } catch {
            context.rollback()
            errorMessage = error.localizedDescription
        }
    }

    private func reload() {
        let context = stack.viewContext
        let debtRequest = NSFetchRequest<NSManagedObject>(entityName: "Debt")
        debtRequest.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]
        debts = ((try? context.fetch(debtRequest)) ?? []).compactMap { object in
            guard let id = object.value(forKey: "id") as? UUID, let name = object.value(forKey: "name") as? String
            else { return nil }
            return Debt(id: id, name: name, startingBalance: (object.value(forKey: "startingBalance") as? Double) ?? 0,
                        createdAt: (object.value(forKey: "createdAt") as? Date) ?? .now)
        }
        let paymentRequest = NSFetchRequest<NSManagedObject>(entityName: "DebtPayment")
        paymentRequest.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
        payments = ((try? context.fetch(paymentRequest)) ?? []).compactMap { object in
            guard let id = object.value(forKey: "id") as? UUID,
                  let debtID = object.value(forKey: "debtID") as? UUID,
                  let date = object.value(forKey: "date") as? Date else { return nil }
            return DebtPayment(id: id, debtID: debtID, amount: (object.value(forKey: "amount") as? Double) ?? 0,
                               date: date, sourceID: object.value(forKey: "sourceID") as? UUID)
        }
    }

    private static func object(_ entity: String, id: UUID, in context: NSManagedObjectContext) throws -> NSManagedObject? {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private static func insert(_ entity: String, into context: NSManagedObjectContext) -> NSManagedObject {
        NSManagedObject(entity: NSEntityDescription.entity(forEntityName: entity, in: context)!, insertInto: context)
    }
}
