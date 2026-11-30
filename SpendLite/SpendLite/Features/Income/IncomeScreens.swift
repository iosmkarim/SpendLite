//
//  IncomeScreens.swift
//  SpendLite
//

import SwiftUI

// MARK: - Forms

/// Add or rename an income source.
struct IncomeSourceForm: View {
    let existing: IncomeSource?
    @EnvironmentObject private var income: IncomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var name: String

    init(existing: IncomeSource? = nil) {
        self.existing = existing
        _name = State(initialValue: existing?.name ?? "")
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section {
                TextField("e.g. Salary, Freelance", text: $name)
                    .accessibilityIdentifier("incomeSource.name")
            } header: {
                SectionTitle("Name")
            } footer: {
                Text("Log what you receive from it, and pick it when you spend or save. Nothing is moved automatically.")
            }
            .listRowBackground(Color.formRowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle(existing == nil ? "New Income" : "Rename Income")
        .keyboardDoneButton()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    var source = existing ?? IncomeSource(name: trimmed)
                    source.name = trimmed
                    income.save(source)
                    dismiss()
                }
                .disabled(trimmed.isEmpty)
                .accessibilityIdentifier("incomeSource.save")
            }
        }
    }
}

/// Log money received.
struct LogIncomeForm: View {
    let source: IncomeSource
    @EnvironmentObject private var income: IncomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @State private var date = Date.now
    @State private var note = ""
    @FocusState private var amountFocused: Bool

    private var amount: Double { AmountInput.parse(amountText) ?? 0 }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text(Currency.symbol).foregroundStyle(.secondary)
                    TextField("Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.title2.weight(.semibold))
                        .focused($amountFocused)
                        .accessibilityIdentifier("logIncome.amount")
                }
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                TextField("Note (optional)", text: $note)
            } header: {
                SectionTitle("Received from \(source.name)")
            }
            .listRowBackground(Color.formRowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle("Log Income")
        .keyboardDoneButton()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { amountFocused = true }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    income.save(IncomeEntry(sourceID: source.id, amount: amount, date: date,
                                            note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
                    dismiss()
                }
                .disabled(amount <= 0)
                .accessibilityIdentifier("logIncome.save")
            }
        }
    }
}

// MARK: - A source as a card

struct IncomeCardView: View {
    let summary: IncomeMonthSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "dollarsign.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.teal)
                    .iconTile(.teal)
                Text(summary.source.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(summary.available.asCurrency())
                        .font(.headline)
                        .foregroundStyle(summary.available < 0 ? Color.red : Color.primary)
                    Text("available")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 14) {
                figure("In", summary.received)
                figure("Spent", summary.spent)
                figure("To goals", summary.toGoals)
            }
        }
        .padding(16)
        .cardStyle()
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.source.name): received \(summary.received.asCurrency()), spent \(summary.spent.asCurrency()), to goals \(summary.toGoals.asCurrency()), \(summary.available.asCurrency()) available")
        .accessibilityIdentifier("income.card")
    }

    private func figure(_ title: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value.asCurrency()).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Home section

/// "Income" on Home: this month for each source, or a prompt to add one.
struct HomeIncomeSection: View {
    @EnvironmentObject private var income: IncomeStore
    @EnvironmentObject private var debts: DebtStore
    @ObservedObject var activity: IncomeActivity
    let expenses: ExpenseRepository
    let goals: SavingsGoalRepository?
    @State private var addingSource = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Income")
                    .font(.title3.bold())
                Spacer()
                if !income.sources.isEmpty {
                    NavigationLink("See All") {
                        IncomeListScreen(expenses: expenses, goals: goals)
                    }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("home.income.seeAll")
                }
            }

            if income.sources.isEmpty {
                Button { addingSource = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "dollarsign.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.teal)
                            .iconTile(.teal)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Track your income")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("See what came in, what you spent and what's left.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Color.teal)
                    }
                    .padding(16)
                    .cardStyle()
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(.pressableCard)
                .accessibilityIdentifier("home.income.add")
            } else {
                ForEach(income.sources) { source in
                    NavigationLink {
                        IncomeDetailScreen(sourceID: source.id, activity: activity)
                    } label: {
                        IncomeCardView(summary: activity.summary(for: source, month: .now, store: income, debts: debts))
                    }
                    .buttonStyle(.pressableCard)
                }
            }
        }
        .padding(.top, 10)
        .sheet(isPresented: $addingSource) { NavigationStack { IncomeSourceForm() } }
    }
}

// MARK: - All sources

struct IncomeListScreen: View {
    @EnvironmentObject private var income: IncomeStore
    @EnvironmentObject private var debts: DebtStore
    @EnvironmentObject private var pro: ProStore
    @StateObject private var activity: IncomeActivity
    @State private var addingSource = false
    @State private var showingPaywall = false

    init(expenses: ExpenseRepository, goals: SavingsGoalRepository?) {
        _activity = StateObject(wrappedValue: IncomeActivity(expenses: expenses, goals: goals))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if income.sources.isEmpty {
                    Text("Add where your money comes from, like a salary or side income. Then log what you receive and pick it when you spend or save.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 40)
                }
                ForEach(income.sources) { source in
                    NavigationLink {
                        IncomeDetailScreen(sourceID: source.id, activity: activity)
                    } label: {
                        IncomeCardView(summary: activity.summary(for: source, month: .now, store: income, debts: debts))
                    }
                    .buttonStyle(.pressableCard)
                }
                if !pro.isPro {
                    HStack(spacing: 6) {
                        ProBadge()
                        Text("Free includes \(ProStore.freeIncomeLimit) income. Pro tracks as many as you have.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(16)
        }
        .background(Color.appBackground)
        .navigationTitle("Income")
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    if pro.incomeLimitReached(currentCount: income.sources.count) {
                        showingPaywall = true
                    } else {
                        addingSource = true
                    }
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("New income")
                .accessibilityIdentifier("income.add")
            }
        }
        .sheet(isPresented: $addingSource) { NavigationStack { IncomeSourceForm() } }
        .sheet(isPresented: $showingPaywall) { ProPaywallView(pro: pro) }
    }
}

// MARK: - One source

struct IncomeDetailScreen: View {
    let sourceID: UUID
    @ObservedObject var activity: IncomeActivity
    @EnvironmentObject private var income: IncomeStore
    @EnvironmentObject private var debts: DebtStore
    @Environment(\.dismiss) private var dismiss
    @State private var month = Calendar.current.startOfMonth(for: .now)
    @State private var loggingIncome = false
    @State private var renaming = false
    @State private var confirmingDelete = false

    private var calendar: Calendar { .current }
    private var isCurrentMonth: Bool { calendar.isDate(month, equalTo: .now, toGranularity: .month) }

    var body: some View {
        Group {
            if let source = income.source(sourceID) {
                content(source)
            } else {
                Color.appBackground.onAppear { dismiss() } // deleted
            }
        }
        .toolbar(.visible, for: .navigationBar)
    }

    private func content(_ source: IncomeSource) -> some View {
        let summary = activity.summary(for: source, month: month, store: income, debts: debts)
        let history = IncomeMonthSummary.history(source: source, months: 6, now: .now, entries: income.entries,
                                                 expenses: activity.expenses, debtPayments: debts.payments,
                                                 onlySource: income.sources.count == 1)
        let pastMonths = history.dropFirst() // finished months only
        let payments = income.entries(for: source.id).filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }

        return List {
            Section {
                HStack {
                    Button { shiftMonth(-1) } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel("Previous month")
                    Spacer()
                    Text(month.formatted(.dateTime.month(.wide).year()))
                        .font(.headline)
                    Spacer()
                    Button { shiftMonth(1) } label: { Image(systemName: "chevron.right") }
                        .disabled(isCurrentMonth)
                        .accessibilityLabel("Next month")
                }
                .buttonStyle(.borderless)

                if summary.carriedIn != 0 {
                    row("From earlier months", summary.carriedIn)
                }
                row("Received", summary.received)
                row("Spent", 0 - summary.spent) // `0 -` so zero shows as $0.00, not -$0.00
                row("To goals", 0 - summary.toGoals)
                if summary.fromGoals > 0 {
                    row("Taken out of goals", summary.fromGoals)
                }
                if summary.toDebts > 0 {
                    row("Paid to debts", 0 - summary.toDebts)
                }
                HStack {
                    Text("Left this month")
                    Spacer()
                    Text(summary.left.asCurrency())
                        .monospacedDigit()
                        .foregroundStyle(summary.left < 0 ? Color.red : Color.secondary)
                        .accessibilityIdentifier("income.left")
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Available").font(.headline)
                        Spacer()
                        Text(summary.available.asCurrency())
                            .font(.title3.bold())
                            .foregroundStyle(summary.available < 0 ? Color.red : Color.primary)
                            .accessibilityIdentifier("income.available")
                    }
                    if summary.overspent > 0 {
                        Label("Overspent \(summary.overspent.asCurrency()), not covered by earlier months",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                    }
                }

                Button { loggingIncome = true } label: {
                    Label("Log Income", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier("income.log")
            } footer: {
                Text(income.sources.count == 1
                     ? "With one income, all your spending and savings count against it. What's left each month carries forward; money in goals stays in the goals."
                     : "Counts spending and savings where you picked \(source.name) as the income. What's left each month carries forward; money in goals stays in the goals.")
            }
            .listRowBackground(Color.formRowBackground)

            if !summary.goals.isEmpty {
                Section(title: "To Goals") {
                    ForEach(summary.goals.sorted { $0.value > $1.value }, id: \.key) { goalID, amount in
                        HStack {
                            Label(activity.goalNames[goalID] ?? "Deleted goal", systemImage: "banknote.fill")
                                .foregroundStyle(Color.savings)
                            Spacer()
                            Text(amount.asCurrency()).monospacedDigit()
                        }
                    }
                }
                .listRowBackground(Color.formRowBackground)
            }

            if !pastMonths.isEmpty {
                Section {
                    ForEach(pastMonths, id: \.monthStart) { past in
                        HStack {
                            Text(past.monthStart.formatted(.dateTime.month(.wide).year()))
                            Spacer()
                            Text(past.left.asCurrency())
                                .monospacedDigit()
                                .foregroundStyle(past.left < 0 ? Color.red : Color.primary)
                        }
                    }
                } header: {
                    SectionTitle("Left Each Month")
                } footer: {
                    let average = pastMonths.map(\.left).reduce(0, +) / Double(pastMonths.count)
                    Text("On average \(average.asCurrency()) a month is left from \(source.name).")
                        .accessibilityIdentifier("income.average")
                }
                .listRowBackground(Color.formRowBackground)
            }

            Section {
                if payments.isEmpty {
                    Text("Nothing logged this month.").foregroundStyle(.secondary)
                } else {
                    ForEach(payments) { payment in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(payment.note.isEmpty ? "Received" : payment.note)
                                Text(payment.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("+\(payment.amount.asCurrency())")
                                .font(.headline)
                                .monospacedDigit()
                                .foregroundStyle(Color.teal)
                        }
                        .accessibilityElement(children: .combine)
                        .swipeActions {
                            Button(role: .destructive) { income.delete(payment) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                SectionTitle("Payments")
            }
            .listRowBackground(Color.formRowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle(source.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { renaming = true } label: { Label("Rename", systemImage: "pencil") }
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label("Delete Income", systemImage: "trash")
                    }
                } label: { Image(systemName: "ellipsis") }
                .accessibilityLabel("Income options")
            }
        }
        .sheet(isPresented: $loggingIncome) {
            NavigationStack { LogIncomeForm(source: source) }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $renaming) { NavigationStack { IncomeSourceForm(existing: source) } }
        .alert("Delete \(source.name)?", isPresented: $confirmingDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Income", role: .destructive) { income.delete(source) }
        } message: {
            Text("Its logged payments are removed. Expenses and savings paid from it are kept.")
        }
    }

    private func row(_ title: String, _ value: Double) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value.asCurrency())
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func shiftMonth(_ by: Int) {
        if let next = calendar.date(byAdding: .month, value: by, to: month), next <= .now {
            month = next
        }
    }
}
