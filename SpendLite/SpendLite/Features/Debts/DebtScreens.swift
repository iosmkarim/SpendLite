//
//  DebtScreens.swift
//  SpendLite
//

import SwiftUI

// MARK: - Forms

/// Add or edit a debt.
struct DebtForm: View {
    let existing: Debt?
    @EnvironmentObject private var debts: DebtStore
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var owedText: String

    init(existing: Debt? = nil) {
        self.existing = existing
        _name = State(initialValue: existing?.name ?? "")
        _owedText = State(initialValue: AmountInput.text(for: existing?.startingBalance ?? 0))
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section {
                TextField("e.g. Credit card, Loan from Sam", text: $name)
                    .accessibilityIdentifier("debt.name")
                HStack {
                    Text(Currency.symbol).foregroundStyle(.secondary)
                    TextField("Already owed (optional)", text: $owedText)
                        .keyboardType(.decimalPad)
                        .accessibilityIdentifier("debt.startingBalance")
                }
            } header: {
                SectionTitle("Debt")
            } footer: {
                Text("Pick it as \"Paid From\" when you spend with it, and use Pay Back when you repay it from an income.")
            }
            .listRowBackground(Color.formRowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle(existing == nil ? "New Debt" : "Edit Debt")
        .keyboardDoneButton()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    var debt = existing ?? Debt(name: trimmed)
                    debt.name = trimmed
                    debt.startingBalance = AmountInput.parse(owedText) ?? 0
                    debts.save(debt)
                    dismiss()
                }
                .disabled(trimmed.isEmpty)
                .accessibilityIdentifier("debt.save")
            }
        }
    }
}

/// Record a repayment, from an income.
struct PayBackForm: View {
    let debt: Debt
    let owed: Double
    @EnvironmentObject private var debts: DebtStore
    @EnvironmentObject private var income: IncomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @State private var date = Date.now
    @State private var sourceID: UUID?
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
                        .accessibilityIdentifier("payBack.amount")
                }
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                if !income.sources.isEmpty {
                    Picker("From", selection: $sourceID) {
                        Text("Not set").tag(UUID?.none)
                        ForEach(income.sources) { source in
                            Text(source.name).tag(UUID?.some(source.id))
                        }
                    }
                    .accessibilityIdentifier("payBack.source")
                }
            } header: {
                SectionTitle("Pay back \(debt.name)")
            } footer: {
                Text("You owe \(owed.asCurrency()). This lowers the debt and the income it's paid from. It isn't counted as spending again.")
            }
            .listRowBackground(Color.formRowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle("Pay Back")
        .keyboardDoneButton()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            amountFocused = true
            if sourceID == nil { sourceID = income.defaultSourceID }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    debts.save(DebtPayment(debtID: debt.id, amount: amount, date: date, sourceID: sourceID))
                    income.remember(sourceID)
                    dismiss()
                }
                .disabled(amount <= 0)
                .accessibilityIdentifier("payBack.save")
            }
        }
    }
}

// MARK: - A debt as a card

struct DebtCardView: View {
    let summary: DebtSummary

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: summary.isPaidOff ? "checkmark.seal.fill" : "creditcard.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.debt)
                .iconTile(.debt)
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.debt.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(summary.isPaidOff ? "Paid off" : "Paid back \(summary.paid.asCurrency())")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text(summary.owed.asCurrency())
                    .font(.headline)
                    .foregroundStyle(summary.owed > 0 ? Color.debt : Color.secondary)
                Text("owed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .cardStyle()
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.debt.name): \(summary.owed.asCurrency()) owed")
        .accessibilityIdentifier("debt.card")
    }
}

// MARK: - Home section

/// "Debts" on Home, shown once there is at least one.
struct HomeDebtsSection: View {
    @EnvironmentObject private var debts: DebtStore
    @ObservedObject var activity: IncomeActivity

    private var totalOwed: Double {
        debts.debts.reduce(0) { $0 + DebtSummary.make(debt: $1, expenses: activity.expenses, payments: debts.payments).owed }
    }

    var body: some View {
        if !debts.debts.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Debts")
                        .font(.title3.bold())
                    Text(totalOwed.asCurrency())
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.debt)
                    Spacer()
                    NavigationLink("See All") { DebtListScreen(activity: activity) }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("home.debts.seeAll")
                }
                ForEach(debts.debts.prefix(2)) { debt in
                    NavigationLink {
                        DebtDetailScreen(debtID: debt.id, activity: activity)
                    } label: {
                        DebtCardView(summary: DebtSummary.make(debt: debt, expenses: activity.expenses, payments: debts.payments))
                    }
                    .buttonStyle(.pressableCard)
                }
            }
            .padding(.top, 10)
        }
    }
}

// MARK: - All debts

struct DebtListScreen: View {
    @ObservedObject var activity: IncomeActivity
    @EnvironmentObject private var debts: DebtStore
    @EnvironmentObject private var pro: ProStore
    @State private var adding = false
    @State private var showingPaywall = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if debts.debts.isEmpty {
                    Text("Add a credit card, a loan or money you borrowed. Pick it when you spend with it, and record repayments from your income.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 40)
                }
                ForEach(debts.debts) { debt in
                    NavigationLink {
                        DebtDetailScreen(debtID: debt.id, activity: activity)
                    } label: {
                        DebtCardView(summary: DebtSummary.make(debt: debt, expenses: activity.expenses, payments: debts.payments))
                    }
                    .buttonStyle(.pressableCard)
                }
                if !pro.isPro {
                    HStack(spacing: 6) {
                        ProBadge()
                        Text("Free includes \(ProStore.freeDebtLimit) debt. Pro tracks as many as you have.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(16)
        }
        .background(Color.appBackground)
        .navigationTitle("Debts")
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    if pro.debtLimitReached(currentCount: debts.debts.count) { showingPaywall = true } else { adding = true }
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("New debt")
                .accessibilityIdentifier("debts.add")
            }
        }
        .sheet(isPresented: $adding) { NavigationStack { DebtForm() } }
        .sheet(isPresented: $showingPaywall) { ProPaywallView(pro: pro) }
    }
}

// MARK: - One debt

struct DebtDetailScreen: View {
    let debtID: UUID
    @ObservedObject var activity: IncomeActivity
    @EnvironmentObject private var debts: DebtStore
    @EnvironmentObject private var income: IncomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var payingBack = false
    @State private var editing = false
    @State private var confirmingDelete = false

    var body: some View {
        Group {
            if let debt = debts.debt(debtID) {
                content(DebtSummary.make(debt: debt, expenses: activity.expenses, payments: debts.payments))
            } else {
                Color.appBackground.onAppear { dismiss() } // deleted
            }
        }
        .toolbar(.visible, for: .navigationBar)
    }

    private func content(_ summary: DebtSummary) -> some View {
        let debt = summary.debt
        return List {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: summary.isPaidOff ? "checkmark.seal.fill" : "creditcard.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Color.debt)
                        .frame(width: 72, height: 72)
                        .background(Color.debt.opacity(0.12), in: Circle())
                    Text(summary.owed.asCurrency())
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier("debt.owed")
                    Text(summary.isPaidOff ? "Paid off 🎉" : "still owed")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button { payingBack = true } label: {
                        Label("Pay Back", systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.debt)
                    .controlSize(.large)
                    .buttonBorderShape(.capsule)
                    .disabled(summary.owed <= 0)
                    .padding(.top, 6)
                    .accessibilityIdentifier("debt.payBack")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(Color.clear)

            Section {
                if debt.startingBalance > 0 { line("Already owed when added", debt.startingBalance) }
                line("Spent with it", summary.charged)
                line("Paid back", 0 - summary.paid)
            } footer: {
                Text("Spending with it counts in your budget when you spend. Paying it back lowers the income you pay from, and isn't counted again.")
            }
            .listRowBackground(Color.formRowBackground)

            if !summary.payments.isEmpty {
                Section(title: "Repayments") {
                    ForEach(summary.payments) { payment in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(income.source(payment.sourceID).map { "From \($0.name)" } ?? "Paid back")
                                Text(payment.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("−\(payment.amount.asCurrency())")
                                .font(.headline)
                                .monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                        .swipeActions {
                            Button(role: .destructive) { debts.delete(payment) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .listRowBackground(Color.formRowBackground)
            }

            if !summary.charges.isEmpty {
                Section(title: "Spent With It") {
                    ForEach(summary.charges.prefix(20)) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                Text(item.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("+\(item.amount.asCurrency())")
                                .font(.headline)
                                .monospacedDigit()
                                .foregroundStyle(Color.debt)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .listRowBackground(Color.formRowBackground)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle(debt.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { editing = true } label: { Label("Edit", systemImage: "pencil") }
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label("Delete Debt", systemImage: "trash")
                    }
                } label: { Image(systemName: "ellipsis") }
                .accessibilityLabel("Debt options")
            }
        }
        .sheet(isPresented: $payingBack) {
            NavigationStack { PayBackForm(debt: debt, owed: summary.owed) }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $editing) { NavigationStack { DebtForm(existing: debt) } }
        .alert("Delete \(debt.name)?", isPresented: $confirmingDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Debt", role: .destructive) { debts.delete(debt) }
        } message: {
            Text("Its repayments are removed. Spending paid with it stays in your history and budgets.")
        }
    }

    private func line(_ title: String, _ value: Double) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value.asCurrency()).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
