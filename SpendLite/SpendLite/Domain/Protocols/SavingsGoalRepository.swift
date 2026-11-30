//
//  SavingsGoalRepository.swift
//  SpendLite
//

import Foundation
import Combine

protocol SavingsGoalRepository {
    /// All goals, oldest first, emitted now and after every change.
    var goalsPublisher: AnyPublisher<[SavingsGoal], Never> { get }

    func add(_ goal: SavingsGoal) -> AnyPublisher<Void, Error>
    /// Saves a new name, target, date or icon. Money already saved is unchanged.
    func update(_ goal: SavingsGoal) -> AnyPublisher<Void, Error>
    /// Deletes the goal. Its savings entries stay in history (and in past budgets).
    func delete(id: UUID) -> AnyPublisher<Void, Error>
}
