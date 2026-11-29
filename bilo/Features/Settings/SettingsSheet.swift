import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""
    @AppStorage(UpcomingBillsWindow.storageKey) private var upcomingWindowDays: Int = UpcomingBillsWindow.defaultDays

    @State private var showingWorkspaceManager = false
    @State private var showingResetAlert = false
    @State private var showingCSVExporter = false
    @State private var showingCSVImporter = false
    @State private var exportDocument = CSVTransactionDocument()
    @State private var csvStatusAlertTitle = ""
    @State private var csvStatusAlertMessage = ""
    @State private var showingCSVStatusAlert = false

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

                Button {
                    exportDocument = CSVTransactionDocument(csvText: TransactionCSVService.exportCSV(from: modelContext))
                    showingCSVExporter = true
                } label: {
                    settingsRow(
                        "Export transactions (CSV)",
                        icon: "square.and.arrow.up"
                    )
                }
                .buttonStyle(.biloSpring(scale: 0.98))
                .accessibilityIdentifier("settings.exportCSVButton")

                Button {
                    showingCSVImporter = true
                } label: {
                    settingsRow(
                        "Import transactions (CSV)",
                        icon: "square.and.arrow.down"
                    )
                }
                .buttonStyle(.biloSpring(scale: 0.98))
                .accessibilityIdentifier("settings.importCSVButton")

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

                Text("Inspired by Basil from Swapnil Bapat")
                    .font(.cabin(size: 12, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("settings.inspirationFooter")
            }
            }
            .padding(16)
            .background(Palette.paper.ignoresSafeArea())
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
                    FinanceSyncCoordinator.resetAllData(in: modelContext)
                    dismiss()
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This will permanently delete all transactions, accounts, categories, and bills, and reset preferences to default. This action cannot be undone.")
            }
            .alert(csvStatusAlertTitle, isPresented: $showingCSVStatusAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(csvStatusAlertMessage)
            }
            .fileExporter(
                isPresented: $showingCSVExporter,
                document: exportDocument,
                contentType: .commaSeparatedText,
                defaultFilename: TransactionCSVService.defaultExportFilename()
            ) { result in
                if case .failure(let error) = result {
                    csvStatusAlertTitle = "Export Failed"
                    csvStatusAlertMessage = error.localizedDescription
                    showingCSVStatusAlert = true
                }
            }
            .fileImporter(
                isPresented: $showingCSVImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleCSVImport(result)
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
        // 1. Update active workspace's currency
        if let active = activeWorkspace {
            active.currencyCode = code
        }

        // 2. Keep default workspace in sync if active workspace is default or not found
        if activeWorkspace?.isDefault == true || activeWorkspace == nil {
            if let defaultWs = workspaces.first(where: { $0.isDefault }) {
                defaultWs.currencyCode = code
            }
        }

        // 3. Keep preferences in sync
        if let preference = preferences.first {
            preference.currencyCode = code
        } else {
            modelContext.insert(FinancePreferences(cycleStartDay: monthStartDay, currencyCode: code))
        }

        FinanceSyncCoordinator.saveAndSync(modelContext)
    }

    private func handleCSVImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            csvStatusAlertTitle = "Import Failed"
            csvStatusAlertMessage = error.localizedDescription
            showingCSVStatusAlert = true
        case .success(let urls):
            guard let url = urls.first else { return }
            let didStartAccessing = url.startAccessingSecurityScopedResource()
            defer {
                if didStartAccessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            do {
                let data = try Data(contentsOf: url)
                guard let csvText = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                    csvStatusAlertTitle = "Import Failed"
                    csvStatusAlertMessage = "Could not decode the selected CSV file."
                    showingCSVStatusAlert = true
                    return
                }

                let summary = TransactionCSVService.importCSV(csvText, into: modelContext)
                csvStatusAlertTitle = "Import Complete"
                var lines = ["Imported \(summary.importedCount) transaction\(summary.importedCount == 1 ? "" : "s")."]
                if summary.skippedCount > 0 {
                    lines.append("Skipped \(summary.skippedCount) duplicate or invalid row\(summary.skippedCount == 1 ? "" : "s").")
                }
                if summary.createdWorkspacesCount > 0 {
                    lines.append("Created \(summary.createdWorkspacesCount) new workspace\(summary.createdWorkspacesCount == 1 ? "" : "s").")
                }
                if summary.createdAccountsCount > 0 {
                    lines.append("Created \(summary.createdAccountsCount) new account\(summary.createdAccountsCount == 1 ? "" : "s").")
                }
                if summary.createdCategoriesCount > 0 {
                    lines.append("Created \(summary.createdCategoriesCount) new categor\(summary.createdCategoriesCount == 1 ? "y" : "ies").")
                }
                csvStatusAlertMessage = lines.joined(separator: "\n")
                showingCSVStatusAlert = true
            } catch {
                csvStatusAlertTitle = "Import Failed"
                csvStatusAlertMessage = error.localizedDescription
                showingCSVStatusAlert = true
            }
        }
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
