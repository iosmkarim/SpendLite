//
//  DeveloperScreen.swift
//  SpendLite
//

#if DEBUG
import SwiftUI
import UserNotifications
import WidgetKit
import CoreData

/// Debug builds only (Settings → Developer). Never compiled into TestFlight / App Store builds.
struct DeveloperScreen: View {
    @Environment(\.container) private var container
    @EnvironmentObject private var pro: ProStore
    @EnvironmentObject private var income: IncomeStore
    @EnvironmentObject private var debts: DebtStore
    @AppStorage(AppSettings.Key.hasCompletedOnboarding) private var hasCompletedOnboarding = false

    @State private var forcePro = false
    @State private var isWorking = false
    @State private var message: String?
    @State private var confirmingErase = false
    @State private var counts = ""

    var body: some View {
        Form {
            Section {
                Toggle("Unlock Pro (debug)", isOn: $forcePro)
                    .tint(.brand)
                    .accessibilityIdentifier("developer.forcePro")
                LabeledContent("Pro right now", value: pro.isPro ? "Unlocked" : "Locked")
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("developer.proState")
            } header: {
                SectionTitle("Pro")
            } footer: {
                Text("Turns on every Pro feature without buying. Turning it off goes back to the real purchase state.")
            }
            .listRowBackground(Color.formRowBackground)

            Section {
                Button("Load Demo Data") { run("Demo data loaded") { try await DemoData.load(into: container) } }
                    .accessibilityIdentifier("developer.loadDemo")
                Button("Erase All Data", role: .destructive) { confirmingErase = true }
                    .accessibilityIdentifier("developer.erase")
                LabeledContent("Stored", value: counts)
            } header: {
                SectionTitle("Data")
            } footer: {
                Text("Demo data: 3 months of spending, Salary + Freelance, 3 goals, a credit card and 2 subscriptions. Erase keeps your budget and settings.")
            }
            .listRowBackground(Color.formRowBackground)

            Section {
                Button("Show Welcome Screens") { hasCompletedOnboarding = false }
                Button("Send Test Notification (5 s)") { sendTestNotification() }
                Button("Reload Widgets") {
                    container.widgetSync?.refresh()
                    WidgetCenter.shared.reloadAllTimelines()
                    message = "Widgets reloaded"
                }
            } header: {
                SectionTitle("App")
            }
            .listRowBackground(Color.formRowBackground)

            Section {
                LabeledContent("Version", value: Self.version)
                LabeledContent("Database") {
                    Text(container.coreData.container.persistentStoreDescriptions.first?.url?.path ?? "-")
                        .font(.caption2)
                        .textSelection(.enabled)
                }
            } header: {
                SectionTitle("Info")
            }
            .listRowBackground(Color.formRowBackground)
        }
        .scrollContentBackground(.hidden)
        .background(Color.appBackground)
        .navigationTitle("Developer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .disabled(isWorking)
        .overlay { if isWorking { ProgressView().controlSize(.large) } }
        .onAppear {
            forcePro = pro.debugForcePro
            refreshCounts()
        }
        .onChange(of: forcePro) { _, on in pro.debugForcePro = on }
        .alert("Erase all data?", isPresented: $confirmingErase) {
            Button("Cancel", role: .cancel) {}
            Button("Erase", role: .destructive) { run("All data erased") { try await DemoData.eraseAll(in: container) } }
        } message: {
            Text("Expenses, goals, incomes, debts and recurring expenses are deleted.")
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private func run(_ done: String, _ work: @escaping () async throws -> Void) {
        isWorking = true
        Task {
            do {
                try await work()
                message = done
            } catch {
                message = error.localizedDescription
            }
            isWorking = false
            refreshCounts()
        }
    }

    private func refreshCounts() {
        Task {
            let expenses = await container.expenses.expensesPublisher.firstValue().count
            let goals = await container.goals.goalsPublisher.firstValue().count
            counts = "\(expenses) expenses · \(goals) goals · \(income.sources.count) incomes · \(debts.debts.count) debts"
        }
    }

    private func sendTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "SpendLite test"
        content.body = "Notifications are working."
        let request = UNNotificationRequest(identifier: "debug.test", content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false))
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            UNUserNotificationCenter.current().add(request)
        }
        message = "Sending in 5 seconds. Leave the app to see it."
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }
}
#endif
