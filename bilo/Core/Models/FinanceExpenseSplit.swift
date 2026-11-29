import Foundation
import SwiftData

enum SplitMode: String, Codable, CaseIterable, Equatable {
    case equalCustom = "equalCustom"
    case itemized = "itemized"

    var label: String {
        switch self {
        case .equalCustom: return "Equal / Custom"
        case .itemized: return "Itemized"
        }
    }
}

enum SplitFeeMode: String, Codable, CaseIterable, Equatable {
    case percent = "percent"
    case fixed = "fixed"

    var symbol: String {
        switch self {
        case .percent: return "%"
        case .fixed: return "Flat"
        }
    }
}

struct SplitParticipant: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var name: String
    var isPinned: Bool
    var pinnedAmount: Double?
    var computedAmount: Double
    var paidAmount: Double

    init(
        id: UUID = UUID(),
        name: String,
        isPinned: Bool = false,
        pinnedAmount: Double? = nil,
        computedAmount: Double = 0,
        paidAmount: Double = 0
    ) {
        self.id = id
        self.name = name
        self.isPinned = isPinned
        self.pinnedAmount = pinnedAmount
        self.computedAmount = computedAmount
        self.paidAmount = paidAmount
    }

    var remainingAmount: Double {
        max(computedAmount - paidAmount, 0)
    }

    var isSettled: Bool {
        remainingAmount < 0.5
    }
}

struct SplitLineItem: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var name: String
    var price: Double
    var assignedToMe: Bool
    var assigneeIds: [UUID]

    init(
        id: UUID = UUID(),
        name: String = "",
        price: Double = 0,
        assignedToMe: Bool = true,
        assigneeIds: [UUID] = []
    ) {
        self.id = id
        self.name = name
        self.price = price
        self.assignedToMe = assignedToMe
        self.assigneeIds = assigneeIds
    }

    var totalAssigneesCount: Int {
        assigneeIds.count + (assignedToMe ? 1 : 0)
    }
}

struct SplitRepayment: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var participantId: UUID
    var participantName: String
    var amount: Double
    var accountName: String
    var date: Date

    init(
        id: UUID = UUID(),
        participantId: UUID,
        participantName: String,
        amount: Double,
        accountName: String,
        date: Date = .now
    ) {
        self.id = id
        self.participantId = participantId
        self.participantName = participantName
        self.amount = amount
        self.accountName = accountName
        self.date = date
    }
}

@Model
final class FinanceExpenseSplit {
    var id: UUID
    var transactionTitle: String
    var totalAmount: Double
    var myShare: Double
    var includeMe: Bool
    var myPinnedAmount: Double?
    var modeRaw: String
    var taxModeRaw: String
    var taxValue: Double
    var serviceModeRaw: String
    var serviceValue: Double
    var discountModeRaw: String
    var discountValue: Double
    var date: Date
    var accountName: String
    var categoryName: String
    var workspaceId: UUID?
    var participantsData: Data
    var itemsData: Data
    var repaymentsData: Data

    init(
        id: UUID = UUID(),
        transactionTitle: String,
        totalAmount: Double,
        myShare: Double,
        includeMe: Bool = true,
        myPinnedAmount: Double? = nil,
        mode: SplitMode = .equalCustom,
        taxMode: SplitFeeMode = .percent,
        taxValue: Double = 0,
        serviceMode: SplitFeeMode = .percent,
        serviceValue: Double = 0,
        discountMode: SplitFeeMode = .fixed,
        discountValue: Double = 0,
        date: Date = .now,
        accountName: String,
        categoryName: String,
        workspaceId: UUID? = nil,
        participants: [SplitParticipant] = [],
        items: [SplitLineItem] = [],
        repayments: [SplitRepayment] = []
    ) {
        self.id = id
        self.transactionTitle = transactionTitle
        self.totalAmount = totalAmount
        self.myShare = myShare
        self.includeMe = includeMe
        self.myPinnedAmount = myPinnedAmount
        self.modeRaw = mode.rawValue
        self.taxModeRaw = taxMode.rawValue
        self.taxValue = taxValue
        self.serviceModeRaw = serviceMode.rawValue
        self.serviceValue = serviceValue
        self.discountModeRaw = discountMode.rawValue
        self.discountValue = discountValue
        self.date = date
        self.accountName = accountName
        self.categoryName = categoryName
        self.workspaceId = workspaceId
        self.participantsData = (try? JSONEncoder().encode(participants)) ?? Data()
        self.itemsData = (try? JSONEncoder().encode(items)) ?? Data()
        self.repaymentsData = (try? JSONEncoder().encode(repayments)) ?? Data()
    }

    var mode: SplitMode {
        get { SplitMode(rawValue: modeRaw) ?? .equalCustom }
        set { modeRaw = newValue.rawValue }
    }

    var taxMode: SplitFeeMode {
        get { SplitFeeMode(rawValue: taxModeRaw) ?? .percent }
        set { taxModeRaw = newValue.rawValue }
    }

    var serviceMode: SplitFeeMode {
        get { SplitFeeMode(rawValue: serviceModeRaw) ?? .percent }
        set { serviceModeRaw = newValue.rawValue }
    }

    var discountMode: SplitFeeMode {
        get { SplitFeeMode(rawValue: discountModeRaw) ?? .fixed }
        set { discountModeRaw = newValue.rawValue }
    }

    var participants: [SplitParticipant] {
        get { (try? JSONDecoder().decode([SplitParticipant].self, from: participantsData)) ?? [] }
        set { participantsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var items: [SplitLineItem] {
        get { (try? JSONDecoder().decode([SplitLineItem].self, from: itemsData)) ?? [] }
        set { itemsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var repayments: [SplitRepayment] {
        get { (try? JSONDecoder().decode([SplitRepayment].self, from: repaymentsData)) ?? [] }
        set { repaymentsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var totalOthersShare: Double {
        participants.reduce(0.0) { $0 + $1.computedAmount }
    }

    var totalRepaid: Double {
        participants.reduce(0.0) { $0 + min($1.paidAmount, $1.computedAmount) }
    }

    var totalOwedToMe: Double {
        participants.reduce(0.0) { $0 + $1.remainingAmount }
    }

    var isFullySettled: Bool {
        totalOwedToMe < 0.5
    }

    var unsettledParticipantCount: Int {
        participants.filter { !$0.isSettled }.count
    }
}
