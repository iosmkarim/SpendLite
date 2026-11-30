//
//  SettingsScreen.swift
//  SpendLite
//

import SwiftUI

/// The Settings tab: budget, currency, appearance, export / delete data, about.
struct SettingsScreen: View {
    @StateObject private var viewModel: SettingsViewModel
    @EnvironmentObject private var appLock: AppLock
    @EnvironmentObject private var notifications: NotificationManager
    @EnvironmentObject private var pro: ProStore
    @EnvironmentObject private var nav: NavCoordinator
    @Environment(\.openURL) private var openURL
    @State private var showingNotificationsDenied = false
    @State private var lockErrorMessage: String?

    /// "" means Automatic (follow the device region).
    @AppStorage(AppSettings.Key.currencyCode) private var currencyCode: String = ""
    @AppStorage(AppSettings.Key.appearance) private var appearance: Appearance = .system
    @AppStorage(AppSettings.Key.hasCompletedOnboarding) private var hasCompletedOnboarding = true

    @State private var showingBudgetEditor = false
    @State private var budgetText = ""
    @State private var showingDeleteConfirmation = false

    private let expenses: ExpenseRepository
    private let recurring: RecurringExpenseRepository?
    private let budget: BudgetRepository
    private let categoryBudgets: CategoryBudgetRepository?
    private let goals: SavingsGoalRepository?

    init(expenses: ExpenseRepository, budget: BudgetRepository, recurring: RecurringExpenseRepository? = nil,
         categoryBudgets: CategoryBudgetRepository? = nil, goals: SavingsGoalRepository? = nil) {
        self.goals = goals
        self.expenses = expenses
        self.recurring = recurring
        self.budget = budget
        self.categoryBudgets = categoryBudgets
        _viewModel = StateObject(wrappedValue: SettingsViewModel(expenses: expenses, budget: budget))
    }

    var body: some View {
        Form {
            proSection
            budgetSection
            preferencesSection
            notificationsSection
            privacySection
            dataSection
            aboutSection
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground.ignoresSafeArea())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .alert("Monthly Budget", isPresented: $showingBudgetEditor) {
            TextField("Amount", text: $budgetText)
                .keyboardType(.decimalPad)
            Button("Cancel", role: .cancel) {}
            Button("Save") { viewModel.setMonthlyBudget(from: budgetText) }
        } message: {
            Text("How much do you want to spend each month?")
        }
        // A centered alert (not an action sheet / popover) for a destructive, can't-undo action.
        .alert(deleteTitle, isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete All Expenses", role: .destructive) {
                viewModel.deleteAllExpenses()
            }
        } message: {
            Text("This can't be undone. Export a CSV first if you want to keep a copy.")
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var deleteTitle: String {
        viewModel.expenseCount == 1
            ? "Delete 1 expense?"
            : "Delete all \(viewModel.expenseCount) expenses?"
    }

    // MARK: - Sections

    private var proSection: some View {
        Section {
            Button { nav.showPaywall = true } label: {
                SettingsRow(icon: "sparkles", color: .brand, title: "SpendLite Pro") {
                    if pro.isPro {
                        Label("Unlocked", systemImage: "checkmark.seal.fill")
                            .labelStyle(.titleAndIcon)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.green)
                    } else {
                        Text(pro.price.map { "Upgrade · \($0)" } ?? "Upgrade")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.brand)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.pro")

            if !pro.isPro {
                Button("Restore Purchases") { Task { await pro.restore() } }
                    .disabled(pro.isWorking)
                    .accessibilityIdentifier("settings.restore")
            }
        } footer: {
            if let message = pro.message {
                Text(message)
            } else if !pro.isPro {
                Text("Receipt scan, more widgets, and unlimited recurring expenses, goals, incomes and debts. One-time purchase.")
            }
        }
        .listRowBackground(Color.formRowBackground)
        .task { await pro.refresh() }
    }

    private var budgetSection: some View {
        Section {
            Button {
                // Pre-fill without grouping so editing "2000" doesn't fight a "2,000.00".
                budgetText = viewModel.monthlyBudget.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
                showingBudgetEditor = true
            } label: {
                SettingsRow(icon: "target", color: .brand, title: "Monthly budget") {
                    Text(viewModel.monthlyBudget.asCurrency())
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.budget")

            NavigationLink {
                IncomeListScreen(expenses: expenses, goals: goals)
            } label: {
                SettingsRow(icon: "dollarsign.circle.fill", color: .teal, title: "Income") { EmptyView() }
            }
            .accessibilityIdentifier("settings.income")

            NavigationLink {
                DebtsFromSettings(expenses: expenses, goals: goals)
            } label: {
                SettingsRow(icon: "creditcard.fill", color: .debt, title: "Debts") { EmptyView() }
            }
            .accessibilityIdentifier("settings.debts")

            if let categoryBudgets {
                NavigationLink {
                    CategoryBudgetsScreen(expenses: expenses, budget: budget, categoryBudgets: categoryBudgets)
                } label: {
                    SettingsRow(icon: "chart.bar.fill", color: .pink, title: "Category budgets") { EmptyView() }
                }
                .accessibilityIdentifier("settings.categoryBudgets")
            }

            if let recurring {
                NavigationLink {
                    RecurringListScreen(recurring: recurring, expenses: expenses)
                } label: {
                    SettingsRow(icon: "arrow.triangle.2.circlepath", color: .orange, title: "Recurring expenses") {
                        EmptyView()
                    }
                }
                .accessibilityIdentifier("settings.recurring")
            }
        } header: {
            SectionTitle("Budget")
        } footer: {
            Text("Home shows how much of your budget is left each month. Recurring expenses (rent, subscriptions) are added automatically.")
        }
        .listRowBackground(Color.formRowBackground)
    }

    private var preferencesSection: some View {
        Section(title: "Preferences") {
            Picker(selection: $currencyCode) {
                Text("Automatic (\(Currency.automaticCode))").tag("")
                ForEach(Currency.common, id: \.self) { code in
                    Text(Self.currencyLabel(for: code)).tag(code)
                }
            } label: {
                SettingsRow(icon: "banknote", color: .green, title: "Currency") { EmptyView() }
            }
            .pickerStyle(.navigationLink)
            .accessibilityIdentifier("settings.currency")

            Picker(selection: $appearance) {
                ForEach(Appearance.allCases) { option in
                    Text(option.title).tag(option)
                }
            } label: {
                SettingsRow(icon: "circle.lefthalf.filled", color: .indigo, title: "Appearance") { EmptyView() }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("settings.appearance")
        }
        .listRowBackground(Color.formRowBackground)
    }

    private var notificationsSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { notifications.budgetAlertsEnabled },
                set: { on in Task { if await notifications.setBudgetAlerts(on) != on { showingNotificationsDenied = true } } }
            )) {
                SettingsRow(icon: "bell.badge.fill", color: .red, title: "Budget alerts") { EmptyView() }
            }
            .accessibilityIdentifier("settings.budgetAlerts")

            Toggle(isOn: Binding(
                get: { notifications.dailyReminderEnabled },
                set: { on in Task { if await notifications.setDailyReminder(on) != on { showingNotificationsDenied = true } } }
            )) {
                SettingsRow(icon: "clock.fill", color: .blue, title: "Daily reminder") { EmptyView() }
            }
            .accessibilityIdentifier("settings.dailyReminder")

            if notifications.dailyReminderEnabled {
                DatePicker(
                    "Remind me at",
                    selection: Binding(
                        get: {
                            Calendar.current.date(bySettingHour: notifications.reminderHour,
                                                  minute: notifications.reminderMinute, second: 0, of: .now) ?? .now
                        },
                        set: { date in
                            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                            Task { await notifications.setReminderTime(hour: parts.hour ?? 20, minute: parts.minute ?? 0) }
                        }
                    ),
                    displayedComponents: .hourAndMinute
                )
                .accessibilityIdentifier("settings.reminderTime")
            }
        } header: {
            SectionTitle("Notifications")
        } footer: {
            Text(notifications.permissionDenied
                 ? "Notifications are turned off for SpendLite in iOS Settings."
                 : "Budget alerts tell you when you've used 80% of this month's budget and when you go over. The daily reminder is skipped on days you've already logged something.")
        }
        .listRowBackground(Color.formRowBackground)
        .task { await notifications.refreshPermission() }
        .alert("Notifications are off", isPresented: $showingNotificationsDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("To get budget alerts and reminders, allow notifications for SpendLite in iOS Settings.")
        }
    }

    private var privacySection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { appLock.isEnabled },
                set: { newValue in
                    Task {
                        let changed = await appLock.setEnabled(newValue)
                        if !changed && !appLock.authenticator.isAvailable {
                            lockErrorMessage = "Set a passcode in the iOS Settings app to use the lock."
                        }
                    }
                }
            )) {
                SettingsRow(icon: appLock.authenticator.systemImage, color: .green, title: "Lock with \(appLock.methodName)") {
                    EmptyView()
                }
            }
            .disabled(appLock.isAuthenticating)
            .accessibilityIdentifier("settings.appLock")
        } header: {
            SectionTitle("Privacy")
        } footer: {
            Text("SpendLite asks for \(appLock.methodName) (or your passcode) each time you open it, and hides your amounts in the app switcher.")
        }
        .listRowBackground(Color.formRowBackground)
        .alert("Can't turn on the lock", isPresented: Binding(
            get: { lockErrorMessage != nil },
            set: { if !$0 { lockErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(lockErrorMessage ?? "")
        }
    }

    private var dataSection: some View {
        Section {
            let csv = viewModel.makeCSV()
            ShareLink(item: csv, preview: SharePreview(csv.fileName, image: Image(systemName: "tablecells"))) {
                SettingsRow(icon: "square.and.arrow.up", color: .blue, title: "Export expenses (CSV)") {
                    Text("\(viewModel.expenseCount)")
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .disabled(viewModel.expenseCount == 0)
            .accessibilityIdentifier("settings.export")

            Button {
                showingDeleteConfirmation = true
            } label: {
                SettingsRow(icon: "trash", color: .red, title: "Delete all expenses", titleColor: .red) {
                    if viewModel.isDeleting { ProgressView() }
                }
            }
            .buttonStyle(.plain)
            .disabled(viewModel.expenseCount == 0 || viewModel.isDeleting)
            .accessibilityIdentifier("settings.deleteAll")
        } header: {
            SectionTitle("Data")
        } footer: {
            Text("Your expenses are stored only on this iPhone.")
        }
        .listRowBackground(Color.formRowBackground)
    }

    private var aboutSection: some View {
        Section(title: "About") {
            SettingsRow(icon: "info.circle", color: .gray, title: "Version") {
                Text(Self.versionText)
                    .foregroundStyle(.secondary)
            }
            Button {
                hasCompletedOnboarding = false
            } label: {
                SettingsRow(icon: "hand.wave.fill", color: .brand, title: "Show welcome screens") { EmptyView() }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.showOnboarding")

            #if DEBUG
            // Debug builds only: never in TestFlight / App Store builds.
            NavigationLink {
                DeveloperScreen()
            } label: {
                SettingsRow(icon: "hammer.fill", color: .gray, title: "Developer") { EmptyView() }
            }
            .accessibilityIdentifier("settings.developer")
            #endif
        }
        .listRowBackground(Color.formRowBackground)
    }

    /// "€  EUR · Euro", or "BDT · Bangladeshi Taka" when the symbol is just the code again.
    static func currencyLabel(for code: String) -> String {
        let symbol = Currency.symbol(for: code)
        let name = "\(code) · \(Currency.name(for: code))"
        return symbol == code ? name : "\(symbol)  \(name)"
    }

    /// "1.0 (1)"
    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

// MARK: - Row

/// Icon tile + title + trailing content, like the system Settings app.
private struct SettingsRow<Trailing: View>: View {
    let icon: String
    let color: Color
    let title: String
    var titleColor: Color = .primary
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(titleColor)
            Spacer()
            trailing()
        }
        .contentShape(Rectangle())
    }
}

#Preview {
    NavigationStack {
        SettingsScreen(expenses: AppContainer.preview().expenses, budget: AppContainer.preview().budget)
    }
    .environmentObject(AppLock(store: UserDefaults(suiteName: "preview")!, authenticator: FakeAuthenticator(succeeds: true)))
    .environmentObject(AppContainer.preview().notifications)
    .environmentObject(AppContainer.preview().pro)
    .environmentObject(NavCoordinator())
}

/// Debts opened from Settings (owns the activity it needs).
private struct DebtsFromSettings: View {
    @StateObject private var activity: IncomeActivity

    init(expenses: ExpenseRepository, goals: SavingsGoalRepository?) {
        _activity = StateObject(wrappedValue: IncomeActivity(expenses: expenses, goals: goals))
    }

    var body: some View { DebtListScreen(activity: activity) }
}
