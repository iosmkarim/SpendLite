//
//  IncomeStore.swift
//  SpendLite
//

import Foundation
import CoreData
import Combine

/// Income sources and the payments logged for them, stored in Core Data.
/// Shared app-wide (environment object) so any form can offer "Paid from".
final class IncomeStore: ObservableObject {

    @Published private(set) var sources: [IncomeSource] = []
    @Published private(set) var entries: [IncomeEntry] = []
    @Published var errorMessage: String?

    /// Remembered so "Paid from" starts on the income used last time.
    static let lastUsedKey = "income.lastUsedSourceID"

    private let stack: CoreDataStack
    private let defaults: UserDefaults
    private var cancellables = Set<AnyCancellable>()

    init(stack: CoreDataStack, defaults: UserDefaults) {
        self.stack = stack
        self.defaults = defaults
        reload()
        NotificationCenter.default
            .publisher(for: NSManagedObjectContext.didSaveObjectsNotification, object: stack.viewContext)
            .sink { [weak self] _ in self?.reload() }
            .store(in: &cancellables)
    }

    // MARK: - Picking a source

    /// "Paid from" is only asked when there's more than one income.
    var needsPicker: Bool { sources.count > 1 }

    /// The income a new expense or deposit starts on: the last one used, else the first.
    var defaultSourceID: UUID? {
        if let raw = defaults.string(forKey: Self.lastUsedKey), let id = UUID(uuidString: raw),
           sources.contains(where: { $0.id == id }) {
            return id
        }
        return sources.first?.id
    }

    func remember(_ id: UUID?) {
        guard let id else { return }
        defaults.set(id.uuidString, forKey: Self.lastUsedKey)
    }

    func source(_ id: UUID?) -> IncomeSource? {
        guard let id else { return nil }
        return sources.first { $0.id == id }
    }

    /// Which income an expense counts against: its own, or the only income when there's one.
    func effectiveSource(of item: ExpenseItem) -> IncomeSource? {
        effectiveSource(ofSourceID: item.sourceID)
    }

    /// The income a recorded source id means: that income, or the only income when none was recorded.
    func effectiveSource(ofSourceID id: UUID?) -> IncomeSource? {
        if let own = source(id) { return own }
        return sources.count == 1 && id == nil ? sources[0] : nil
    }

    // MARK: - Sources

    func save(_ source: IncomeSource) {
        perform { context in
            let object = try Self.object("IncomeSource", id: source.id, in: context) ?? Self.insert("IncomeSource", into: context)
            object.setValue(source.id, forKey: "id")
            object.setValue(source.name, forKey: "name")
            object.setValue(source.createdAt, forKey: "createdAt")
        }
    }

    /// Deletes the income and its logged payments. Expenses paid from it stay (without a source).
    func delete(_ source: IncomeSource) {
        perform { context in
            if let object = try Self.object("IncomeSource", id: source.id, in: context) { context.delete(object) }
            let request = NSFetchRequest<NSManagedObject>(entityName: "IncomeEntry")
            request.predicate = NSPredicate(format: "sourceID == %@", source.id as CVarArg)
            try context.fetch(request).forEach(context.delete)
        }
    }

    // MARK: - Payments

    func save(_ entry: IncomeEntry) {
        perform { context in
            let object = try Self.object("IncomeEntry", id: entry.id, in: context) ?? Self.insert("IncomeEntry", into: context)
            object.setValue(entry.id, forKey: "id")
            object.setValue(entry.sourceID, forKey: "sourceID")
            object.setValue(entry.amount, forKey: "amount")
            object.setValue(entry.date, forKey: "date")
            object.setValue(entry.note, forKey: "note")
        }
    }

    func delete(_ entry: IncomeEntry) {
        perform { context in
            if let object = try Self.object("IncomeEntry", id: entry.id, in: context) { context.delete(object) }
        }
    }

    func entries(for sourceID: UUID) -> [IncomeEntry] {
        entries.filter { $0.sourceID == sourceID }
    }

    // MARK: - Core Data

    private func perform(_ change: @escaping (NSManagedObjectContext) throws -> Void) {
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
        let sourceRequest = NSFetchRequest<NSManagedObject>(entityName: "IncomeSource")
        sourceRequest.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]
        sources = ((try? context.fetch(sourceRequest)) ?? []).compactMap { object in
            guard let id = object.value(forKey: "id") as? UUID, let name = object.value(forKey: "name") as? String
            else { return nil }
            return IncomeSource(id: id, name: name, createdAt: (object.value(forKey: "createdAt") as? Date) ?? .now)
        }
        let entryRequest = NSFetchRequest<NSManagedObject>(entityName: "IncomeEntry")
        entryRequest.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false)]
        entries = ((try? context.fetch(entryRequest)) ?? []).compactMap { object in
            guard let id = object.value(forKey: "id") as? UUID,
                  let sourceID = object.value(forKey: "sourceID") as? UUID,
                  let date = object.value(forKey: "date") as? Date else { return nil }
            return IncomeEntry(id: id, sourceID: sourceID, amount: (object.value(forKey: "amount") as? Double) ?? 0,
                               date: date, note: (object.value(forKey: "note") as? String) ?? "")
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
