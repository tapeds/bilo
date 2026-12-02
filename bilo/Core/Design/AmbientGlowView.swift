import SwiftUI

struct AmbientGlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let tab: AppTab
    var workspaceId: UUID? = nil
    var workspace: String? = nil
    var colorName: String? = nil

    private var colors: Palette.AmbientColors {
        Palette.ambientColors(for: tab, workspace: workspace, colorName: colorName, workspaceId: workspaceId)
    }

    var body: some View {
        GeometryReader { proxy in
            let washHeight = min(max(proxy.size.height * 0.30, 220), 280)
            LinearGradient(
                stops: [
                    .init(color: colors.primary.opacity(0.095), location: 0.0),
                    .init(color: colors.secondary.opacity(0.045), location: 0.42),
                    .init(color: Color.clear, location: 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottom
            )
            .frame(height: washHeight)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: tab)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: workspaceId)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: workspace)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: colorName)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
