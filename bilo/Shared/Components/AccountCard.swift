import SwiftUI

struct AccountCard: View {
    let name: String
    let kind: String
    let balance: String
    let symbol: String
    let tint: Color
    let onEdit: () -> Void
    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: 13) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 42, height: 42).background(tint.opacity(0.20), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.ink)
                    Text(kind).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Text(balance).font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(Palette.ink)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(kind), balance \(balance)")
        .accessibilityHint("Edit account details")
    }
}
