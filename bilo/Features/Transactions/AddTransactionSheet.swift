import SwiftUI
import SwiftData

private struct QuickAddTemplate: Identifiable {
    let id = UUID()
    let name: String
    let amount: String
    let category: String
}

struct AddTransactionSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var savedFinanceCategories: [FinanceCategory]
    @Query private var savedAccounts: [FinanceAccount]
    @Query private var preferences: [FinancePreferences]
    @Environment(\.dismiss) private var dismiss
    @State private var showingDetails = false
    @State private var amount = "0"
    @State private var kind = "Expense"
    @State private var account = ""
    @State private var category = "Food & dining"
    @State private var merchant = ""
    @State private var note = ""
    @State private var date = Date.now
    @State private var isRecurring = false
    @State private var isSplit = false
    @State private var editingQuickAdds = false
    @State private var showingQuickAddOptions = false
    @State private var quickAdds: [QuickAddTemplate] = []
    @State private var categoriesExpanded = false

    private let fallbackCategories: [(name: String, icon: String, color: Color)] = [
        ("Food & dining", "fork.knife", Color(red: 0.91, green: 0.39, blue: 0.39)),
        ("Transport", "car.fill", Color(red: 0.23, green: 0.70, blue: 0.65)),
        ("Shopping", "bag.fill", Color(red: 0.22, green: 0.65, blue: 0.72)),
        ("Bills & Utilities", "bolt.fill", Color(red: 0.79, green: 0.67, blue: 0.32)),
        ("Subscriptions", "arrow.triangle.2.circlepath", Color(red: 0.67, green: 0.49, blue: 0.75)),
        ("Rent", "house.fill", Color(red: 0.35, green: 0.58, blue: 0.78)),
        ("Others", "ellipsis", Palette.muted)
    ]

    private var categories: [(name: String, icon: String, color: Color)] {
        if savedFinanceCategories.isEmpty { return fallbackCategories }
        return savedFinanceCategories.map { item in
            (item.name, item.icon, CategoryStyle.color(named: item.colorName, categoryName: item.name))
        }
    }

    private var currencyCode: String { preferences.first?.currencyCode ?? "IDR" }
    private var currencySymbol: String {
        switch currencyCode { case "IDR": return "Rp"; case "JPY": return "¥"; default: return "$" }
    }

    var body: some View {
        Group {
            if showingDetails {
                detailsStep
            } else {
                amountStep
            }
        }
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Palette.paper)
        .confirmationDialog("Add a quick template", isPresented: $showingQuickAddOptions, titleVisibility: .visible) {
            Button("Coffee · Rp 38.000") { addQuickTemplate("Coffee", amount: "38000", category: "Food & dining") }
            Button("Lunch · Rp 75.000") { addQuickTemplate("Lunch", amount: "75000", category: "Food & dining") }
            Button("Groceries · Rp 250.000") { addQuickTemplate("Groceries", amount: "250000", category: "Shopping") }
            Button("Cancel", role: .cancel) {}
        }
        .onAppear {
            if !savedAccounts.isEmpty && !savedAccounts.contains(where: { $0.name == account }) {
                account = savedAccounts[0].name
            }
            if !savedFinanceCategories.isEmpty && !savedFinanceCategories.contains(where: { $0.name == category }) {
                category = savedFinanceCategories[0].name
            }
        }
        .onChange(of: savedAccounts.map(\.name)) { _, names in
            if let firstAccount = names.first, !names.contains(account) {
                account = firstAccount
            }
        }
        .onChange(of: savedFinanceCategories.map(\.name)) { _, names in
            if let firstCategory = names.first, !names.contains(category) {
                category = firstCategory
            }
        }
    }

    private var amountStep: some View {
        VStack(spacing: 0) {
            HStack {
                roundButton("xmark", label: "Close") { dismiss() }
                Spacer()
                transactionTypePicker
                Spacer()
                Color.clear.frame(width: 46, height: 46)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)

            if !savedAccounts.isEmpty {
                Menu {
                    ForEach(savedAccounts.map(\.name), id: \.self) { value in
                        Button(value) { account = value }
                    }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: account == "Cash" ? "banknote" : "wallet.pass.fill")
                            .foregroundStyle(Palette.system)
                        Text(account)
                        Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
                    }
                    .font(.system(size: 18, weight: .medium))
                    .padding(.horizontal, 19).padding(.vertical, 11)
                    .background(Palette.card, in: Capsule())
                    .overlay(Capsule().stroke(Palette.line.opacity(0.65), lineWidth: 1))
                }
                .padding(.top, 20)
                .accessibilityIdentifier("transaction.accountPicker")
            }

            Spacer(minLength: 14)
                Text("\(currencySymbol) \(formattedAmount)")
                .font(.system(size: 55, weight: .semibold, design: .rounded))
                .tracking(-1.5)
                .lineLimit(1).minimumScaleFactor(0.55)
                .contentTransition(.numericText())
                .padding(.horizontal, 24)
                .accessibilityLabel("Amount: \(formattedAmount) rupiah")
            Spacer(minLength: 14)

            HStack {
                Text("Quick add").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.muted)
                Spacer()
                if !quickAdds.isEmpty {
                    Button(editingQuickAdds ? "Done" : "Edit") { editingQuickAdds.toggle() }
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.system)
                }
            }
            .padding(.horizontal, 22)
            HStack(spacing: 8) {
                ForEach(quickAdds) { template in
                    Button {
                        if editingQuickAdds {
                            quickAdds.removeAll { $0.id == template.id }
                        } else {
                            amount = template.amount
                            category = template.category
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if editingQuickAdds { Image(systemName: "minus.circle.fill") }
                            Text(template.name)
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.system)
                        .padding(.horizontal, 11).padding(.vertical, 9)
                        .background(Palette.card, in: Capsule())
                    }
                }
                Button { showingQuickAddOptions = true } label: {
                    Label("Add quick templates", systemImage: "plus.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.system)
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(Palette.card, in: Capsule())
                }
            }
            .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)

            numberPad
                .padding(.horizontal, 22)
            Button { showingDetails = true } label: {
                Text("Next")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(Palette.ink, in: Capsule())
            }
            .padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 20)
        }
    }

    private var detailsStep: some View {
        VStack(spacing: 0) {
            HStack {
                roundButton("chevron.left", label: "Back") { showingDetails = false }
                Spacer()
                Button { isRecurring.toggle() } label: {
                    Label(isRecurring ? "Recurring" : "Make recurring", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.ink)
                        .padding(.horizontal, 13).padding(.vertical, 10)
                        .background(Palette.card, in: Capsule())
                }
                Spacer()
                roundButton("xmark", label: "Close") { dismiss() }
            }
            .padding(.horizontal, 18).padding(.top, 14)

            Text("\(currencySymbol) \(formattedAmount)")
                .font(.system(size: 35, weight: .semibold, design: .rounded))
                .tracking(-0.8).padding(.top, 20).padding(.bottom, 17)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 19) {
                    HStack {
                        Text("Select category").font(.system(size: 18, weight: .semibold))
                        Spacer()
                        Button(categoriesExpanded ? "Collapse  ⌃" : "Expand  ⌄") { categoriesExpanded.toggle() }
                            .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.muted)
                    }
                    categoryPicker

                    labeledField("Merchant name", icon: "building.2", placeholder: "Optional", text: $merchant)
                    labeledField("Note", icon: "text.alignleft", placeholder: "Optional", text: $note)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Date").font(.system(size: 17, weight: .semibold))
                        HStack(spacing: 11) {
                            Image(systemName: "calendar").font(.system(size: 17)).foregroundStyle(Palette.muted)
                            DatePicker("Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                                .labelsHidden().datePickerStyle(.compact).tint(Palette.accent)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }

                    Button { isSplit.toggle() } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.2").foregroundStyle(Palette.muted)
                            Text(isSplit ? "Split enabled" : "Split this expense").font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.ink)
                            Spacer()
                            Image(systemName: isSplit ? "checkmark.circle.fill" : "plus.circle")
                                .foregroundStyle(isSplit ? Palette.accent : Palette.muted)
                        }
                        .padding(14).background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .padding(.horizontal, 22).padding(.bottom, 18)
            }

            Button { saveTransaction() } label: {
                Text("Save").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.paper)
                    .frame(maxWidth: .infinity).frame(height: 58)
                    .background(Palette.system, in: Capsule())
                    .overlay(Capsule().stroke(Palette.system.opacity(0.55), lineWidth: 1))
            }
            .padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 18)
            .background(Palette.paper)
        }
    }

    private var transactionTypePicker: some View {
        HStack(spacing: 2) {
            typeButton("Expense", icon: "arrow.up.right", color: Palette.ink)
            typeButton("Income", icon: "arrow.down.left", color: Palette.ink)
            typeButton("Transfer", icon: "arrow.left.arrow.right", color: Palette.ink)
        }
        .padding(4).background(Palette.card, in: Capsule())
    }

    @ViewBuilder
    private var categoryPicker: some View {
        if categoriesExpanded {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 12) {
                ForEach(categories.indices, id: \.self) { index in categoryButton(categories[index]) }
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 13) {
                    ForEach(categories.indices, id: \.self) { index in categoryButton(categories[index]) }
                }
            }
        }
    }

    private func categoryButton(_ item: (name: String, icon: String, color: Color)) -> some View {
        Button { category = item.name } label: {
            VStack(spacing: 6) {
                Image(systemName: item.icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(category == item.name ? .white : item.color)
                    .frame(width: 52, height: 52)
                    .background(category == item.name ? item.color.opacity(0.42) : item.color.opacity(0.18), in: Circle())
                Text(item.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1).frame(width: 76)
            }
        }
        .buttonStyle(.plain)
    }

    private func addQuickTemplate(_ name: String, amount: String, category: String) {
        quickAdds.append(QuickAddTemplate(name: name, amount: amount, category: category))
    }

    private func typeButton(_ title: String, icon: String, color: Color) -> some View {
        Button { kind = title } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                if kind == title {
                    Text(title).font(.system(size: 14, weight: .semibold))
                }
            }
            .foregroundStyle(kind == title ? Palette.ink : Palette.muted)
            .frame(minWidth: kind == title ? 82 : 36, minHeight: 37)
            .background(kind == title ? Palette.line : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private var numberPad: some View {
        let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "delete.left"]
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 9) {
            ForEach(keys, id: \.self) { key in
                Button { enterKey(key) } label: {
                    Group {
                        if key == "delete.left" {
                            Image(systemName: "delete.left").font(.system(size: 23, weight: .medium))
                        } else {
                            Text(key).font(.system(size: 29, weight: .medium, design: .rounded))
                        }
                    }
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity).frame(height: 57)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(key == "delete.left" ? "Delete last digit" : key == "." ? "Decimal point" : key)
            }
        }
    }

    private func enterKey(_ key: String) {
        if key == "delete.left" {
            if amount.count > 1 { amount.removeLast() } else { amount = "0" }
        } else if key == "." {
            if !amount.contains(".") { amount += "." }
        } else if amount == "0" {
            amount = key
        } else if amount.count < 12 {
            amount += key
        }
    }

    private func saveTransaction() {
        guard let value = Double(amount), value > 0 else { return }
        let cleanedMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedTransaction = FinanceTransaction(
            title: cleanedMerchant.isEmpty ? category : cleanedMerchant,
            amount: value,
            type: kind,
            accountName: account,
            categoryName: category,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            date: date,
            isRecurring: isRecurring,
            isSplit: isSplit
        )
        modelContext.insert(savedTransaction)
        if kind == "Expense", let savedAccount = savedAccounts.first(where: { $0.name == account }) {
            savedAccount.balance -= Int(value.rounded())
        } else if kind == "Income", let savedAccount = savedAccounts.first(where: { $0.name == account }) {
            savedAccount.balance += Int(value.rounded())
        }
        dismiss()
    }

    private var formattedAmount: String {
        let parts = amount.split(separator: ".", omittingEmptySubsequences: false)
        let whole = Int(parts.first ?? "0") ?? 0
        let grouped = whole.formatted(.number.locale(Locale(identifier: "id_ID")))
        return parts.count > 1 ? "\(grouped),\(parts[1])" : grouped
    }

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 19, weight: .medium))
                .foregroundStyle(Palette.ink)
                .frame(width: 46, height: 46)
                .background(Palette.card, in: Circle())
                .overlay(Circle().stroke(Palette.line.opacity(0.7), lineWidth: 1))
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func labeledField(_ title: String, icon: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 17, weight: .semibold))
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 17)).foregroundStyle(Palette.muted)
                TextField(placeholder, text: text).font(.system(size: 16)).tint(Palette.accent)
            }
            .padding(.horizontal, 14).padding(.vertical, 15)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Palette.line.opacity(0.55), lineWidth: 1))
        }
    }
}
