import SwiftUI
import SwiftData

struct ManageWorkspacesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \FinanceWorkspace.createdAt) private var allWorkspaces: [FinanceWorkspace]
    @Query private var preferences: [FinancePreferences]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    @State private var editingWorkspace: FinanceWorkspace? = nil
    @State private var showingCreateSheet = false
    @State private var workspaceToDelete: FinanceWorkspace? = nil
    @State private var showingDeleteAlert = false

    private var sortedWorkspaces: [FinanceWorkspace] {
        allWorkspaces.sorted { a, b in
            if a.isDefault != b.isDefault {
                return a.isDefault && !b.isDefault
            }
            return a.createdAt < b.createdAt
        }
    }

    private var activeWorkspace: FinanceWorkspace? {
        WorkspaceManager.resolveActiveWorkspace(from: allWorkspaces, activeIdString: activeWorkspaceIdString)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("YOUR WORKSPACES")
                            .font(.cabin(size: 12, weight: .bold)).tracking(1.1).foregroundStyle(Palette.muted)

                        VStack(spacing: 0) {
                            ForEach(sortedWorkspaces) { workspace in
                                workspaceRow(workspace)
                                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                                if workspace.id != sortedWorkspaces.last?.id {
                                    Divider()
                                        .background(Palette.line)
                                        .padding(.leading, 64)
                                }
                            }
                        }
                        .biloCard(cornerRadius: 18)
                        .animation(.biloData, value: sortedWorkspaces.map(\.id))
                        .animation(.biloSelection, value: activeWorkspaceIdString)
                    }

                    Button {
                        showingCreateSheet = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 18, weight: .semibold))
                            Text("New workspace")
                                .font(.cabin(size: 16, weight: .semibold))
                        }
                        .foregroundStyle(Palette.paper)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Palette.system, in: Capsule())
                    }
                    .buttonStyle(.biloSpring(scale: 0.98))
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Manage workspaces")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.system)
                }
            }
            .sheet(isPresented: $showingCreateSheet) {
                WorkspaceEditorSheet { newWs in
                    activeWorkspaceIdString = newWs.id.uuidString
                    TodayWidgetDataManager.shared.update(from: modelContext)
                }
            }
            .sheet(item: $editingWorkspace) { ws in
                WorkspaceEditorSheet(workspace: ws) { updated in
                    TodayWidgetDataManager.shared.update(from: modelContext)
                }
            }
            .alert("Delete Workspace?", isPresented: $showingDeleteAlert, presenting: workspaceToDelete) { ws in
                Button("Delete", role: .destructive) {
                    delete(ws)
                }
                Button("Cancel", role: .cancel) {}
            } message: { ws in
                Text("Are you sure you want to delete \"\(ws.name)\"? All of its transactions, categories, accounts, and bills will be permanently removed. This cannot be undone.")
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

    private func workspaceRow(_ workspace: FinanceWorkspace) -> some View {
        let isSelected = activeWorkspace?.id == workspace.id
        let color = CategoryStyle.color(named: workspace.colorName)

        return HStack(spacing: 12) {
            Button {
                selectWorkspace(workspace)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: workspace.icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(color)
                        .frame(width: 40, height: 40)
                        .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(workspace.name)
                                .font(.cabin(size: 16, weight: .semibold))
                                .foregroundStyle(Palette.ink)

                            if workspace.isDefault {
                                Text("DEFAULT")
                                    .font(.cabin(size: 9, weight: .heavy))
                                    .tracking(0.6)
                                    .foregroundStyle(Palette.system)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Palette.system.opacity(0.15), in: Capsule())
                            }
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer()

            // Inline currency selector for this workspace
            currencySelector(for: workspace)

            // Selection indicator
            Button {
                selectWorkspace(workspace)
            } label: {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Palette.system)
                } else {
                    Circle()
                        .strokeBorder(Palette.line, lineWidth: 1.5)
                        .frame(width: 18, height: 18)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSelected ? "Selected workspace" : "Select \(workspace.name)")

            // Actions for custom workspaces
            if !workspace.isDefault {
                // Edit button
                Button {
                    editingWorkspace = workspace
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 32, height: 32)
                        .background(Palette.line.opacity(0.5), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit \(workspace.name)")

                // Delete button
                Button {
                    workspaceToDelete = workspace
                    showingDeleteAlert = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.coral)
                        .frame(width: 32, height: 32)
                        .background(Palette.coral.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete \(workspace.name)")
            }
        }
        .padding(14)
    }

    private func currencySelector(for workspace: FinanceWorkspace) -> some View {
        Menu {
            ForEach(availableCurrencies, id: \.self) { code in
                Button {
                    updateCurrency(for: workspace, to: code)
                } label: {
                    if workspace.currencyCode == code {
                        Label(code, systemImage: "checkmark")
                    } else {
                        Text(code)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(workspace.currencyCode)
                    .font(.cabin(size: 12, weight: .bold))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(Palette.system)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Palette.system.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Change currency for \(workspace.name), currently \(workspace.currencyCode)")
    }

    private func updateCurrency(for workspace: FinanceWorkspace, to code: String) {
        workspace.currencyCode = code

        // Keep preferences in sync if this is default or currently active
        if workspace.isDefault || activeWorkspace?.id == workspace.id {
            if let preference = preferences.first {
                preference.currencyCode = code
            } else {
                modelContext.insert(FinancePreferences(cycleStartDay: 1, currencyCode: code))
            }
        }

        FinanceSyncCoordinator.saveAndSync(modelContext)
        TodayWidgetDataManager.shared.update(from: modelContext)
    }

    private func selectWorkspace(_ workspace: FinanceWorkspace) {
        withAnimation(.biloSelection) {
            activeWorkspaceIdString = workspace.id.uuidString
        }
        TodayWidgetDataManager.shared.update(from: modelContext)
    }

    private func delete(_ workspace: FinanceWorkspace) {
        let wasActive = activeWorkspace?.id == workspace.id
        withAnimation(.biloData) {
            WorkspaceManager.deleteWorkspace(workspace, in: modelContext)
            if wasActive {
                let fallback = WorkspaceManager.ensureDefaultWorkspace(in: modelContext)
                activeWorkspaceIdString = fallback.id.uuidString
            }
        }
        TodayWidgetDataManager.shared.update(from: modelContext)
    }
}
