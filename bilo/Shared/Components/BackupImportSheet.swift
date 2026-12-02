import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct BackupImportSheet: View {
    var hasExistingData: Bool = false
    var primaryActionTitle: String? = nil
    let onRestored: (BackupImportSummary) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var showingFileImporter = false
    @State private var loadedPayload: FinanceBackupPayload?
    @State private var loadedFilename: String?
    @State private var preview: BackupImportPreview?
    @State private var impact: BackupImportImpact?
    @State private var importMode: BackupImportMode = .replace
    @State private var selectedDetent: PresentationDetent
    @State private var errorMessage: String?
    @Namespace private var modeNamespace

    init(
        hasExistingData: Bool = false,
        primaryActionTitle: String? = nil,
        initialPreview: BackupImportPreview? = nil,
        initialImpact: BackupImportImpact? = nil,
        initialFilename: String? = nil,
        onRestored: @escaping (BackupImportSummary) -> Void
    ) {
        self.hasExistingData = hasExistingData
        self.primaryActionTitle = primaryActionTitle
        self.onRestored = onRestored
        _preview = State(initialValue: initialPreview)
        _impact = State(initialValue: initialImpact)
        _loadedFilename = State(initialValue: initialFilename)
        _selectedDetent = State(initialValue: initialPreview == nil ? .height(230) : .large)
    }

    private var resolvedPrimaryTitle: String {
        if let primaryActionTitle { return primaryActionTitle }
        guard hasExistingData else { return "Restore backup" }
        return importMode == .replace ? "Replace & restore" : "Merge backup"
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                if let preview {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Review backup")
                            .font(.cabin(size: 22, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text(loadedFilename ?? "Selected backup file")
                            .font(.cabin(size: 13, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        entitySummaryGrid(preview)

                        if !preview.sampleTransactions.isEmpty {
                            Rectangle().fill(Palette.hairline).frame(height: 1)

                            VStack(spacing: 10) {
                                ForEach(Array(preview.sampleTransactions.enumerated()), id: \.offset) { _, row in
                                    HStack(spacing: 10) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(row.title)
                                                .font(.cabin(size: 14, weight: .semibold))
                                                .foregroundStyle(Palette.ink)
                                                .lineLimit(1)
                                            Text("\(row.categoryName.isEmpty ? row.type : row.categoryName) · \(row.accountName)")
                                                .font(.cabin(size: 12, weight: .medium))
                                                .foregroundStyle(Palette.muted)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Text(formattedSampleAmount(row, currencyCode: preview.currencyCode))
                                            .font(.cabin(size: 14, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(sampleAmountColor(for: row.type))
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                    .biloCard(cornerRadius: 14)

                    if hasExistingData {
                        VStack(alignment: .leading, spacing: 8) {
                            SegmentedPillPicker(
                                options: BackupImportMode.allCases,
                                selection: importMode,
                                namespace: modeNamespace,
                                pillId: "backupImportModePill",
                                label: { $0.rawValue },
                                activeTint: { mode in
                                    mode == .replace ? Palette.coral : Palette.green
                                },
                                onSelect: { importMode = $0 }
                            )

                            Text(modeExplanationText)
                                .font(.cabin(size: 12, weight: .semibold))
                                .foregroundStyle(importMode == .replace ? Palette.coral : Palette.muted)
                                .padding(.horizontal, 4)
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.cabin(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.coral)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Spacer(minLength: 12)

                    VStack(spacing: 8) {
                        sheetButton(resolvedPrimaryTitle, isDestructive: hasExistingData && importMode == .replace) {
                            performRestore()
                        }

                        Button {
                            showingFileImporter = true
                        } label: {
                            Text("Pick another file")
                                .font(.cabin(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Import backup")
                            .font(.cabin(size: 22, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text("Restores your workspaces, accounts, budgets, bills, and history.")
                            .font(.cabin(size: 14, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    Spacer(minLength: 16)

                    VStack(spacing: 12) {
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.cabin(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.coral)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        sheetButton("Choose backup file") {
                            showingFileImporter = true
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
            .background(Palette.paper.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.cabin(size: 15, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
            }
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleSelection(result)
            }
            .animation(.spring(response: 0.42, dampingFraction: 0.86), value: preview != nil)
        }
        .presentationDetents([.height(230), .large], selection: $selectedDetent)
        .presentationDragIndicator(.hidden)
    }

    private var modeExplanationText: String {
        if importMode == .replace {
            return "Replaces all current data on this device."
        }
        if let skipped = impact?.mergeSkippedTransactions, skipped > 0 {
            return "Adds new items only · \(skipped) duplicate transaction\(skipped == 1 ? "" : "s") skipped."
        }
        return "Keeps your current data and adds missing items."
    }

    private func entitySummaryGrid(_ preview: BackupImportPreview) -> some View {
        let current = impact?.current ?? BackupEntityCounts()
        let incoming = impact?.incoming ?? BackupEntityCounts(
            workspaces: preview.workspacesCount,
            accounts: preview.accountsCount,
            categories: preview.categoriesCount,
            bills: preview.billsCount,
            transactions: preview.transactionsCount,
            splits: preview.splitsCount,
            budgetShifts: preview.budgetShiftsCount
        )
        let added = impact?.mergeAdditions ?? incoming

        var items: [(label: String, current: Int, incoming: Int, added: Int)] = [
            ("Workspaces", current.workspaces, incoming.workspaces, added.workspaces),
            ("Accounts", current.accounts, incoming.accounts, added.accounts),
            ("Categories", current.categories, incoming.categories, added.categories),
            ("Bills", current.bills, incoming.bills, added.bills),
            ("Transactions", current.transactions, incoming.transactions, added.transactions)
        ]
        if incoming.splits > 0 || current.splits > 0 {
            items.append(("Splits", current.splits, incoming.splits, added.splits))
        }
        if incoming.budgetShifts > 0 || current.budgetShifts > 0 {
            items.append(("Shifts", current.budgetShifts, incoming.budgetShifts, added.budgetShifts))
        }

        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(items, id: \.label) { item in
                VStack(alignment: .leading, spacing: 2) {
                    if hasExistingData {
                        if importMode == .replace {
                            HStack(spacing: 4) {
                                Text("\(item.current)")
                                    .font(.cabin(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                Text("→")
                                    .font(.cabin(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.muted.opacity(0.7))
                                Text("\(item.incoming)")
                                    .font(.cabin(size: 16, weight: .bold))
                                    .foregroundStyle(item.incoming < item.current ? Palette.coral : Palette.ink)
                            }
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        } else {
                            Text(item.added > 0 ? "+\(item.added)" : "0")
                                .font(.cabin(size: 17, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(item.added > 0 ? Palette.green : Palette.muted)
                                .contentTransition(.numericText())
                        }
                    } else {
                        Text("\(item.incoming)")
                            .font(.cabin(size: 17, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(item.incoming > 0 ? Palette.ink : Palette.muted)
                    }

                    Text(item.label)
                        .font(.cabin(size: 11, weight: .semibold))
                        .foregroundStyle(entityLabelColor(item: item))
                }
            }
        }
        .animation(.biloData, value: importMode)
    }

    private func entityLabelColor(item: (label: String, current: Int, incoming: Int, added: Int)) -> Color {
        guard hasExistingData else {
            return item.incoming > 0 ? Palette.green : Palette.muted
        }
        if importMode == .replace {
            return item.current != item.incoming ? Palette.coral : Palette.muted
        }
        return item.added > 0 ? Palette.green : Palette.muted
    }

    private func sheetButton(_ title: String, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.cabin(size: 17, weight: .semibold))
                .foregroundStyle(isDestructive ? Palette.coral : Palette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(
                    Capsule()
                        .fill(isDestructive ? Palette.coral.opacity(0.14) : Color.white.opacity(0.09))
                        .overlay(
                            Capsule()
                                .strokeBorder(isDestructive ? Palette.coral.opacity(0.32) : Color.white.opacity(0.14), lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.biloSpring(scale: 0.96))
    }

    private func handleSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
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
                let decoded = try FinanceBackupService.decodeBackup(from: data)
                errorMessage = nil
                loadedPayload = decoded
                loadedFilename = url.lastPathComponent
                let computedImpact = FinanceBackupService.analyzeImpact(decoded, against: modelContext)
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                    preview = FinanceBackupService.previewBackup(decoded)
                    impact = computedImpact
                    selectedDetent = .large
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func performRestore() {
        guard let loadedPayload else { return }
        let mode: BackupImportMode = hasExistingData ? importMode : .replace
        let summary = FinanceBackupService.restoreBackup(loadedPayload, mode: mode, into: modelContext)
        dismiss()
        onRestored(summary)
    }

    private func formattedSampleAmount(_ row: BackupTransaction, currencyCode: String) -> String {
        let formatted = MoneyFormatter.formatCompactCurrency(row.amount, code: currencyCode)
        switch row.type {
        case "Income": return "+\(formatted)"
        case "Expense": return "−\(formatted)"
        default: return formatted
        }
    }

    private func sampleAmountColor(for type: String) -> Color {
        switch type {
        case "Income": return Palette.green
        case "Expense": return Palette.coral
        default: return Palette.muted
        }
    }
}

#Preview("Backup Import — Empty") {
    BackupImportSheet(
        hasExistingData: false,
        primaryActionTitle: "Restore & open bilo",
        onRestored: { _ in }
    )
    .modelContainer(for: FinanceSchema.models, inMemory: true)
    .preferredColorScheme(.dark)
}

#Preview("Backup Import — Review (Replace/Merge)") {
    let samplePreview = BackupImportPreview(
        exportedAt: .now,
        currencyCode: "IDR",
        workspacesCount: 2,
        accountsCount: 4,
        categoriesCount: 7,
        billsCount: 5,
        transactionsCount: 142,
        splitsCount: 3,
        budgetShiftsCount: 1,
        sampleTransactions: [
            BackupTransaction(
                title: "Kopi Kenangan",
                amount: 28_000,
                type: "Expense",
                accountName: "GoPay",
                categoryName: "Food & dining",
                date: .now,
                isRecurring: false,
                workspaceId: nil,
                splitId: nil,
                personalAmount: nil,
                isCreditCharge: false,
                installmentMonths: nil,
                installmentMonthlyAmount: nil,
                installmentFee: nil,
                creditPaymentAccountName: nil,
                creditCategoryBreakdownJSON: nil,
                billId: nil,
                accountId: nil,
                transferTargetAccountId: nil,
                transferTargetAccountName: nil,
                creditPaymentAccountId: nil,
                categoryId: nil
            ),
            BackupTransaction(
                title: "Monthly salary",
                amount: 12_000_000,
                type: "Income",
                accountName: "BCA",
                categoryName: "Salary",
                date: .now,
                isRecurring: false,
                workspaceId: nil,
                splitId: nil,
                personalAmount: nil,
                isCreditCharge: false,
                installmentMonths: nil,
                installmentMonthlyAmount: nil,
                installmentFee: nil,
                creditPaymentAccountName: nil,
                creditCategoryBreakdownJSON: nil,
                billId: nil,
                accountId: nil,
                transferTargetAccountId: nil,
                transferTargetAccountName: nil,
                creditPaymentAccountId: nil,
                categoryId: nil
            )
        ]
    )

    let sampleImpact = BackupImportImpact(
        current: BackupEntityCounts(workspaces: 1, accounts: 2, categories: 5, bills: 2, transactions: 38, splits: 1, budgetShifts: 0),
        incoming: BackupEntityCounts(workspaces: 2, accounts: 4, categories: 7, bills: 5, transactions: 142, splits: 3, budgetShifts: 1),
        mergeAdditions: BackupEntityCounts(workspaces: 1, accounts: 2, categories: 2, bills: 3, transactions: 104, splits: 2, budgetShifts: 1),
        mergeSkippedTransactions: 38
    )

    BackupImportSheet(
        hasExistingData: true,
        initialPreview: samplePreview,
        initialImpact: sampleImpact,
        initialFilename: "bilo-backup-2026-12-01.json",
        onRestored: { _ in }
    )
    .modelContainer(for: FinanceSchema.models, inMemory: true)
    .preferredColorScheme(.dark)
}
