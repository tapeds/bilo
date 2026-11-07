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

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    // Title Input
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Bill Title")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        TextField("e.g. Internet, Gym membership", text: $title)
                            .font(.system(size: 16, weight: .medium))
                            .tint(Palette.accent)
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .biloCard(cornerRadius: 14)
                    }

                    // Amount Input
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Amount")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Button { showingAmountEntry = true } label: {
                            HStack(spacing: 10) {
                                Text(currencySymbol)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                                let amtVal = Int(amountText) ?? 0
                                Text(amtVal.formatted(.number.locale(Locale(identifier: "id_ID"))))
                                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Palette.ink)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 48)
                            .biloCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }

                    // Next Due Date
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Next Due Date")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        HStack {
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
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Frequency")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        HStack(spacing: 8) {
                            ForEach(frequencyOptions, id: \.self) { opt in
                                Button {
                                    frequency = opt
                                } label: {
                                    Text(opt)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(frequency == opt ? Palette.paper : Palette.ink)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 42)
                                        .background(frequency == opt ? Palette.system : Palette.cardElevated, in: Capsule())
                                }
                                .buttonStyle(.biloSpring(scale: 0.94))
                            }
                        }
                    }

                    // Category Selector
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Category")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        if scopedCategories.isEmpty {
                            Text("No categories yet. Create categories in Settings.")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Palette.muted)
                                .padding(12)
                                .biloCard(cornerRadius: 14)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(scopedCategories) { cat in
                                        let isSelected = selectedCategory == cat.name
                                        let tint = CategoryStyle.color(named: cat.colorName, categoryName: cat.name)

                                        Button {
                                            selectedCategory = cat.name
                                        } label: {
                                            HStack(spacing: 7) {
                                                Image(systemName: cat.icon)
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .foregroundStyle(isSelected ? Palette.paper : tint)
                                                Text(cat.name)
                                                    .font(.system(size: 13, weight: .medium))
                                                    .foregroundStyle(isSelected ? Palette.paper : Palette.ink)
                                            }
                                            .padding(.horizontal, 13)
                                            .frame(height: 38)
                                            .background(
                                                isSelected ? tint : Palette.cardElevated,
                                                in: Capsule()
                                            )
                                            .overlay(
                                                Capsule().strokeBorder(tint.opacity(isSelected ? 0 : 0.25), lineWidth: 1)
                                            )
                                        }
                                        .buttonStyle(.biloSpring(scale: 0.94))
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }

                    // Account Selector
                    if !scopedAccounts.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Account")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(scopedAccounts) { acc in
                                        let isSelected = selectedAccount == acc.name || (selectedAccount.isEmpty && scopedAccounts.first?.id == acc.id)

                                        Button {
                                            selectedAccount = acc.name
                                        } label: {
                                            HStack(spacing: 7) {
                                                Image(systemName: "creditcard.fill")
                                                    .font(.system(size: 12, weight: .semibold))
                                                    .foregroundStyle(isSelected ? Palette.paper : Palette.muted)
                                                Text(acc.name)
                                                    .font(.system(size: 13, weight: .medium))
                                                    .foregroundStyle(isSelected ? Palette.paper : Palette.ink)
                                            }
                                            .padding(.horizontal, 13)
                                            .frame(height: 38)
                                            .background(
                                                isSelected ? Palette.system : Palette.cardElevated,
                                                in: Capsule()
                                            )
                                        }
                                        .buttonStyle(.biloSpring(scale: 0.94))
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }

                    Spacer(minLength: 10)

                    // Save Changes Button
                    Button(action: saveChanges) {
                        Text("Save Changes")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.paper)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(
                                LinearGradient(
                                    colors: [Palette.system, Palette.system.opacity(0.88)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: Capsule()
                            )
                            .shadow(color: Color.white.opacity(0.18), radius: 10, y: 3)
                    }
                    .buttonStyle(.biloSpring(scale: 0.96))
                    .disabled(trimmedTitle.isEmpty)
                    .opacity(trimmedTitle.isEmpty ? 0.5 : 1)
                    .padding(.top, 6)

                    // Delete Bill Button
                    Button {
                        showingDeleteAlert = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "trash")
                            Text("Delete Bill")
                        }
                        .font(.system(size: 15, weight: .semibold))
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.ink)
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
