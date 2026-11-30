//
//  CoreDataSavingsGoalRepository.swift
//  SpendLite
//

import Foundation
import CoreData
import Combine

/// Stores savings goals in Core Data. The money in each goal lives in the expense store
/// (entries with `goalID`), so this only keeps the goal itself.
final class CoreDataSavingsGoalRepository: SavingsGoalRepository {

    var goalsPublisher: AnyPublisher<[SavingsGoal], Never> { subject.eraseToAnyPublisher() }

    private let stack: CoreDataStack
    private let subject = CurrentValueSubject<[SavingsGoal], Never>([])
    private var cancellables = Set<AnyCancellable>()

    private static let entityName = "SavingsGoal"

    enum GoalError: LocalizedError {
        case missingEntity
        case notFound

        var errorDescription: String? {
            switch self {
            case .missingEntity: "Missing SavingsGoal entity"
            case .notFound: "This goal no longer exists."
            }
        }
    }

    init(stack: CoreDataStack) {
        self.stack = stack
        subject.send(fetchAll())
        NotificationCenter.default
            .publisher(for: NSManagedObjectContext.didSaveObjectsNotification, object: stack.viewContext)
            .sink { [weak self] _ in
                guard let self else { return }
                self.subject.send(self.fetchAll())
            }
            .store(in: &cancellables)
    }

    func add(_ goal: SavingsGoal) -> AnyPublisher<Void, Error> {
        perform { context in
            guard let entity = NSEntityDescription.entity(forEntityName: Self.entityName, in: context) else {
                throw GoalError.missingEntity
            }
            Self.apply(goal, to: NSManagedObject(entity: entity, insertInto: context))
        }
    }

    func update(_ goal: SavingsGoal) -> AnyPublisher<Void, Error> {
        perform { context in
            guard let object = try Self.object(withID: goal.id, in: context) else { throw GoalError.notFound }
            Self.apply(goal, to: object)
        }
    }

    func delete(id: UUID) -> AnyPublisher<Void, Error> {
        perform { context in
            if let object = try Self.object(withID: id, in: context) { context.delete(object) }
        }
    }

    // MARK: - Core Data helpers

    private func perform(_ change: @escaping (NSManagedObjectContext) throws -> Void) -> AnyPublisher<Void, Error> {
        let context = stack.viewContext
        return Future<Void, Error> { promise in
            context.perform {
                do {
                    try change(context)
                    if context.hasChanges { try context.save() }
                    promise(.success(()))
                } catch {
                    context.rollback()
                    promise(.failure(error))
                }
            }
        }
        .eraseToAnyPublisher()
    }

    private func fetchAll() -> [SavingsGoal] {
        let request = NSFetchRequest<NSManagedObject>(entityName: Self.entityName)
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]
        return ((try? stack.viewContext.fetch(request)) ?? []).compactMap(Self.goal(from:))
    }

    private static func object(withID id: UUID, in context: NSManagedObjectContext) throws -> NSManagedObject? {
        let request = NSFetchRequest<NSManagedObject>(entityName: entityName)
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private static func apply(_ goal: SavingsGoal, to object: NSManagedObject) {
        object.setValue(goal.id, forKey: "id")
        object.setValue(goal.name, forKey: "name")
        object.setValue(goal.target, forKey: "target")
        object.setValue(goal.targetDate, forKey: "targetDate")
        object.setValue(goal.icon, forKey: "icon")
        object.setValue(goal.createdAt, forKey: "createdAt")
    }

    private static func goal(from object: NSManagedObject) -> SavingsGoal? {
        guard let id = object.value(forKey: "id") as? UUID,
              let name = object.value(forKey: "name") as? String else { return nil }
        return SavingsGoal(
            id: id,
            name: name,
            target: (object.value(forKey: "target") as? Double) ?? 0,
            targetDate: object.value(forKey: "targetDate") as? Date,
            icon: (object.value(forKey: "icon") as? String) ?? SavingsGoal.icons[0],
            createdAt: (object.value(forKey: "createdAt") as? Date) ?? .now
        )
    }
}
