import SwiftUI

struct OnboardingWheelPicker<Item: Hashable, RowContent: View>: View {
    let items: [Item]
    @Binding var selection: Item
    var rowHeight: CGFloat = 40
    var visibleHeight: CGFloat = 132
    @ViewBuilder let rowContent: (Item, Bool) -> RowContent

    @State private var scrolledId: Item?

    private var verticalPadding: CGFloat {
        max((visibleHeight - rowHeight) / 2, 0)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.11), lineWidth: 1)
                )
                .frame(height: rowHeight)
                .padding(.horizontal, 4)

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(items, id: \.self) { item in
                        let isSelected = item == selection
                        Button {
                            withAnimation(.biloSelection) {
                                selection = item
                                scrolledId = item
                            }
                        } label: {
                            rowContent(item, isSelected)
                                .frame(maxWidth: .infinity)
                                .frame(height: rowHeight)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(item)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.vertical, verticalPadding, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $scrolledId, anchor: .center)
            .frame(height: visibleHeight)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.28),
                        .init(color: .black, location: 0.72),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .sensoryFeedback(.selection, trigger: selection)
        .onAppear {
            scrolledId = selection
        }
        .onChange(of: scrolledId) { _, newValue in
            if let newValue, newValue != selection {
                withAnimation(.biloData) {
                    selection = newValue
                }
            }
        }
        .onChange(of: selection) { _, newValue in
            if scrolledId != newValue {
                scrolledId = newValue
            }
        }
    }
}
