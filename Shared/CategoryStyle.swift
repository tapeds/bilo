import SwiftUI

enum CategoryStyle {
    struct ColorOption: Identifiable {
        let name: String
        let label: String
        let color: Color
        var id: String { name }
    }

    static let colors: [ColorOption] = [
        ColorOption(name: "mint", label: "Mint", color: Palette.green),
        ColorOption(name: "coral", label: "Coral", color: Palette.coral),
        ColorOption(name: "lime", label: "Lime", color: Palette.lime),
        ColorOption(name: "blue", label: "Blue", color: Color(red: 0.22, green: 0.55, blue: 0.95)),
        ColorOption(name: "violet", label: "Violet", color: Color(red: 0.70, green: 0.53, blue: 0.92)),
        ColorOption(name: "amber", label: "Amber", color: Color(red: 0.95, green: 0.68, blue: 0.28)),
        ColorOption(name: "sky", label: "Sky", color: Color(red: 0.30, green: 0.72, blue: 0.96)),
        ColorOption(name: "indigo", label: "Indigo", color: Color(red: 0.40, green: 0.43, blue: 0.93)),
        ColorOption(name: "rose", label: "Rose", color: Color(red: 0.94, green: 0.42, blue: 0.62)),
        ColorOption(name: "teal", label: "Teal", color: Color(red: 0.10, green: 0.72, blue: 0.68)),
        ColorOption(name: "orange", label: "Orange", color: Color(red: 0.98, green: 0.53, blue: 0.22)),
        ColorOption(name: "grey", label: "Grey", color: Color(red: 0.55, green: 0.58, blue: 0.65))
    ]

    static let icons = [
        "fork.knife", "car.fill", "bag.fill", "bolt.fill", "arrow.triangle.2.circlepath",
        "house.fill", "ellipsis", "heart.fill", "pawprint.fill", "airplane",
        "gamecontroller.fill", "gift.fill", "cup.and.saucer.fill", "cart.fill",
        "cross.case.fill", "book.fill"
    ]

    static func color(named name: String?, categoryName: String? = nil) -> Color {
        if let lowered = name?.lowercased() {
            if lowered == "slate" { return Color(red: 0.55, green: 0.58, blue: 0.65) }
            if let color = colors.first(where: { $0.name == lowered })?.color { return color }
        }
        switch categoryName?.lowercased() {
        case "food & dining", "food":
            return Palette.coral
        case "transport", "transportation":
            return Color(red: 0.22, green: 0.55, blue: 0.95)
        case "shopping":
            return Palette.green
        case "bills & utilities", "utilities":
            return Palette.lime
        case "subscriptions":
            return Palette.muted
        case "others":
            return Color(red: 0.55, green: 0.58, blue: 0.65)
        default:
            return Color(red: 0.55, green: 0.58, blue: 0.65)
        }
    }

    static func fallbackIcon(forCategoryName name: String) -> String {
        switch name.lowercased() {
        case "food & dining", "food": return "fork.knife"
        case "transport", "transportation": return "car.fill"
        case "shopping": return "bag.fill"
        case "bills & utilities", "utilities": return "bolt.fill"
        case "subscriptions": return "arrow.triangle.2.circlepath"
        case "rent": return "house.fill"
        case "salary": return "banknote.fill"
        case "freelance": return "laptopcomputer"
        case "investments": return "chart.line.uptrend.xyaxis"
        case "gift": return "gift.fill"
        case "side hustle": return "sparkles"
        default: return "tag.fill"
        }
    }

    static func accountIcon(forKind kind: String) -> String {
        switch kind {
        case "Cash": "banknote.fill"
        case "E-wallet": "wallet.pass.fill"
        case "Bank": "building.columns.fill"
        case "Savings": "building.columns.fill"
        case "Credit": "creditcard.fill"
        default: "creditcard.fill"
        }
    }

    static func accountTint(forKind kind: String, colorName: String? = nil) -> Color {
        if let colorName { return color(named: colorName) }
        return switch kind {
        case "Cash": Palette.lime
        case "E-wallet": Palette.coral
        case "Savings": Palette.green
        case "Credit": Palette.yellow
        default: Palette.system
        }
    }

    static let fallbackExpenseCategories: [(name: String, icon: String, color: Color)] = [
        ("Food & dining", "fork.knife", Color(red: 0.91, green: 0.39, blue: 0.39)),
        ("Transport", "car.fill", Color(red: 0.23, green: 0.70, blue: 0.65)),
        ("Shopping", "bag.fill", Color(red: 0.22, green: 0.65, blue: 0.72)),
        ("Bills & Utilities", "bolt.fill", Color(red: 0.79, green: 0.67, blue: 0.32)),
        ("Subscriptions", "arrow.triangle.2.circlepath", Color(red: 0.67, green: 0.49, blue: 0.75)),
        ("Rent", "house.fill", Color(red: 0.35, green: 0.58, blue: 0.78)),
        ("Others", "ellipsis", Palette.muted)
    ]

    static let fallbackIncomeCategories: [(name: String, icon: String, color: Color)] = [
        ("Salary", "banknote.fill", Palette.green),
        ("Freelance", "laptopcomputer", Color(red: 0.35, green: 0.65, blue: 0.95)),
        ("Investments", "chart.line.uptrend.xyaxis", Color(red: 0.72, green: 0.58, blue: 0.92)),
        ("Gift", "gift.fill", Color(red: 0.95, green: 0.55, blue: 0.65)),
        ("Side hustle", "sparkles", Color(red: 0.94, green: 0.65, blue: 0.30)),
        ("Others", "ellipsis", Palette.muted)
    ]
}

struct CategoryOptionButton: View {
    let item: (name: String, icon: String, color: Color)
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: isSelected
                                    ? [item.color, item.color.opacity(0.88)]
                                    : [item.color.opacity(0.24), item.color.opacity(0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isSelected ? Color.clear : item.color.opacity(0.25),
                                    lineWidth: 1
                                )
                        )
                        .frame(width: isSelected ? 54 : 52, height: isSelected ? 54 : 52)

                    Image(systemName: item.icon)
                        .font(.system(size: isSelected ? 21 : 20, weight: isSelected ? .bold : .semibold))
                        .foregroundStyle(isSelected ? .white : item.color)
                }
                .frame(width: 56, height: 56)

                Text(item.name)
                    .font(.cabin(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Palette.ink : Palette.muted)
                    .lineLimit(1)
                    .frame(width: 64)
            }
            .padding(.top, 4)
            .padding(.bottom, 2)
        }
        .buttonStyle(.biloSpring(scale: 0.92))
    }
}
