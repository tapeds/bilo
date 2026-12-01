import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @Query private var accounts: [FinanceAccount]
    @Query private var categories: [FinanceCategory]
    @Query private var transactions: [FinanceTransaction]
    @Query private var bills: [FinanceBill]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""
    @AppStorage(UpcomingBillsWindow.storageKey) private var upcomingWindowDays: Int = UpcomingBillsWindow.defaultDays

    @State private var showingWorkspaceManager = false
    @State private var showingResetAlert = false
    @State private var showingBackupExporter = false
    @State private var showingBackupImporter = false
    @State private var exportDocument = FinanceBackupDocument()
    @State private var backupStatusAlertTitle = ""
    @State private var backupStatusAlertMessage = ""
    @State private var showingBackupStatusAlert = false

    private var hasExistingData: Bool {
        !accounts.isEmpty || !categories.isEmpty || !transactions.isEmpty || !bills.isEmpty
    }

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var fallbackStartDay: Int { preferences.first?.cycleStartDay ?? 1 }
    private var cycleRule: CycleRule {
        activeWorkspace?.resolvedCycleRule(fallbackStartDay: fallbackStartDay) ?? CycleRule(startDay: fallbackStartDay)
    }
    private var monthStartDay: Int { cycleRule.startDay }
    private var monthlyCycleSummary: String {
        var parts = ["Day \(cycleRule.startDay)"]
        if cycleRule.weekendRule != .none {
            parts.append(cycleRule.weekendRule.label)
        }
        if !cycleRule.overrides.isEmpty {
            parts.append("\(cycleRule.overrides.count) custom")
        }
        return parts.joined(separator: " · ")
    }
    private var currencyCode: String {
        activeWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    showingWorkspaceManager = true
                } label: {
                    settingsRow("Workspace management", detail: activeWorkspace?.name ?? "Default", icon: "square.grid.2x2")
                }
                .buttonStyle(.biloSpring(scale: 0.98))

                NavigationLink {
                    ManageCategoriesView()
                } label: {
                    settingsRow("Category management", icon: "slider.horizontal.3")
                }
                .buttonStyle(.biloSpring(scale: 0.98))

                currencyPickerSection

                if let active = activeWorkspace {
                    NavigationLink {
                        MonthlyCycleSettingsView(workspace: active)
                    } label: {
                        HStack(spacing: 13) {
                            Image(systemName: "calendar")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Palette.system)
                                .frame(width: 36, height: 36)
                                .background(Palette.accent.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Monthly cycle")
                                    .font(.cabin(size: 15, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                HStack(spacing: 4) {
                                    Text(monthlyCycleSummary)
                                        .font(.cabin(size: 12, weight: .semibold))
                                        .foregroundStyle(Palette.system)
                                        .lineLimit(1)
                                    Text("· \(active.name)")
                                        .font(.cabin(size: 12, weight: .medium))
                                        .foregroundStyle(Palette.muted)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                        }
                        .padding(13)
                        .biloCard(cornerRadius: 16)
                    }
                    .buttonStyle(.biloSpring(scale: 0.98))
                    .accessibilityIdentifier("settings.monthlyCycleButton")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Upcoming bills").font(.cabin(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
                    HStack {
                        Text("Show bills due in").font(.cabin(size: 14, weight: .semibold)).foregroundStyle(Palette.ink)
                        Spacer()
                        Picker(
                            "Show bills due in",
                            selection: Binding(
                                get: { UpcomingBillsWindow.normalizedDays(upcomingWindowDays) },
                                set: { upcomingWindowDays = UpcomingBillsWindow.normalizedDays($0) }
                            )
                        ) {
                            ForEach(UpcomingBillsWindow.presetOptions, id: \.self) { days in
                                Text("Next \(days) days").tag(days)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(Palette.system)
                    }
                }
                .padding(14)
                .biloCard(cornerRadius: 16)

                NavigationLink {
                    NotificationShortcutGuideView()
                } label: {
                    settingsRow("Notification shortcut", icon: "bell.badge")
                }
                .buttonStyle(.biloSpring(scale: 0.98))
                .accessibilityIdentifier("settings.notificationShortcutButton")

                Button {
                    do {
                        let data = try FinanceBackupService.exportBackupData(from: modelContext)
                        exportDocument = FinanceBackupDocument(data: data)
                        showingBackupExporter = true
                    } catch {
                        backupStatusAlertTitle = "Export Failed"
                        backupStatusAlertMessage = error.localizedDescription
                        showingBackupStatusAlert = true
                    }
                } label: {
                    settingsRow(
                        "Export backup",
                        icon: "square.and.arrow.up"
                    )
                }
                .buttonStyle(.biloSpring(scale: 0.98))
                .accessibilityIdentifier("settings.exportBackupButton")

                Button {
                    showingBackupImporter = true
                } label: {
                    settingsRow(
                        "Import backup",
                        icon: "square.and.arrow.down"
                    )
                }
                .buttonStyle(.biloSpring(scale: 0.98))
                .accessibilityIdentifier("settings.importBackupButton")

                Button {
                    showingResetAlert = true
                } label: {
                    HStack(spacing: 13) {
                        Image(systemName: "trash")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Palette.coral)
                            .frame(width: 36, height: 36)
                            .background(Palette.coral.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                        Text("Reset all data")
                            .font(.cabin(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.coral)
                        Spacer()
                    }
                    .padding(13)
                    .biloCard(cornerRadius: 16)
                }
                .buttonStyle(.biloSpring(scale: 0.98))
                .accessibilityIdentifier("settings.resetAllDataButton")

                VStack(spacing: 4) {
                    Text("bilo by Farrell Matthew Lim")
                        .font(.cabin(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.ink.opacity(0.75))
                    Text("Inspired by Basil from Swapnil Bapat")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
                .padding(.bottom, 8)
                .accessibilityIdentifier("settings.inspirationFooter")
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 32)
            }
            .overlay {
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Palette.paper, Palette.paper.opacity(0.86), Palette.paper.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 88)

                    Spacer()

                    LinearGradient(
                        colors: [Palette.paper.opacity(0), Palette.paper.opacity(0.92), Palette.paper],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 56)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.system)
                }
            }
            .alert("Reset All Data?", isPresented: $showingResetAlert) {
                Button("Delete Everything", role: .destructive) {
                    FinanceLedger(modelContext: modelContext).resetAllData()
                    dismiss()
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This will permanently delete all transactions, accounts, categories, and bills, and reset preferences to default. This action cannot be undone.")
            }
            .alert(backupStatusAlertTitle, isPresented: $showingBackupStatusAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(backupStatusAlertMessage)
            }
            .fileExporter(
                isPresented: $showingBackupExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: FinanceBackupService.defaultExportFilename()
            ) { result in
                if case .failure(let error) = result {
                    backupStatusAlertTitle = "Export Failed"
                    backupStatusAlertMessage = error.localizedDescription
                    showingBackupStatusAlert = true
                }
            }
            .sheet(isPresented: $showingBackupImporter) {
                BackupImportSheet(
                    hasExistingData: hasExistingData,
                    onRestored: { summary in
                        presentImportSummary(summary)
                    }
                )
            }
            .sheet(isPresented: $showingWorkspaceManager) {
                ManageWorkspacesSheet()
            }
            .onAppear {
                WorkspaceManager.ensureDefaultWorkspace(in: modelContext)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    private var currencyPickerSection: some View {
        Menu {
            ForEach(WorkspaceManager.availableCurrencies, id: \.self) { code in
                Button {
                    updateCurrency(code)
                } label: {
                    if currencyCode == code {
                        Label(code, systemImage: "checkmark")
                    } else {
                        Text(code)
                    }
                }
            }
        } label: {
            HStack(spacing: 13) {
                Image(systemName: "banknote")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Palette.system)
                    .frame(width: 36, height: 36)
                    .background(Palette.accent.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Currency")
                        .font(.cabin(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    HStack(spacing: 4) {
                        Text(currencyCode)
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.system)
                        if let active = activeWorkspace {
                            Text("· \(active.name)")
                                .font(.cabin(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(13)
            .biloCard(cornerRadius: 16)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.currencyPicker")
    }

    private func updateCurrency(_ code: String) {
        FinanceLedger(modelContext: modelContext).updateCurrency(
            for: activeWorkspace,
            to: code,
            activeWorkspaceId: activeWorkspace?.id,
            fallbackCycleStartDay: monthStartDay
        )
    }

    private func presentImportSummary(_ summary: BackupImportSummary) {
        backupStatusAlertTitle = summary.mode == .replace ? "Backup Restored" : "Backup Merged"
        var lines: [String] = []
        if summary.workspacesCount > 0 {
            lines.append("\(summary.workspacesCount) workspace\(summary.workspacesCount == 1 ? "" : "s")")
        }
        if summary.accountsCount > 0 {
            lines.append("\(summary.accountsCount) account\(summary.accountsCount == 1 ? "" : "s")")
        }
        if summary.categoriesCount > 0 {
            lines.append("\(summary.categoriesCount) categor\(summary.categoriesCount == 1 ? "y" : "ies")")
        }
        if summary.billsCount > 0 {
            lines.append("\(summary.billsCount) bill\(summary.billsCount == 1 ? "" : "s")")
        }
        if summary.transactionsCount > 0 {
            lines.append("\(summary.transactionsCount) transaction\(summary.transactionsCount == 1 ? "" : "s")")
        }
        if summary.splitsCount > 0 {
            lines.append("\(summary.splitsCount) split\(summary.splitsCount == 1 ? "" : "s")")
        }
        if summary.budgetShiftsCount > 0 {
            lines.append("\(summary.budgetShiftsCount) budget shift\(summary.budgetShiftsCount == 1 ? "" : "s")")
        }
        if summary.skippedTransactionsCount > 0 {
            lines.append("Skipped \(summary.skippedTransactionsCount) duplicate transaction\(summary.skippedTransactionsCount == 1 ? "" : "s").")
        }
        backupStatusAlertMessage = lines.isEmpty ? "No new data was added." : lines.joined(separator: "\n")
        showingBackupStatusAlert = true
    }

    private func settingsRow(_ title: String, detail: String = "", icon: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.system)
                .frame(width: 36, height: 36).background(Palette.accent.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.cabin(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                if !detail.isEmpty {
                    Text(detail).font(.cabin(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
        }
        .padding(13)
        .biloCard(cornerRadius: 16)
    }
}

#Preview {
    SettingsSheet()
        .modelContainer(for: FinanceSchema.models, inMemory: true)
        .preferredColorScheme(.dark)
}
