import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct OnboardingCustomCategorySheet: View {
    let currencyCode: String
    let onSave: (OnboardingCategoryDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var budgetText = ""
    @State private var selectedColorName = "mint"
    @State private var selectedIcon = "tag.fill"
    @State private var showingBudgetEntry = false

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var budgetAmount: Int {
        MoneyFormatter.parseInt(budgetText)
    }

    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }

    private var selectedColor: Color {
        CategoryStyle.color(named: selectedColorName)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        TextField("e.g. Coffee", text: $name)
                            .font(.cabin(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .biloCard(cornerRadius: 14)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Monthly budget")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Button {
                            showingBudgetEntry = true
                        } label: {
                            HStack {
                                Text(budgetAmount > 0 ? MoneyFormatter.formatCompactCurrency(budgetAmount, code: currencyCode) : "Optional")
                                    .font(.cabin(size: 16, weight: .semibold))
                                    .foregroundStyle(budgetAmount > 0 ? Palette.ink : Palette.muted)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Color")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                            ForEach(CategoryStyle.colors) { option in
                                Button {
                                    selectedColorName = option.name
                                } label: {
                                    Circle()
                                        .fill(option.color)
                                        .frame(width: 34, height: 34)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Color.white, lineWidth: selectedColorName == option.name ? 2.5 : 0)
                                        )
                                }
                                .buttonStyle(.biloSpring(scale: 0.92))
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Icon")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
                            ForEach(CategoryStyle.icons, id: \.self) { icon in
                                let isSelected = selectedIcon == icon
                                Button {
                                    selectedIcon = icon
                                } label: {
                                    Image(systemName: icon)
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(isSelected ? Palette.paper : selectedColor)
                                        .frame(width: 42, height: 42)
                                        .background(
                                            isSelected ? selectedColor : selectedColor.opacity(0.16),
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        )
                                }
                                .buttonStyle(.biloSpring(scale: 0.92))
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("New category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.cabin(size: 16, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(
                            OnboardingCategoryDraft(
                                name: trimmedName,
                                icon: selectedIcon,
                                colorName: selectedColorName,
                                budget: budgetAmount,
                                isSelected: true
                            )
                        )
                        dismiss()
                    }
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(trimmedName.isEmpty ? Palette.muted : Palette.accent)
                    .disabled(trimmedName.isEmpty)
                }
            }
            .sheet(isPresented: $showingBudgetEntry) {
                BalanceEntrySheet(
                    balanceText: $budgetText,
                    currencySymbol: currencySymbol,
                    currencyCode: currencyCode,
                    title: "Monthly budget",
                    subtitle: trimmedName.isEmpty ? "Category budget" : trimmedName,
                    buttonTitle: "Set budget"
                )
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }
}

struct OnboardingAccountDraftSheet: View {
    let existing: OnboardingAccountDraft?
    let initialKind: String
    let currencyCode: String
    let onSave: (OnboardingAccountDraft) -> Void
    let onDelete: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var kind: String
    @State private var balanceText: String
    @State private var colorName: String
    @State private var showingBalanceEntry = false
    @Namespace private var pickerNamespace

    init(
        existing: OnboardingAccountDraft? = nil,
        initialKind: String = "Bank",
        currencyCode: String,
        onSave: @escaping (OnboardingAccountDraft) -> Void,
        onDelete: (() -> Void)? = nil
    ) {
        self.existing = existing
        self.initialKind = initialKind
        self.currencyCode = currencyCode
        self.onSave = onSave
        self.onDelete = onDelete
        _name = State(initialValue: existing?.name ?? "")
        _kind = State(initialValue: existing?.kind ?? initialKind)
        _balanceText = State(initialValue: existing.map { String($0.balance) } ?? "0")
        _colorName = State(initialValue: existing?.colorName ?? Self.defaultColor(for: existing?.kind ?? initialKind))
    }

    private static func defaultColor(for kind: String) -> String {
        switch kind {
        case "Cash": return "lime"
        case "E-wallet": return "coral"
        case "Credit": return "amber"
        default: return "blue"
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var balanceAmount: Int {
        MoneyFormatter.parseInt(balanceText)
    }

    private var currencySymbol: String {
        MoneyFormatter.currencySymbol(for: currencyCode)
    }

    private var selectedColor: Color {
        CategoryStyle.color(named: colorName)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Type")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        SegmentedPillPicker(
                            options: ["Bank", "E-wallet", "Cash", "Credit"],
                            selection: kind,
                            namespace: pickerNamespace,
                            pillId: "onboardingAccountTypePill",
                            label: { $0 },
                            icon: { CategoryStyle.accountIcon(forKind: $0) },
                            activeTint: { _ in selectedColor },
                            onSelect: { newKind in
                                kind = newKind
                                if existing == nil {
                                    colorName = Self.defaultColor(for: newKind)
                                }
                            }
                        )
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Name")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        TextField(placeholderName, text: $name)
                            .font(.cabin(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .biloCard(cornerRadius: 14)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(kind == "Credit" ? "Current owed" : "Starting balance")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Button {
                            showingBalanceEntry = true
                        } label: {
                            HStack {
                                Text(MoneyFormatter.formatCompactCurrency(balanceAmount, code: currencyCode))
                                    .font(.cabin(size: 18, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(Palette.ink)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }

                    if let onDelete {
                        Button(role: .destructive) {
                            onDelete()
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Text("Delete account")
                                    .font(.cabin(size: 15, weight: .semibold))
                                    .foregroundStyle(Palette.coral)
                                Spacer()
                            }
                            .padding(.vertical, 13)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.biloSpring(scale: 0.98))
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle(existing == nil ? "New account" : "Edit account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.cabin(size: 16, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(
                            OnboardingAccountDraft(
                                id: existing?.id ?? UUID(),
                                name: trimmedName,
                                kind: kind,
                                balance: balanceAmount,
                                colorName: colorName
                            )
                        )
                        dismiss()
                    }
                    .font(.cabin(size: 16, weight: .semibold))
                    .foregroundStyle(trimmedName.isEmpty ? Palette.muted : Palette.accent)
                    .disabled(trimmedName.isEmpty)
                }
            }
            .sheet(isPresented: $showingBalanceEntry) {
                BalanceEntrySheet(
                    balanceText: $balanceText,
                    currencySymbol: currencySymbol,
                    currencyCode: currencyCode,
                    title: kind == "Credit" ? "Current owed" : "Starting balance",
                    subtitle: trimmedName.isEmpty ? kind : trimmedName,
                    buttonTitle: "Set amount"
                )
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }

    private var placeholderName: String {
        switch kind {
        case "Bank": return "e.g. BCA"
        case "E-wallet": return "e.g. GoPay"
        case "Cash": return "e.g. Wallet"
        case "Credit": return "e.g. BCA Card"
        default: return "Account name"
        }
    }
}

struct OnboardingCSVImportSheet: View {
    let currencyCode: String
    let onImportAndFinish: () -> Void
    let onImportAndContinue: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var showingCSVImporter = false
    @State private var loadedCSVText: String?
    @State private var loadedCSVFilename: String?
    @State private var csvPreview: CSVImportPreview?
    @State private var csvErrorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                if let preview = csvPreview {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Review import")
                            .font(.cabin(size: 24, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text(loadedCSVFilename ?? "Selected CSV file")
                            .font(.cabin(size: 13, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(.top, 8)

                    Spacer(minLength: 16)

                    VStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 11) {
                            HStack {
                                Text("\(preview.totalRowsParsed) parsed")
                                    .font(.cabin(size: 13, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                Spacer()
                                Text("\(preview.validCount) ready")
                                    .font(.cabin(size: 13, weight: .semibold))
                                    .foregroundStyle(preview.validCount > 0 ? Palette.green : Palette.muted)
                                Spacer()
                                Text("\(preview.failedCount) failed")
                                    .font(.cabin(size: 13, weight: .semibold))
                                    .foregroundStyle(preview.failedCount > 0 ? Palette.coral : Palette.muted)
                            }
                            .monospacedDigit()

                            if !preview.sampleRows.isEmpty {
                                Divider().overlay(Color.white.opacity(0.08))

                                VStack(spacing: 9) {
                                    ForEach(Array(preview.sampleRows.enumerated()), id: \.offset) { _, row in
                                        HStack(spacing: 10) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(row.title)
                                                    .font(.cabin(size: 13, weight: .semibold))
                                                    .foregroundStyle(Palette.ink)
                                                    .lineLimit(1)
                                                Text("\(row.categoryName) · \(row.accountName)")
                                                    .font(.cabin(size: 11, weight: .medium))
                                                    .foregroundStyle(Palette.muted)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            Text(formattedSampleAmount(row))
                                                .font(.cabin(size: 13, weight: .semibold))
                                                .monospacedDigit()
                                                .foregroundStyle(sampleAmountColor(for: row.type))
                                        }
                                    }
                                }
                            } else {
                                Text("No valid transactions found in this file.")
                                    .font(.cabin(size: 13, weight: .medium))
                                    .foregroundStyle(Palette.coral)
                            }
                        }
                        .padding(15)
                        .biloCard(cornerRadius: 16)

                        if let csvErrorMessage {
                            Text(csvErrorMessage)
                                .font(.cabin(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.coral)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        sheetButton("Import & open bilo", disabled: preview.validCount == 0) {
                            performImport(finish: true)
                        }

                        HStack {
                            Button {
                                showingCSVImporter = true
                            } label: {
                                Text("Pick another")
                                    .font(.cabin(size: 12, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            if preview.validCount > 0 {
                                Button {
                                    performImport(finish: false)
                                } label: {
                                    Text("Import & continue setup")
                                        .font(.cabin(size: 12, weight: .semibold))
                                        .foregroundStyle(Palette.green)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Import CSV")
                            .font(.cabin(size: 24, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text("Previewed before anything is saved.")
                            .font(.cabin(size: 14, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                    .padding(.top, 8)

                    Spacer(minLength: 16)

                    VStack(spacing: 12) {
                        if let csvErrorMessage {
                            Text(csvErrorMessage)
                                .font(.cabin(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.coral)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        sheetButton("Choose CSV file") {
                            showingCSVImporter = true
                        }
                    }
                }
            }
            .padding(20)
            .background(Palette.paper.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.cabin(size: 15, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
            }
            .fileImporter(
                isPresented: $showingCSVImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleSelection(result)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }

    private func sheetButton(_ title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.cabin(size: 15, weight: .semibold))
                .foregroundStyle(disabled ? Palette.muted : Palette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.white.opacity(disabled ? 0.04 : 0.09))
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(Color.white.opacity(disabled ? 0.06 : 0.14), lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.biloSpring(scale: 0.98))
        .disabled(disabled)
    }

    private func handleSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            csvErrorMessage = error.localizedDescription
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
                    csvErrorMessage = "Could not read this CSV file."
                    return
                }
                csvErrorMessage = nil
                loadedCSVText = csvText
                loadedCSVFilename = url.lastPathComponent
                withAnimation(.biloData) {
                    csvPreview = TransactionCSVService.previewCSV(csvText)
                }
            } catch {
                csvErrorMessage = error.localizedDescription
            }
        }
    }

    private func performImport(finish: Bool) {
        guard let loadedCSVText else { return }
        let summary = TransactionCSVService.importCSV(loadedCSVText, into: modelContext)
        guard summary.importedCount > 0 else {
            csvErrorMessage = "No new transactions were imported."
            return
        }
        dismiss()
        if finish {
            onImportAndFinish()
        } else {
            onImportAndContinue()
        }
    }

    private func formattedSampleAmount(_ row: ImportedTransactionRow) -> String {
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
