import SwiftUI
import SwiftData

struct BillEditorSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var preferences: [FinancePreferences]
    @Query private var categories: [FinanceCategory]
    @Query private var accounts: [FinanceAccount]
    @Query private var workspaces: [FinanceWorkspace]
    @AppStorage(WorkspaceManager.activeWorkspaceKey) private var activeWorkspaceIdString: String = ""

    let bill: FinanceBill

    @State private var title: String
    @State private var amountText: String
    @State private var dueDate: Date
    @State private var frequency: String
    @State private var selectedCategory: String
    @State private var selectedAccount: String
    @State private var showingDeleteAlert = false
    @State private var showingAmountEntry = false
    @Namespace private var pickerNamespace

    init(bill: FinanceBill) {
        self.bill = bill
        _title = State(initialValue: bill.title)
        _amountText = State(initialValue: String(bill.amount))
        _dueDate = State(initialValue: bill.dueDate)
        _frequency = State(initialValue: bill.frequency)
        _selectedCategory = State(initialValue: bill.categoryName)
        _selectedAccount = State(initialValue: bill.accountName)
    }

    private var targetWorkspace: FinanceWorkspace? {
        if let wid = bill.workspaceId {
            return workspaces.first { $0.id == wid }
        }
        return WorkspaceManager.resolveActiveWorkspace(from: workspaces, activeIdString: activeWorkspaceIdString)
    }

    private var scopedCategories: [FinanceCategory] {
        categories.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var scopedAccounts: [FinanceAccount] {
        accounts.filter { targetWorkspace?.matches(workspaceId: $0.workspaceId) ?? true }
    }

    private var currencyCode: String {
        targetWorkspace?.currencyCode ?? preferences.first?.currencyCode ?? "IDR"
    }
    private var currencySymbol: String {
        switch currencyCode {
        case "IDR": return "Rp"
        case "JPY": return "¥"
        default: return "$"
        }
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var amountValue: Int {
        Int(amountText.filter(\.isNumber)) ?? 0
    }

    private let frequencyOptions = ["Weekly", "Monthly", "Yearly"]

    private let fallbackExpenseCategories: [(name: String, icon: String, color: Color)] = [
        ("Food & dining", "fork.knife", Color(red: 0.91, green: 0.39, blue: 0.39)),
        ("Transport", "car.fill", Color(red: 0.23, green: 0.70, blue: 0.65)),
        ("Shopping", "bag.fill", Color(red: 0.22, green: 0.65, blue: 0.72)),
        ("Bills & Utilities", "bolt.fill", Color(red: 0.79, green: 0.67, blue: 0.32)),
        ("Subscriptions", "arrow.triangle.2.circlepath", Color(red: 0.67, green: 0.49, blue: 0.75)),
        ("Rent", "house.fill", Color(red: 0.35, green: 0.58, blue: 0.78)),
        ("Others", "ellipsis", Palette.muted)
    ]

    private var categoryItems: [(name: String, icon: String, color: Color)] {
        if scopedCategories.isEmpty { return fallbackExpenseCategories }
        return scopedCategories.map { item in
            (item.name, item.icon, CategoryStyle.color(named: item.colorName, categoryName: item.name))
        }
    }

    private func accountTint(for accountName: String) -> Color {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return Palette.system }
        if let colorName = acc.colorName { return CategoryStyle.color(named: colorName) }
        switch acc.kind {
        case "Cash": return Palette.lime
        case "E-wallet": return Palette.coral
        case "Savings": return Palette.green
        default: return Palette.system
        }
    }

    private func accountIcon(for accountName: String) -> String {
        guard let acc = scopedAccounts.first(where: { $0.name == accountName }) else { return "creditcard.fill" }
        switch acc.kind {
        case "Cash": return "banknote.fill"
        case "E-wallet": return "wallet.pass.fill"
        case "Savings": return "building.columns.fill"
        default: return "creditcard.fill"
        }
    }

    private var effectiveAccountName: String {
        if !selectedAccount.isEmpty { return selectedAccount }
        return scopedAccounts.first?.name ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    // Amount Input
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Amount")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Button { showingAmountEntry = true } label: {
                            HStack(spacing: 10) {
                                Text(currencySymbol)
                                    .font(.cabin(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                let amtVal = Int(amountText) ?? 0
                                Text(amtVal.formatted(.number.locale(Locale(identifier: "id_ID"))))
                                    .font(.cabin(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                    .contentTransition(.numericText())
                                    .animation(.biloData, value: amtVal)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.biloSpring(scale: 0.98))
                    }

                    // Category Selector
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Select category")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 6) {
                                ForEach(categoryItems.indices, id: \.self) { index in
                                    categoryButton(categoryItems[index])
                                }
                            }
                        }
                    }

                    // Title Input
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Bill Title")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        HStack(spacing: 10) {
                            Image(systemName: "building.2")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Palette.muted)
                            TextField("e.g. Internet, Gym membership", text: $title)
                                .font(.cabin(size: 15, weight: .medium))
                                .tint(Palette.accent)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .biloCard(cornerRadius: 14)
                    }

                    // Account Selector
                    if !scopedAccounts.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Paid from")
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)

                            Menu {
                                ForEach(scopedAccounts.map(\.name), id: \.self) { accName in
                                    Button(accName) { selectedAccount = accName }
                                }
                            } label: {
                                let currentAcc = effectiveAccountName
                                let tint = currentAcc.isEmpty ? Palette.muted : accountTint(for: currentAcc)
                                HStack(spacing: 10) {
                                    Image(systemName: currentAcc.isEmpty ? "creditcard.fill" : accountIcon(for: currentAcc))
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(tint)
                                    Text(currentAcc.isEmpty ? "Select account" : currentAcc)
                                        .font(.cabin(size: 15, weight: .medium))
                                        .foregroundStyle(currentAcc.isEmpty ? Palette.muted : Palette.ink)
                                    Spacer()
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Palette.muted)
                                }
                                .padding(.horizontal, 14)
                                .frame(height: 48)
                                .biloCard(cornerRadius: 14)
                            }
                        }
                    }

                    // Next Due Date
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Next Due Date")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        HStack(spacing: 10) {
                            Image(systemName: "calendar")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Palette.accent)
                            DatePicker(
                                "Next Due Date",
                                selection: $dueDate,
                                displayedComponents: [.date]
                            )
                            .datePickerStyle(.compact)
                            .labelsHidden()
                            .tint(Palette.accent)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .biloCard(cornerRadius: 14)
                    }

                    // Frequency
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Frequency")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        HStack(spacing: 6) {
                            ForEach(frequencyOptions, id: \.self) { opt in
                                Button {
                                    withAnimation(.biloSelection) {
                                        frequency = opt
                                    }
                                } label: {
                                    Text(opt)
                                        .font(.cabin(size: 14, weight: .semibold))
                                        .foregroundStyle(frequency == opt ? .white : Palette.muted)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 38)
                                        .background(
                                            ZStack {
                                                if frequency == opt {
                                                    Capsule()
                                                        .fill(Palette.accent.opacity(0.24))
                                                        .overlay(Capsule().stroke(Palette.accent.opacity(0.7), lineWidth: 1.2))
                                                        .matchedGeometryEffect(id: "editBillFrequencyPill", in: pickerNamespace)
                                                }
                                            }
                                        )
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(5)
                        .background(Palette.card, in: Capsule())
                        .overlay(Capsule().stroke(Palette.line.opacity(0.45), lineWidth: 1))
                    }

                    Spacer(minLength: 10)

                    // Delete Bill Button
                    Button {
                        showingDeleteAlert = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "trash")
                            Text("Delete Bill")
                        }
                        .font(.cabin(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.coral)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Palette.coral.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.biloSpring(scale: 0.96))
                    .confirmationDialog(
                        "Delete '\(bill.title)'?",
                        isPresented: $showingDeleteAlert,
                        titleVisibility: .visible
                    ) {
                        Button("Delete Bill", role: .destructive) {
                            deleteBill()
                        }
                        Button("Cancel", role: .cancel) { }
                    } message: {
                        Text("This will remove the scheduled bill. Past transactions will remain intact.")
                    }
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Edit Bill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { saveChanges() }
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(trimmedTitle.isEmpty ? Palette.muted : Palette.system)
                        .disabled(trimmedTitle.isEmpty)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .sheet(isPresented: $showingAmountEntry) {
            BalanceEntrySheet(
                balanceText: $amountText,
                currencySymbol: currencySymbol,
                title: "Set amount",
                subtitle: "Bill amount",
                buttonTitle: "Set amount"
            )
        }
    }

    private func categoryButton(_ item: (name: String, icon: String, color: Color)) -> some View {
        let isSelected = selectedCategory == item.name
        return Button {
            withAnimation(.biloSelection) {
                selectedCategory = item.name
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(
                            isSelected
                                ? AnyShapeStyle(
                                    LinearGradient(
                                        colors: [item.color, item.color.opacity(0.88)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                : AnyShapeStyle(
                                    LinearGradient(
                                        colors: [item.color.opacity(0.24), item.color.opacity(0.12)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isSelected ? Color.clear : item.color.opacity(0.25),
                                    lineWidth: 1
                                )
                        )
                        .frame(width: 52, height: 52)

                    Image(systemName: item.icon)
                        .font(.system(size: 20, weight: isSelected ? .bold : .semibold))
                        .foregroundStyle(isSelected ? .white : item.color)
                }
                .scaleEffect(isSelected ? 1.04 : 1.0)

                Text(item.name)
                    .font(.cabin(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Palette.ink : Palette.muted)
                    .lineLimit(1)
                    .frame(width: 64)
            }
        }
        .buttonStyle(.biloSpring(scale: 0.92))
    }

    private func saveChanges() {
        guard !trimmedTitle.isEmpty else { return }
        bill.title = trimmedTitle
        bill.amount = amountValue
        bill.dueDate = dueDate
        bill.frequency = frequency
        bill.categoryName = selectedCategory
        bill.accountName = selectedAccount.isEmpty ? (scopedAccounts.first?.name ?? "") : selectedAccount
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }

    private func deleteBill() {
        let billTitle = bill.title
        let billCategory = bill.categoryName

        // Unmark any recurring transactions associated with this bill so they won't be treated as recurring templates
        if let txs = try? modelContext.fetch(FetchDescriptor<FinanceTransaction>()) {
            for tx in txs where tx.isRecurring && tx.title == billTitle && (billCategory.isEmpty || tx.categoryName == billCategory) {
                tx.isRecurring = false
            }
        }

        modelContext.delete(bill)
        FinanceSyncCoordinator.saveAndSync(modelContext)
        dismiss()
    }
}
