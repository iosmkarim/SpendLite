//
//  GoalScreens.swift
//  SpendLite
//

import SwiftUI

/// Screens pushed from Home: all goals, and one goal.
enum GoalRoute: Hashable {
    case list
    case detail(UUID)
}

/// What the goals screens present: the goal form, Add money / Take out, or the Pro screen.
enum GoalSheet: Identifiable {
    case create
    case edit(SavingsGoal)
    case money(SavingsGoal, withdraw: Bool)
    case paywall

    var id: String {
        switch self {
        case .create: "create"
        case .edit(let goal): "edit-\(goal.id)"
        case .money(let goal, let withdraw): "money-\(goal.id)-\(withdraw)"
        case .paywall: "paywall"
        }
    }
}

/// Presents a `GoalSheet` with everything it needs.
private struct GoalSheetModifier: ViewModifier {
    @Binding var sheet: GoalSheet?
    @ObservedObject var viewModel: GoalsViewModel
    @EnvironmentObject private var pro: ProStore

    func body(content: Content) -> some View {
        content.sheet(item: $sheet) { sheet in
            switch sheet {
            case .create:
                NavigationStack { GoalEditView { viewModel.save($0, isNew: true) } }
            case .edit(let goal):
                NavigationStack { GoalEditView(existing: goal) { viewModel.save($0, isNew: false) } }
            case .money(let goal, let withdraw):
                NavigationStack {
                    MoveMoneyView(goal: goal, withdraw: withdraw) { amount, date, sourceID in
                        viewModel.move(amount, goal: goal, withdraw: withdraw, date: date, sourceID: sourceID)
                    }
                }
                .presentationDetents([.medium, .large])
            case .paywall:
                ProPaywallView(pro: pro)
            }
        }
    }
}

extension View {
    func goalSheets(_ sheet: Binding<GoalSheet?>, viewModel: GoalsViewModel) -> some View {
        modifier(GoalSheetModifier(sheet: sheet, viewModel: viewModel))
    }
}

// MARK: - A goal as a card

struct GoalCardView: View {
    let progress: GoalProgress

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: progress.goal.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.savings)
                    .iconTile(.savings)
                VStack(alignment: .leading, spacing: 2) {
                    Text(progress.goal.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text("\(progress.saved.asCurrency()) of \(progress.goal.target.asCurrency())")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(progress.percentLabel)
                    .font(.headline)
                    .foregroundStyle(Color.savings)
            }
            ProgressView(value: progress.fraction)
                .tint(.savings)
            Text(progress.forecast)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .cardStyle()
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(progress.goal.name): \(progress.saved.asCurrency()) of \(progress.goal.target.asCurrency()), \(progress.percentLabel). \(progress.forecast)")
        .accessibilityIdentifier("goal.card")
    }
}

// MARK: - Home section

/// "Savings goals" on Home: the first two goals, or a prompt to start one.
struct HomeGoalsSection: View {
    @ObservedObject var viewModel: GoalsViewModel
    @Binding var sheet: GoalSheet?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Savings Goals")
                    .font(.title3.bold())
                Spacer()
                if !viewModel.progress.isEmpty {
                    NavigationLink("See All", value: GoalRoute.list)
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("home.goals.seeAll")
                }
            }

            if viewModel.progress.isEmpty {
                Button { sheet = .create } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "banknote.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.savings)
                            .iconTile(.savings)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Start a savings goal")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Set money aside for a trip, a laptop or a rainy day.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Color.savings)
                    }
                    .padding(16)
                    .cardStyle()
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(.pressableCard)
                .accessibilityIdentifier("home.goals.create")
            } else {
                ForEach(viewModel.progress.prefix(2), id: \.goal.id) { progress in
                    NavigationLink(value: GoalRoute.detail(progress.goal.id)) {
                        GoalCardView(progress: progress)
                    }
                    .buttonStyle(.pressableCard)
                }
            }
        }
        .padding(.top, 10)
    }
}

// MARK: - All goals

struct GoalsListScreen: View {
    @ObservedObject var viewModel: GoalsViewModel
    @EnvironmentObject private var pro: ProStore
    @State private var sheet: GoalSheet?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ForEach(viewModel.progress, id: \.goal.id) { progress in
                    NavigationLink(value: GoalRoute.detail(progress.goal.id)) {
                        GoalCardView(progress: progress)
                    }
                    .buttonStyle(.pressableCard)
                }

                if !pro.isPro {
                    HStack(spacing: 6) {
                        ProBadge()
                        Text("Free includes \(ProStore.freeGoalLimit) goal. Pro makes them unlimited.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(16)
        }
        .background(Color.appBackground)
        .navigationTitle("Savings Goals")
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    sheet = pro.goalLimitReached(currentCount: viewModel.count) ? .paywall : .create
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New goal")
                .accessibilityIdentifier("goals.add")
            }
        }
        .goalSheets($sheet, viewModel: viewModel)
    }
}

// MARK: - One goal

struct GoalDetailScreen: View {
    let goalID: UUID
    @ObservedObject var viewModel: GoalsViewModel
    @EnvironmentObject private var income: IncomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: GoalSheet?
    @State private var confirmingDelete = false

    var body: some View {
        Group {
            if let progress = viewModel.progress(for: goalID) {
                content(progress)
            } else {
                // Deleted while open.
                Color.appBackground.onAppear { dismiss() }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .goalSheets($sheet, viewModel: viewModel)
    }

    private func content(_ progress: GoalProgress) -> some View {
        let goal = progress.goal
        let entries = viewModel.entries(for: goalID)
        return List {
            Section {
                VStack(spacing: 14) {
                    ZStack {
                        Circle().stroke(Color.savings.opacity(0.15), lineWidth: 12)
                        Circle()
                            .trim(from: 0, to: progress.fraction)
                            .stroke(Color.savings, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.easeInOut(duration: 0.35), value: progress.fraction)
                        Image(systemName: goal.icon)
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(Color.savings)
                    }
                    .frame(width: 130, height: 130)
                    .accessibilityHidden(true)

                    VStack(spacing: 4) {
                        Text(progress.saved.asCurrency())
                            .font(.largeTitle.bold())
                            .accessibilityIdentifier("goal.saved")
                        Text("saved of \(goal.target.asCurrency()) · \(progress.percentLabel)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(progress.forecast)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(progress.isComplete ? Color.savings : Color.primary)
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                    }

                    HStack(spacing: 12) {
                        Button { sheet = .money(goal, withdraw: false) } label: {
                            Label("Add Money", systemImage: "plus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.savings)
                        .accessibilityIdentifier("goal.addMoney")

                        Button { sheet = .money(goal, withdraw: true) } label: {
                            Label("Take Out", systemImage: "minus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(Color.savings)
                        .disabled(progress.saved <= 0)
                        .accessibilityIdentifier("goal.takeOut")
                    }
                    .controlSize(.large)
                    .buttonBorderShape(.capsule)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(Color.clear)

            let bySource = sourceBreakdown(entries)
            if !income.sources.isEmpty && !bySource.isEmpty {
                Section(title: "Where It Came From") {
                    ForEach(bySource, id: \.name) { row in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(row.name)
                                Spacer()
                                Text(row.amount.asCurrency())
                                    .font(.headline)
                                    .monospacedDigit()
                            }
                            ProgressView(value: progress.saved > 0 ? min(1, max(0, row.amount / progress.saved)) : 0)
                                .tint(Color.savings)
                        }
                        .padding(.vertical, 2)
                        .accessibilityElement(children: .combine)
                    }
                }
                .listRowBackground(Color.formRowBackground)
            }

            Section {
                if entries.isEmpty {
                    Text("Nothing added yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(entries) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.amount >= 0 ? "Added" : "Taken out")
                                Text(historyCaption(entry))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(entry.amount >= 0 ? "+\(entry.amount.asCurrency())" : "−\((-entry.amount).asCurrency())")
                                .font(.headline)
                                .monospacedDigit()
                                .foregroundStyle(entry.amount >= 0 ? Color.savings : Color.primary)
                        }
                        .accessibilityElement(children: .combine)
                        .swipeActions {
                            Button(role: .destructive) { viewModel.deleteEntry(entry) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                SectionTitle("History")
            } footer: {
                Text("Money here is set aside from your income. It isn't spending, so it doesn't use your budget.")
            }
            .listRowBackground(Color.formRowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle(goal.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { sheet = .edit(goal) } label: { Label("Edit Goal", systemImage: "pencil") }
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label("Delete Goal", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("Goal options")
                .accessibilityIdentifier("goal.menu")
            }
        }
        .alert("Delete \(goal.name)?", isPresented: $confirmingDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Goal", role: .destructive) { viewModel.delete(goal) }
        } message: {
            Text(deleteMessage(progress))
        }
    }
}

extension GoalDetailScreen {
    /// "Car has $500.00 saved. Deleting it returns it to Salary ($300.00) and Freelance ($200.00).
    /// Your budget doesn't change."
    func deleteMessage(_ progress: GoalProgress) -> String {
        let goal = progress.goal
        guard progress.saved >= 0.01 else { return "\(goal.name) has no money in it." }
        let named = viewModel.refunds(for: goal).compactMap { refund -> String? in
            guard let source = income.effectiveSource(ofSourceID: refund.sourceID) else { return nil }
            return "\(source.name) (\(refund.amount.asCurrency()))"
        }
        let to = named.isEmpty ? "it to your money"
            : "it to " + ListFormatter.localizedString(byJoining: named)
        return "\(goal.name) has \(progress.saved.asCurrency()) saved. Deleting it returns \(to). "
            + "It isn't counted as spending, and your budget doesn't change."
    }

    /// "Nov 12, 2026 · Income 2" (the income only when there is one to show).
    func historyCaption(_ entry: ExpenseItem) -> String {
        let date = entry.date.formatted(date: .abbreviated, time: .omitted)
        guard let source = income.effectiveSource(of: entry) else { return date }
        return "\(date) · \(source.name)"
    }

    /// Net saved per income, biggest first; entries without an income are grouped as "No income set".
    func sourceBreakdown(_ entries: [ExpenseItem]) -> [(name: String, amount: Double)] {
        var totals: [String: Double] = [:]
        for entry in entries {
            totals[income.effectiveSource(of: entry)?.name ?? "No income set", default: 0] += entry.amount
        }
        return totals.filter { $0.value > 0.004 }
            .map { (name: $0.key, amount: $0.value) }
            .sorted { $0.amount > $1.amount }
    }
}
