import SwiftUI

// MARK: - Horizontal Category Picker Strip

struct CategoryPickerStrip: View {
    let label: String
    let items: [(name: String, icon: String, color: Color)]
    @Binding var selectedName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(items, id: \.name) { item in
                        CategoryOptionButton(item: item, isSelected: selectedName == item.name) {
                            withAnimation(.biloSelection) {
                                selectedName = item.name
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

// MARK: - Account Picker Menu Card

struct AccountPickerCard: View {
    let label: String
    let accounts: [FinanceAccount]
    @Binding var selectedAccountName: String
    var emptyFallbackIcon: String = "creditcard.fill"

    private var effectiveName: String {
        if !selectedAccountName.isEmpty { return selectedAccountName }
        return accounts.first?.name ?? ""
    }

    private func account(named name: String) -> FinanceAccount? {
        accounts.first { $0.name == name }
    }

    private func tint(for name: String) -> Color {
        guard let acc = account(named: name) else { return Palette.system }
        return CategoryStyle.accountTint(forKind: acc.kind, colorName: acc.colorName)
    }

    private func icon(for name: String) -> String {
        guard let acc = account(named: name) else { return emptyFallbackIcon }
        return CategoryStyle.accountIcon(forKind: acc.kind)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.cabin(size: 13, weight: .semibold))
                .foregroundStyle(Palette.muted)
            Menu {
                ForEach(accounts) { acc in
                    Button {
                        withAnimation(.biloSelection) {
                            selectedAccountName = acc.name
                        }
                    } label: {
                        Label(acc.name, systemImage: CategoryStyle.accountIcon(forKind: acc.kind))
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: icon(for: effectiveName))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(tint(for: effectiveName))
                        .frame(width: 22)
                    Text(effectiveName.isEmpty ? "Select account" : effectiveName)
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(effectiveName.isEmpty ? Palette.muted : Palette.ink)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.line.opacity(0.5), lineWidth: 1))
            }
            .buttonStyle(.biloSpring(scale: 0.98))
        }
    }
}

// MARK: - Split Expense Summary Row

struct SplitSummaryRow: View {
    let draft: ExpenseSplitDraft
    let transactionTotal: Double
    let currencyCode: String
    let action: () -> Void

    var body: some View {
        let splitResult = draft.isActive
            ? ExpenseSplitCalculator.calculate(draft: draft, transactionTotal: transactionTotal)
            : nil

        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(draft.isActive ? Palette.accent : Palette.muted)
                    .frame(width: 34, height: 34)
                    .background(
                        (draft.isActive ? Palette.accent : Palette.line).opacity(0.16),
                        in: Circle()
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.isActive ? "Split with \(draft.participants.count) \(draft.participants.count == 1 ? "person" : "people")" : "Split expense")
                        .font(.cabin(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                    if let splitResult {
                        Text("Your share: \(MoneyFormatter.formatCurrency(splitResult.myShare, code: currencyCode)) · Others owe: \(MoneyFormatter.formatCurrency(splitResult.totalOthersShare, code: currencyCode))")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    } else {
                        Text("Divide this bill with friends")
                            .font(.cabin(size: 12, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(draft.isActive ? Palette.accent.opacity(0.55) : Palette.line.opacity(0.5), lineWidth: 1)
            )
        }
        .buttonStyle(.biloSpring(scale: 0.98))
    }
}

// MARK: - Linear Capsule Progress Bar

struct LinearProgressBar: View {
    let progress: Double
    let tint: Color
    var height: CGFloat = 6
    var trackOpacity: Double = 0.45

    private var clamped: Double {
        progress.clamped(to: 0.0...1.0)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.line.opacity(trackOpacity))
                if clamped > 0 {
                    Capsule()
                        .fill(tint)
                        .frame(width: max(proxy.size.width * clamped, height))
                }
            }
        }
        .frame(height: height)
    }
}

// MARK: - Currency Picker Menu

struct CurrencyPickerMenu: View {
    @Binding var selectedCode: String
    var onSelect: ((String) -> Void)? = nil

    var body: some View {
        Menu {
            ForEach(WorkspaceManager.availableCurrencies, id: \.self) { code in
                Button {
                    selectedCode = code
                    onSelect?(code)
                } label: {
                    if selectedCode == code {
                        Label("\(code) (\(MoneyFormatter.currencySymbol(for: code)))", systemImage: "checkmark")
                    } else {
                        Text("\(code) (\(MoneyFormatter.currencySymbol(for: code)))")
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("\(selectedCode) · \(MoneyFormatter.currencySymbol(for: selectedCode))")
                    .font(.cabin(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Palette.cardElevated, in: Capsule())
            .overlay(Capsule().stroke(Palette.line.opacity(0.55), lineWidth: 1))
        }
    }
}
