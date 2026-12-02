//
//  GoalForms.swift
//  SpendLite
//

import SwiftUI

/// Parses an amount typed in the user's locale, ignoring thousands separators.
enum AmountInput {
    static func parse(_ text: String, locale: Locale = .current) -> Double? {
        let decimal = locale.decimalSeparator ?? "."
        let grouping = locale.groupingSeparator ?? ","
        let cleaned = text.replacingOccurrences(of: grouping, with: "")
            .filter { $0.isNumber || String($0) == decimal }
        guard let value = Decimal(string: cleaned, locale: locale) else { return nil }
        return NSDecimalNumber(decimal: value).doubleValue
    }

    static func text(for amount: Double) -> String {
        amount > 0 ? amount.formatted(.number.grouping(.never)) : ""
    }
}

// MARK: - Create / edit a goal

struct GoalEditView: View {
    let existing: SavingsGoal?
    let onSave: (SavingsGoal) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var targetText: String
    @State private var hasTargetDate: Bool
    @State private var targetDate: Date
    @State private var icon: String

    init(existing: SavingsGoal? = nil, onSave: @escaping (SavingsGoal) -> Void) {
        self.existing = existing
        self.onSave = onSave
        _name = State(initialValue: existing?.name ?? "")
        _targetText = State(initialValue: AmountInput.text(for: existing?.target ?? 0))
        _hasTargetDate = State(initialValue: existing?.targetDate != nil)
        _targetDate = State(initialValue: existing?.targetDate
                            ?? Calendar.current.date(byAdding: .month, value: 6, to: .now) ?? .now)
        _icon = State(initialValue: existing?.icon ?? SavingsGoal.icons[0])
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var target: Double { AmountInput.parse(targetText) ?? 0 }
    private var canSave: Bool { !trimmedName.isEmpty && target > 0 }

    var body: some View {
        Form {
            Section(title: "Goal") {
                TextField("e.g. Vacation, New laptop", text: $name)
                    .accessibilityIdentifier("goalEdit.name")
                HStack {
                    Text(Currency.symbol).foregroundStyle(.secondary)
                    TextField("Target amount", text: $targetText)
                        .keyboardType(.decimalPad)
                        .accessibilityIdentifier("goalEdit.target")
                }
            }
            .listRowBackground(Color.formRowBackground)

            Section {
                Toggle("Target date", isOn: $hasTargetDate.animation())
                    .tint(Color.savings)
                    .accessibilityIdentifier("goalEdit.hasDate")
                if hasTargetDate {
                    DatePicker("By", selection: $targetDate, in: Date.now..., displayedComponents: .date)
                }
            } header: {
                SectionTitle("When")
            } footer: {
                Text(hasTargetDate
                     ? "SpendLite shows how much to save each month to get there in time."
                     : "Optional. Without a date, SpendLite shows when you'll get there at your current pace.")
            }
            .listRowBackground(Color.formRowBackground)

            Section(title: "Icon") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                    ForEach(SavingsGoal.icons, id: \.self) { symbol in
                        Button { icon = symbol } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(icon == symbol ? .white : Color.savings)
                                .frame(width: 46, height: 46)
                                .background(icon == symbol ? Color.savings : Color.savings.opacity(0.12),
                                            in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(symbol.replacingOccurrences(of: ".fill", with: ""))
                        .accessibilityAddTraits(icon == symbol ? .isSelected : [])
                    }
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Color.formRowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle(existing == nil ? "New Goal" : "Edit Goal")
        .keyboardDoneButton()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    var goal = existing ?? SavingsGoal(name: trimmedName, target: target)
                    goal.name = trimmedName
                    goal.target = target
                    goal.targetDate = hasTargetDate ? targetDate : nil
                    goal.icon = icon
                    onSave(goal)
                    dismiss()
                }
                .disabled(!canSave)
                .accessibilityIdentifier("goalEdit.save")
            }
        }
    }
}

// MARK: - Add money / take out

struct MoveMoneyView: View {
    let goal: SavingsGoal
    let withdraw: Bool
    /// Returns an error to show, or nil when saved. The UUID is the income it comes from / goes back to.
    let onSave: (Double, Date, UUID?) -> GoalsViewModel.MoneyError?
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var income: IncomeStore
    @State private var sourceID: UUID?

    @State private var amountText = ""
    @State private var date = Date.now
    @State private var error: String?
    @FocusState private var amountFocused: Bool

    private var amount: Double { AmountInput.parse(amountText) ?? 0 }
    private var month: String { date.formatted(.dateTime.month(.wide)) }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text(Currency.symbol).foregroundStyle(.secondary)
                    TextField("Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(.title2.weight(.semibold))
                        .focused($amountFocused)
                        .accessibilityIdentifier("money.amount")
                }
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                if income.needsPicker {
                    Picker(withdraw ? "Back to" : "From", selection: $sourceID) {
                        Text("Not set").tag(UUID?.none)
                        ForEach(income.sources) { source in
                            Text(source.name).tag(UUID?.some(source.id))
                        }
                    }
                    .accessibilityIdentifier("money.source")
                }
            } header: {
                SectionTitle(withdraw ? "Take out of \(goal.name)" : "Add to \(goal.name)")
            } footer: {
                if let error {
                    Text(error).foregroundStyle(.red)
                } else {
                    Text(withdraw
                         ? "This goes back to your income. Your budget doesn't change."
                         : "Set aside from your income. It isn't spending, so your budget doesn't change.")
                }
            }
            .listRowBackground(Color.formRowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle(withdraw ? "Take Out" : "Add Money")
        .keyboardDoneButton()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            amountFocused = true
            if sourceID == nil { sourceID = income.defaultSourceID }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(withdraw ? "Take Out" : "Add") {
                    if let failure = onSave(amount, date, sourceID) {
                        error = failure.localizedDescription
                    } else {
                        income.remember(sourceID)
                        dismiss()
                    }
                }
                .disabled(amount <= 0)
                .accessibilityIdentifier("money.save")
            }
        }
    }
}
