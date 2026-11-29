import SwiftUI
import SwiftData

enum SettleTarget: Identifiable {
    case participant(split: FinanceExpenseSplit, participant: SplitParticipant)
    case person(name: String, splits: [FinanceExpenseSplit], totalOwed: Double)

    var id: String {
        switch self {
        case .participant(let split, let participant):
            return "\(split.id.uuidString)-\(participant.id.uuidString)"
        case .person(let name, _, _):
            return "person-\(name.lowercased())"
        }
    }

    var personName: String {
        switch self {
        case .participant(_, let participant): return participant.name
        case .person(let name, _, _): return name
        }
    }

    var maxAmount: Double {
        switch self {
        case .participant(_, let participant): return participant.remainingAmount
        case .person(_, _, let totalOwed): return totalOwed
        }
    }

    var defaultAccountName: String? {
        switch self {
        case .participant(let split, _): return split.accountName
        case .person(_, let splits, _): return splits.first?.accountName
        }
    }

    var subtitle: String {
        switch self {
        case .participant(let split, _): return split.transactionTitle
        case .person(_, let splits, _):
            let unsettled = splits.filter { split in
                split.participants.contains { !$0.isSettled && $0.name.localizedCaseInsensitiveCompare(personName) == .orderedSame }
            }.count
            return "Across \(unsettled) unsettled \(unsettled == 1 ? "split" : "splits")"
        }
    }
}

struct SettleSplitSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let target: SettleTarget
    let accounts: [FinanceAccount]
    let currencyCode: String

    @State private var amountText: String = ""
    @State private var selectedAccount: String = ""
    @State private var date: Date = .now

    private var currencySymbol: String {
        TodayWidgetFormatter.currencySymbol(for: currencyCode)
    }

    private var parsedAmount: Double {
        let cleaned = amountText.replacingOccurrences(of: ",", with: "").filter { $0.isNumber || $0 == "." }
        return Double(cleaned) ?? 0
    }

    private var isValid: Bool {
        parsedAmount > 0 && parsedAmount <= target.maxAmount + 0.5 && !selectedAccount.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    // Header Info
                    VStack(alignment: .leading, spacing: 4) {
                        Text(target.personName)
                            .font(.cabin(size: 22, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text(target.subtitle)
                            .font(.cabin(size: 13, weight: .medium))
                            .foregroundStyle(Palette.muted)
                    }

                    // Amount Field
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Amount received")
                                .font(.cabin(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                            Spacer()
                            Button {
                                amountText = String(Int(target.maxAmount.rounded()))
                            } label: {
                                Text("Full: \(TodayWidgetFormatter.formatCurrency(Int(target.maxAmount.rounded()), code: currencyCode))")
                                    .font(.cabin(size: 12, weight: .bold))
                                    .foregroundStyle(Palette.accent)
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 8) {
                            Text(currencySymbol)
                                .font(.cabin(size: 20, weight: .bold))
                                .foregroundStyle(Palette.muted)
                            TextField("0", text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(.cabin(size: 26, weight: .bold))
                                .foregroundStyle(Palette.ink)
                                .tint(Palette.accent)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 56)
                        .biloCard(cornerRadius: 16)

                        if parsedAmount > target.maxAmount + 0.5 {
                            Text("Amount exceeds remaining balance owed.")
                                .font(.cabin(size: 12, weight: .semibold))
                                .foregroundStyle(Palette.coral)
                        }
                    }

                    // Receiving Account Picker
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Received into account")
                            .font(.cabin(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.muted)

                        if accounts.isEmpty {
                            EmptyStateCard(icon: "creditcard", message: "Add an account first to record repayments.")
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(accounts) { acc in
                                        let isSelected = selectedAccount == acc.name
                                        let tint = CategoryStyle.accountTint(forKind: acc.kind, colorName: acc.colorName)
                                        Button {
                                            withAnimation(.biloSelection) {
                                                selectedAccount = acc.name
                                            }
                                        } label: {
                                            HStack(spacing: 8) {
                                                Image(systemName: CategoryStyle.accountIcon(forKind: acc.kind))
                                                    .font(.system(size: 13, weight: .semibold))
                                                    .foregroundStyle(tint)
                                                Text(acc.name)
                                                    .font(.cabin(size: 14, weight: .semibold))
                                                    .foregroundStyle(isSelected ? Palette.ink : Palette.muted)
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .background(isSelected ? tint.opacity(0.20) : Palette.card, in: Capsule())
                                            .overlay(Capsule().stroke(isSelected ? tint.opacity(0.7) : Palette.line.opacity(0.5), lineWidth: 1))
                                        }
                                        .buttonStyle(.biloSpring(scale: 0.95))
                                    }
                                }
                            }
                        }
                    }

                    // Date
                    HStack {
                        Text("Date")
                            .font(.cabin(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        DatePicker("", selection: $date, displayedComponents: .date)
                            .labelsHidden()
                            .tint(Palette.accent)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .biloCard(cornerRadius: 14)

                    Text("This will increase the selected account's balance and log a reimbursement without counting toward Income.")
                        .font(.cabin(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                }
                .padding(16)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Record Repayment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Confirm") { confirmRepayment() }
                        .font(.cabin(size: 16, weight: .semibold))
                        .foregroundStyle(isValid ? Palette.accent : Palette.muted)
                        .disabled(!isValid)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
        .onAppear {
            amountText = String(Int(target.maxAmount.rounded()))
            if let def = target.defaultAccountName, accounts.contains(where: { $0.name == def }) {
                selectedAccount = def
            } else {
                selectedAccount = accounts.first?.name ?? ""
            }
        }
    }

    private func confirmRepayment() {
        guard isValid else { return }
        switch target {
        case .participant(let split, let participant):
            ExpenseSplitService.recordRepayment(
                split: split,
                participantId: participant.id,
                amount: parsedAmount,
                receivingAccountName: selectedAccount,
                date: date,
                accounts: accounts,
                in: modelContext
            )
        case .person(let name, let splits, _):
            ExpenseSplitService.recordPersonRepayment(
                personName: name,
                splits: splits,
                amount: parsedAmount,
                receivingAccountName: selectedAccount,
                date: date,
                accounts: accounts,
                in: modelContext
            )
        }
        dismiss()
    }
}
