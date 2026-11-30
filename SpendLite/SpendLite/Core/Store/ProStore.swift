//
//  ProStore.swift
//  SpendLite
//

import Foundation
import Combine

/// Whether this user has SpendLite Pro, and buying / restoring it.
///
/// Pro unlocks: receipt scan, more than `freeRecurringLimit` recurring expenses,
/// more than `freeGoalLimit` savings goals, more than `freeIncomeLimit` income sources or `freeDebtLimit` debts, and the medium + Lock Screen widgets. Everything else is free.
final class ProStore: ObservableObject {

    /// Free users can have this many recurring expenses.
    static let freeRecurringLimit = 3
    /// Free users can have this many savings goals.
    static let freeGoalLimit = 1
    /// Free users can track this many income sources.
    static let freeIncomeLimit = 1
    /// Free users can track this many debts.
    static let freeDebtLimit = 1
    /// Remembered so Pro features don't flash "locked" at launch while StoreKit answers.
    static let cachedKey = "pro.isPro"

    @Published private(set) var isPro: Bool
    @Published private(set) var price: String?
    @Published private(set) var isWorking = false
    /// A message to show after buy/restore (e.g. "Waiting for approval", or an error).
    @Published var message: String?

    /// Called whenever `isPro` changes (e.g. to update the widget).
    var onChange: ((Bool) -> Void)?

    private let service: PurchaseService
    private let defaults: UserDefaults
    private var updatesTask: Task<Void, Never>?
    /// What the App Store says (cached). `isPro` can also be forced on in debug builds.
    private var purchased: Bool

    init(service: PurchaseService, defaults: UserDefaults) {
        self.service = service
        self.defaults = defaults
        purchased = defaults.bool(forKey: Self.cachedKey)
        isPro = purchased
        #if DEBUG
        isPro = purchased || defaults.bool(forKey: Self.debugForceProKey)
        #endif
        updatesTask = service.observeChanges { [weak self] owns in self?.set(owns) }
    }

    #if DEBUG
    static let debugForceProKey = "debug.forcePro"

    /// Debug builds only (Settings → Developer): unlock Pro without buying, for testing.
    var debugForcePro: Bool {
        get { defaults.bool(forKey: Self.debugForceProKey) }
        set {
            defaults.set(newValue, forKey: Self.debugForceProKey)
            publish(force: false)
        }
    }
    #endif

    private var effectiveIsPro: Bool {
        #if DEBUG
        return purchased || debugForcePro
        #else
        return purchased
        #endif
    }

    deinit { updatesTask?.cancel() }

    /// Checks ownership with the App Store and loads the localized price.
    func refresh() async {
        set(await service.ownsPro())
        if price == nil { price = await service.displayPrice() }
    }

    func buy() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            switch try await service.purchase() {
            case .purchased:
                set(true)
                message = nil
            case .pending:
                message = "Your purchase is waiting for approval. Pro unlocks as soon as it's approved."
            case .cancelled:
                break
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await service.restore()
            let owns = await service.ownsPro()
            set(owns)
            message = owns ? nil : "No SpendLite Pro purchase was found for this Apple Account."
        } catch {
            message = error.localizedDescription
        }
    }

    // MARK: - Limits

    /// True when a free user already has their one debt.
    func debtLimitReached(currentCount: Int) -> Bool {
        !isPro && currentCount >= Self.freeDebtLimit
    }

    /// True when a free user already has their one income source.
    func incomeLimitReached(currentCount: Int) -> Bool {
        !isPro && currentCount >= Self.freeIncomeLimit
    }

    /// True when a free user already has their one savings goal.
    func goalLimitReached(currentCount: Int) -> Bool {
        !isPro && currentCount >= Self.freeGoalLimit
    }

    /// True when a free user has used up their recurring expenses.
    func recurringLimitReached(currentCount: Int) -> Bool {
        !isPro && currentCount >= Self.freeRecurringLimit
    }

    private func set(_ owns: Bool) {
        let firstAnswer = defaults.object(forKey: Self.cachedKey) == nil
        purchased = owns
        defaults.set(owns, forKey: Self.cachedKey)
        publish(force: firstAnswer)
    }

    /// Updates `isPro` (and the widget) when it changed, or always on the first App Store answer.
    private func publish(force: Bool) {
        let value = effectiveIsPro
        guard value != isPro || force else { return }
        isPro = value
        onChange?(value)
    }
}
