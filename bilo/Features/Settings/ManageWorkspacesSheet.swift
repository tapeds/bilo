import SwiftUI
import SwiftData

struct ManageWorkspacesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var workspaces: [String]
    @Binding var selectedWorkspace: String
    @State private var workspaceName = ""
    @State private var currency = "IDR"

    private let currencies = ["IDR", "JPY", "USD"]

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Your workspaces")
                            .font(.system(size: 12, weight: .bold)).tracking(1.1).foregroundStyle(Palette.muted)
                        VStack(spacing: 0) {
                            ForEach(workspaces, id: \.self) { workspace in
                                Button { selectedWorkspace = workspace } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "square.grid.2x2.fill")
                                            .font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.system)
                                            .frame(width: 38, height: 38)
                                            .background(Palette.system.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                                        Text(workspace).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                                        Spacer()
                                        if selectedWorkspace == workspace {
                                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.system)
                                        }
                                    }
                                    .padding(12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 11) {
                        Text("Create workspace")
                            .font(.system(size: 12, weight: .bold)).tracking(1.1).foregroundStyle(Palette.muted)
                        HStack(spacing: 10) {
                            TextField("Workspace name", text: $workspaceName)
                                .font(.system(size: 16, weight: .medium))
                                .tint(Palette.system)
                                .padding(.horizontal, 14).frame(height: 48)
                                .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            Menu {
                                ForEach(currencies, id: \.self) { option in
                                    Button(option) { currency = option }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Text(currency).font(.system(size: 15, weight: .semibold))
                                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                                }
                                .foregroundStyle(Palette.ink)
                                .padding(.horizontal, 12).frame(height: 48)
                                .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                        Button(action: createWorkspace) {
                            Text("Create workspace")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Palette.paper)
                                .frame(maxWidth: .infinity).frame(height: 50)
                                .background(workspaceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Palette.muted : Palette.system,
                                            in: Capsule())
                        }
                        .disabled(workspaceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .padding(20)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Manage workspaces")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(Palette.system)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    private func createWorkspace() {
        let name = workspaceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let workspace = "\(name) · \(currency)"
        if !workspaces.contains(workspace) {
            workspaces.append(workspace)
        }
        selectedWorkspace = workspace
        workspaceName = ""
    }
}
