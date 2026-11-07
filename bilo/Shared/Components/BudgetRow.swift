import SwiftUI

struct BudgetRow: View {
    let name: String
    let detail: String
    let amount: String
    let progress: CGFloat
    let icon: String
    let tint: Color
    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 15, weight: .medium)).foregroundStyle(tint)
                    .frame(width: 31, height: 31).background(tint.opacity(0.20), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                    Text(detail).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.muted)
                }
                Spacer()
                Text(amount).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Palette.muted)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.paper)
                    Capsule().fill(Palette.ink.opacity(0.78)).frame(width: proxy.size.width * progress)
                }
            }.frame(height: 4).padding(.leading, 41)
        }
    }
}
