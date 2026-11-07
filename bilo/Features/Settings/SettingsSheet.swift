import SwiftUI
import SwiftData

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var preferences: [FinancePreferences]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    @State private var showingWorkspaceManager = false
    @State private var showingResetAlert = false

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var monthStartDay: Int { preferences.first?.cycleStartDay ?? 1 }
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
                VStack(alignment: .leading, spacing: 8) {
                    Text("Monthly cycle").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Month starts on").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.ink)
                            Text("Used by activity and bills calendar").font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.muted)
                        }
                        Spacer()
                        Picker("Month starts on", selection: Binding(get: { monthStartDay }, set: updateCycleDay)) {
                            ForEach(1...31, id: \.self) { day in Text("\(day)").tag(day) }
                        }
                        .pickerStyle(.menu)
                        .tint(Palette.system)
                    }
                }
                .padding(14)
                .biloCard(cornerRadius: 16)

                Button {
                    showingResetAlert = true
                } label: {
                    HStack(spacing: 13) {
                        Image(systemName: "trash")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Palette.coral)
                            .frame(width: 36, height: 36)
                            .background(Palette.coral.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Reset all data")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Palette.coral)
                            Text("Permanently delete everything and start fresh")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Palette.muted)
                        }
                        Spacer()
                    }
                    .padding(13)
                    .biloCard(cornerRadius: 16)
                }
                .buttonStyle(.biloSpring(scale: 0.98))
                .accessibilityIdentifier("settings.resetAllDataButton")

                Text("Inspired by Basil from Swapnil Bapat")
                    .font(.system(size: 12, weight: .medium))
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
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.foregroundStyle(Palette.ink) } }
            .alert("Reset All Data?", isPresented: $showingResetAlert) {
                Button("Delete Everything", role: .destructive) {
                    FinanceSyncCoordinator.resetAllData(in: modelContext)
                    dismiss()
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This will permanently delete all transactions, accounts, categories, and bills, and reset preferences to default. This action cannot be undone.")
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

    private let availableCurrencies = [
        "IDR", "USD", "EUR", "JPY", "GBP", "SGD", "AUD", "CAD", "CHF", "CNY", "KRW", "MYR", "THB"
    ]

    private var currencyPickerSection: some View {
        Menu {
            ForEach(availableCurrencies, id: \.self) { code in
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
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    HStack(spacing: 4) {
                        Text(currencyCode)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.system)
                        if let active = activeWorkspace {
                            Text("· \(active.name)")
                                .font(.system(size: 12, weight: .medium))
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
        TodayWidgetDataManager.shared.update(from: modelContext)
    }

    private func updateCycleDay(_ day: Int) {
        if let preference = preferences.first {
            preference.cycleStartDay = day
        } else {
            modelContext.insert(FinancePreferences(cycleStartDay: day))
        }
        FinanceSyncCoordinator.saveAndSync(modelContext)
    }

    private func settingsRow(_ title: String, detail: String = "", icon: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.system)
                .frame(width: 36, height: 36).background(Palette.accent.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink)
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
        }
        .padding(13)
        .biloCard(cornerRadius: 16)
    }
}
