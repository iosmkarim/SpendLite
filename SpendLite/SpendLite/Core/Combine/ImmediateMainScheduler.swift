//
//  ImmediateMainScheduler.swift
//  SpendLite
//

import Foundation
import Combine

/// Like `DispatchQueue.main`, but runs right away when already on the main thread.
///
/// `receive(on: ImmediateMainScheduler.shared)` always waits for the next run-loop turn, even for a
/// value that's already available. Screens would then draw once with empty data (Home
/// showed "no expenses yet" for a split second at launch) before the real data arrived.
/// With this, the stored data is in place before the first frame.
nonisolated struct ImmediateMainScheduler: Scheduler {
    typealias SchedulerTimeType = DispatchQueue.SchedulerTimeType
    typealias SchedulerOptions = DispatchQueue.SchedulerOptions

    static let shared = ImmediateMainScheduler()

    var now: SchedulerTimeType { DispatchQueue.main.now }
    var minimumTolerance: SchedulerTimeType.Stride { DispatchQueue.main.minimumTolerance }

    func schedule(options: SchedulerOptions?, _ action: @escaping () -> Void) {
        if Thread.isMainThread {
            action()
        } else {
            DispatchQueue.main.schedule(options: options, action)
        }
    }

    func schedule(after date: SchedulerTimeType, tolerance: SchedulerTimeType.Stride,
                  options: SchedulerOptions?, _ action: @escaping () -> Void) {
        DispatchQueue.main.schedule(after: date, tolerance: tolerance, options: options, action)
    }

    func schedule(after date: SchedulerTimeType, interval: SchedulerTimeType.Stride,
                  tolerance: SchedulerTimeType.Stride, options: SchedulerOptions?,
                  _ action: @escaping () -> Void) -> Cancellable {
        DispatchQueue.main.schedule(after: date, interval: interval, tolerance: tolerance, options: options, action)
    }
}
