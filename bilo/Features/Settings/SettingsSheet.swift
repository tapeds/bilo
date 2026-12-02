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
                VStack(alignment: .leading, spacing: 22) {
                    settingsGroup("Workspace & budget") {
                        Button {
                            showingWorkspaceManager = true
                        } label: {
                            settingsRow("Workspace management", detail: activeWorkspace?.name ?? "Default", icon: "square.grid.2x2")
                        }
                        .buttonStyle(.biloRow)

                        rowDivider

                        NavigationLink {
                            ManageCategoriesView()
                        } label: {
                            settingsRow("Category management", icon: "slider.horizontal.3")
                        }
                        .buttonStyle(.biloRow)

                        rowDivider

                        currencyPickerRow

                        if let active = activeWorkspace {
                            rowDivider

                            NavigationLink {
                                MonthlyCycleSettingsView(workspace: active)
                            } label: {
                                settingsRow("Monthly cycle", detail: monthlyCycleSummary, icon: "calendar")
                            }
                            .buttonStyle(.biloRow)
                            .accessibilityIdentifier("settings.monthlyCycleButton")
                        }
                    }

                    settingsGroup("Bills & automation") {
                        upcomingBillsRow

                        rowDivider

                        NavigationLink {
                            NotificationShortcutGuideView()
                        } label: {
                            settingsRow("Notification shortcut", icon: "bell.badge")
                        }
                        .buttonStyle(.biloRow)
                        .accessibilityIdentifier("settings.notificationShortcutButton")
                    }

                    settingsGroup("Data") {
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
                            settingsRow("Export backup", icon: "square.and.arrow.up")
                        }
                        .buttonStyle(.biloRow)
                        .accessibilityIdentifier("settings.exportBackupButton")

                        rowDivider

                        Button {
                            showingBackupImporter = true
                        } label: {
                            settingsRow("Import backup", icon: "square.and.arrow.down")
                        }
                        .buttonStyle(.biloRow)
                        .accessibilityIdentifier("settings.importBackupButton")
                    }

                    Button {
                        showingResetAlert = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "trash")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Palette.coral)
                                .frame(width: 22)
                            Text("Reset all data")
                                .font(.cabin(size: 15, weight: .medium))
                                .foregroundStyle(Palette.coral)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 50)
                        .biloCard(cornerRadius: 14)
                    }
                    .buttonStyle(.biloRow)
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
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("settings.inspirationFooter")
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .biloSheetEdgeFade()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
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
        .presentationBackground(Palette.paper)
    }

    private func settingsGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .biloCard(cornerRadius: 14)
        }
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Palette.hairline)
            .frame(height: 1)
            .padding(.leading, 48)
    }

    private var currencyPickerRow: some View {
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
            HStack(spacing: 12) {
                Image(systemName: "banknote")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 22)
                Text("Currency")
                    .font(.cabin(size: 15, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Spacer()
                HStack(spacing: 4) {
                    Text(currencyCode)
                        .font(.cabin(size: 14, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.muted.opacity(0.6))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloRow)
        .accessibilityIdentifier("settings.currencyPicker")
    }

    private var upcomingBillsRow: some View {
        let normalizedDays = UpcomingBillsWindow.normalizedDays(upcomingWindowDays)
        return Menu {
            ForEach(UpcomingBillsWindow.presetOptions, id: \.self) { days in
                Button {
                    upcomingWindowDays = UpcomingBillsWindow.normalizedDays(days)
                } label: {
                    if normalizedDays == days {
                        Label("Next \(days) days", systemImage: "checkmark")
                    } else {
                        Text("Next \(days) days")
                    }
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "clock")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 22)
                Text("Upcoming bills")
                    .font(.cabin(size: 15, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Spacer()
                HStack(spacing: 4) {
                    Text("Next \(normalizedDays) days")
                        .font(.cabin(size: 14, weight: .medium))
                        .foregroundStyle(Palette.muted)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.muted.opacity(0.6))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.biloRow)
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
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Palette.muted)
                .frame(width: 22)
            Text(title)
                .font(.cabin(size: 15, weight: .medium))
                .foregroundStyle(Palette.ink)
            Spacer()
            if !detail.isEmpty {
                Text(detail)
                    .font(.cabin(size: 14, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.muted.opacity(0.6))
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .contentShape(Rectangle())
    }
}

#Preview {
    SettingsSheet()
        .modelContainer(for: FinanceSchema.models, inMemory: true)
        .preferredColorScheme(.dark)
}
