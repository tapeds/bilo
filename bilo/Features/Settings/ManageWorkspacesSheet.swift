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
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your workspaces")
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            ForEach(sortedWorkspaces) { workspace in
                                workspaceRow(workspace)
                                if workspace.id != sortedWorkspaces.last?.id {
                                    Rectangle()
                                        .fill(Palette.hairline)
                                        .frame(height: 1)
                                        .padding(.leading, 48)
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .biloCard(cornerRadius: 14)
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
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 36)
            }
            .biloSheetEdgeFade()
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
                }
            }
            .sheet(item: $editingWorkspace) { ws in
                WorkspaceEditorSheet(workspace: ws)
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
        .presentationBackground(Palette.paper)
    }

    private func workspaceRow(_ workspace: FinanceWorkspace) -> some View {
        let isSelected = activeWorkspace?.id == workspace.id
        let color = CategoryStyle.color(named: workspace.colorName)

        return HStack(spacing: 12) {
            Button {
                selectWorkspace(workspace)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: workspace.icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(color)
                        .frame(width: 22)

                    Text(workspace.name)
                        .font(.cabin(size: 15, weight: .medium))
                        .foregroundStyle(Palette.ink)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            currencySelector(for: workspace)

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

            if !workspace.isDefault {
                Button {
                    editingWorkspace = workspace
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit \(workspace.name)")

                Button {
                    workspaceToDelete = workspace
                    showingDeleteAlert = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Palette.coral)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete \(workspace.name)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
    }

    private func currencySelector(for workspace: FinanceWorkspace) -> some View {
        Menu {
            ForEach(WorkspaceManager.availableCurrencies, id: \.self) { code in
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
        FinanceLedger(modelContext: modelContext).updateCurrency(
            for: workspace,
            to: code,
            activeWorkspaceId: activeWorkspace?.id
        )
    }

    private func selectWorkspace(_ workspace: FinanceWorkspace) {
        withAnimation(.biloSelection) {
            activeWorkspaceIdString = workspace.id.uuidString
        }
        FinanceSyncEngine.shared.refreshWidget(from: modelContext, activeWorkspaceIdString: workspace.id.uuidString)
    }

    private func delete(_ workspace: FinanceWorkspace) {
        let wasActive = activeWorkspace?.id == workspace.id
        withAnimation(.biloData) {
            FinanceLedger(modelContext: modelContext).deleteWorkspace(workspace)
            if wasActive {
                let fallback = WorkspaceManager.ensureDefaultWorkspace(in: modelContext)
                activeWorkspaceIdString = fallback.id.uuidString
            }
        }
    }
}
