import SwiftUI

struct CoverOverspendSheet: View {
    @Environment(\.dismiss) private var dismiss

    let categoryName: String
    let deficitAmount: Int
    let currencyCode: String
    let surplusCategories: [(category: FinanceCategory, availableSurplus: Int)]
    let onCover: ([(category: FinanceCategory, amount: Int)]) -> Void
    let onSaveWithoutCovering: () -> Void
    let onCancel: () -> Void

    @State private var contributions: [String: Int] = [:]
    @State private var showingCustomAmountAlert = false
    @State private var editingCategoryName: String = ""
    @State private var editingCategorySurplus: Int = 0
    @State private var customAmountInput: String = ""

    init(
        categoryName: String,
        deficitAmount: Int,
        currencyCode: String,
        surplusCategories: [(category: FinanceCategory, availableSurplus: Int)],
        onCover: @escaping ([(category: FinanceCategory, amount: Int)]) -> Void,
        onSaveWithoutCovering: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.categoryName = categoryName
        self.deficitAmount = deficitAmount
        self.currencyCode = currencyCode
        self.surplusCategories = surplusCategories
        self.onCover = onCover
        self.onSaveWithoutCovering = onSaveWithoutCovering
        self.onCancel = onCancel

        var needed = deficitAmount
        var initial: [String: Int] = [:]
        for item in surplusCategories {
            if needed <= 0 {
                initial[item.category.name] = 0
                continue
            }
            let take = min(needed, item.availableSurplus)
            initial[item.category.name] = take
            needed -= take
        }
        _contributions = State(initialValue: initial)
    }

    private func formatCurrency(_ amount: Int) -> String {
        TodayWidgetFormatter.formatCurrency(amount, code: currencyCode)
    }

    private func formatCompact(_ amount: Int) -> String {
        TodayWidgetFormatter.formatCompactCurrency(amount, code: currencyCode)
    }

    private var totalAllocated: Int {
        contributions.values.reduce(0, +)
    }

    private var remainingDeficit: Int {
        max(deficitAmount - totalAllocated, 0)
    }

    private var isFullyCovered: Bool {
        totalAllocated >= deficitAmount
    }

    private var stepIncrement: Int {
        if currencyCode == "IDR" {
            if deficitAmount >= 1_000_000 {
                return 100_000
            } else if deficitAmount >= 100_000 {
                return 50_000
            } else {
                return 10_000
            }
        } else {
            return deficitAmount >= 100 ? 25 : 5
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // Header Alert
                        headerAlert

                        // Summary Status Card
                        summaryCard

                        if surplusCategories.isEmpty {
                            emptySurplusCard
                        } else {
                            // Multiple Categories Allocation Section
                            categoriesAllocationSection
                        }

                        // Bottom Actions
                        actionButtons
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 36)
                }
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Cover Overspending")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.paper, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        dismiss()
                        onCancel()
                    }
                    .font(.cabin(size: 15, weight: .regular))
                    .foregroundStyle(Palette.muted)
                }
            }
            .alert("Borrow from \(editingCategoryName)", isPresented: $showingCustomAmountAlert) {
                TextField("Amount", text: $customAmountInput)
                    .keyboardType(.numberPad)
                Button("Set") {
                    if let val = Int(customAmountInput.filter(\.isNumber)) {
                        let clamped = min(max(val, 0), editingCategorySurplus)
                        withAnimation(.biloSelection) {
                            contributions[editingCategoryName] = clamped
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Enter the amount you want to borrow from \(editingCategoryName) (max \(formatCurrency(editingCategorySurplus))).")
            }
        }
        .presentationBackground(Palette.paper)
    }

    // MARK: - Header Alert

    private var headerAlert: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Palette.coral.opacity(0.18))
                    .frame(width: 44, height: 44)
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Palette.coral)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("\(categoryName) is over budget")
                    .font(.cabin(size: 16, weight: .bold))
                    .foregroundStyle(Palette.ink)
                Text("This expense exceeds monthly budget by \(formatCurrency(deficitAmount)).")
                    .font(.cabin(size: 12, weight: .regular))
                    .foregroundStyle(Palette.muted)
            }
        }
    }

    // MARK: - Summary Status Card

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("COVERED BUDGET")
                        .font(.cabin(size: 10, weight: .bold))
                        .foregroundStyle(Palette.muted)
                        .tracking(0.6)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(formatCurrency(totalAllocated))
                            .font(.cabin(size: 22, weight: .bold))
                            .foregroundStyle(isFullyCovered ? Palette.green : Palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("/ \(formatCompact(deficitAmount))")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if isFullyCovered {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Fully covered")
                            .font(.cabin(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Palette.green)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Palette.green.opacity(0.14))
                    .clipShape(Capsule())
                } else if totalAllocated > 0 {
                    Text("\(formatCompact(remainingDeficit)) uncovered")
                        .font(.cabin(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.yellow)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Palette.yellow.opacity(0.14))
                        .clipShape(Capsule())
                } else {
                    Text("Not covered")
                        .font(.cabin(size: 11, weight: .semibold))
                        .foregroundStyle(Palette.coral)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Palette.coral.opacity(0.14))
                        .clipShape(Capsule())
                }
            }

            // Progress bar
            GeometryReader { proxy in
                let fraction = min(Double(totalAllocated) / Double(max(deficitAmount, 1)), 1.0)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Palette.line.opacity(0.4))
                    Capsule()
                        .fill(isFullyCovered ? Palette.green : (totalAllocated > 0 ? Palette.yellow : Palette.coral))
                        .frame(width: max(proxy.size.width * CGFloat(fraction), totalAllocated > 0 ? 6 : 0))
                }
            }
            .frame(height: 6)
        }
        .padding(14)
        .biloCard(cornerRadius: 16)
    }

    // MARK: - Categories Allocation Section

    private var categoriesAllocationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("BORROW FROM CATEGORIES")
                    .font(.cabin(size: 11, weight: .bold))
                    .foregroundStyle(Palette.muted)
                    .tracking(0.6)

                Spacer()

                Button("Auto-split") {
                    withAnimation(.biloSelection) {
                        setupInitialAllocations()
                    }
                }
                .font(.cabin(size: 12, weight: .semibold))
                .foregroundStyle(Palette.accent)
            }

            VStack(spacing: 10) {
                ForEach(surplusCategories, id: \.category.name) { item in
                    categoryRow(item.category, availableSurplus: item.availableSurplus)
                }
            }
        }
    }

    private func categoryRow(_ cat: FinanceCategory, availableSurplus: Int) -> some View {
        let catColor = CategoryStyle.color(named: cat.colorName, categoryName: cat.name)
        let currentAmount = contributions[cat.name] ?? 0
        let isContributing = currentAmount > 0

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Circle()
                    .fill(catColor)
                    .frame(width: 10, height: 10)

                Image(systemName: cat.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text(cat.name)
                        .font(.cabin(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    Text("Surplus: \(formatCurrency(availableSurplus))")
                        .font(.cabin(size: 11, weight: .regular))
                        .foregroundStyle(Palette.muted)
                }

                Spacer()

                // Quick Max / Clear Toggle
                Button {
                    withAnimation(.biloSelection) {
                        if isContributing {
                            contributions[cat.name] = 0
                        } else {
                            let needed = max(deficitAmount - totalAllocated, 0)
                            let take = needed > 0 ? min(needed, availableSurplus) : availableSurplus
                            contributions[cat.name] = take
                        }
                    }
                } label: {
                    Text(isContributing ? "Clear" : "Add")
                        .font(.cabin(size: 12, weight: .semibold))
                        .foregroundStyle(isContributing ? Palette.muted : Palette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(isContributing ? Palette.line.opacity(0.3) : Palette.accent.opacity(0.12))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if isContributing {
                Divider()
                    .overlay(Palette.line.opacity(0.35))

                HStack(spacing: 12) {
                    Button {
                        withAnimation(.biloSelection) {
                            let newAmt = max(currentAmount - stepIncrement, 0)
                            contributions[cat.name] = newAmt
                        }
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 34, height: 34)
                            .background(Palette.paper)
                            .overlay(Circle().strokeBorder(Palette.line, lineWidth: 1))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(currentAmount <= 0)

                    Button {
                        editingCategoryName = cat.name
                        editingCategorySurplus = availableSurplus
                        customAmountInput = currentAmount > 0 ? String(currentAmount) : ""
                        showingCustomAmountAlert = true
                    } label: {
                        VStack(spacing: 2) {
                            HStack(spacing: 4) {
                                Text(formatCurrency(currentAmount))
                                    .font(.cabin(size: 17, weight: .bold))
                                    .foregroundStyle(Palette.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.65)
                                Image(systemName: "pencil")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            Text("tap to edit • max \(formatCurrency(availableSurplus))")
                                .font(.cabin(size: 11, weight: .regular))
                                .foregroundStyle(Palette.muted)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.biloSelection) {
                            let newAmt = min(currentAmount + stepIncrement, availableSurplus)
                            contributions[cat.name] = newAmt
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 34, height: 34)
                            .background(Palette.paper)
                            .overlay(Circle().strokeBorder(Palette.line, lineWidth: 1))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(currentAmount >= availableSurplus)
                }
                .padding(.top, 4)
            }
        }
        .padding(14)
        .biloCard(cornerRadius: 14)
    }

    // MARK: - Empty Surplus Card

    private var emptySurplusCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.system(size: 26))
                .foregroundStyle(Palette.muted)
            Text("No surplus available")
                .font(.cabin(size: 15, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Text("No other categories have remaining budget in this cycle to borrow from.")
                .font(.cabin(size: 12, weight: .regular))
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .biloCard(cornerRadius: 16)
    }

    // MARK: - Action Buttons

    private var actionButtons: some View {
        VStack(spacing: 10) {
            if totalAllocated > 0 {
                Button {
                    var selected: [(category: FinanceCategory, amount: Int)] = []
                    for item in surplusCategories {
                        if let amt = contributions[item.category.name], amt > 0 {
                            selected.append((category: item.category, amount: amt))
                        }
                    }
                    dismiss()
                    onCover(selected)
                } label: {
                    Text("Borrow \(formatCurrency(totalAllocated)) & Save")
                        .font(.cabin(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Palette.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.biloSpring(scale: 0.98))

                Button {
                    dismiss()
                    onSaveWithoutCovering()
                } label: {
                    Text("Save Without Covering")
                        .font(.cabin(size: 14, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    dismiss()
                    onSaveWithoutCovering()
                } label: {
                    Text("Save Without Covering")
                        .font(.cabin(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Palette.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.biloSpring(scale: 0.98))
            }
        }
    }

    // MARK: - Initial Auto-Allocation

    private func setupInitialAllocations() {
        var needed = deficitAmount
        var initial: [String: Int] = [:]
        for item in surplusCategories {
            if needed <= 0 {
                initial[item.category.name] = 0
                continue
            }
            let take = min(needed, item.availableSurplus)
            initial[item.category.name] = take
            needed -= take
        }
        contributions = initial
    }
}
