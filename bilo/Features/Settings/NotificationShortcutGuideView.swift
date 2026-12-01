import SwiftUI
import UIKit

struct NotificationShortcutGuideView: View {
    @Environment(\.openURL) private var openURL

    private static let shortcutsAppURL = URL(string: "shortcuts://")!

    private static let appIconImage: UIImage? = {
        if let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
           let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
           let files = primary["CFBundleIconFiles"] as? [String],
           let name = files.last,
           let image = UIImage(named: name) {
            return image
        }
        return UIImage(named: "AppIcon60x60") ?? UIImage(named: "AppIcon")
    }()

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                shortcutSchematic
                stepsList
                behaviorNote
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 28)
        }
        .overlay(alignment: .top) {
            LinearGradient(
                colors: [Palette.paper, Palette.paper.opacity(0.86), Palette.paper.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 88)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
        .background(Palette.paper.ignoresSafeArea())
        .navigationTitle("Notification shortcut")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            openShortcutsFooter
        }
    }

    private var shortcutSchematic: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "bell.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Palette.coral)
                    .frame(width: 30, height: 30)
                    .background(Palette.coral.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                (
                    Text("When I receive a notification from ")
                        .foregroundStyle(Palette.ink)
                    + Text("myBCA")
                        .foregroundStyle(Palette.accent)
                )
                .font(.cabin(size: 14, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(14)
            .biloCard(cornerRadius: 16)

            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(Palette.line)
                        .frame(width: 1.5, height: 10)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.muted)
                        .offset(y: -2)
                }
                .frame(width: 30)
                .padding(.leading, 14)

                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)

            HStack(spacing: 12) {
                appIconThumbnail

                (
                    Text("Create draft from ")
                        .foregroundStyle(Palette.ink)
                    + Text("Body")
                        .foregroundStyle(Palette.accent)
                )
                .font(.cabin(size: 14, weight: .semibold))

                Spacer(minLength: 0)
            }
            .padding(14)
            .biloCard(cornerRadius: 16)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Shortcut flow: When I receive a notification from myBCA, run Create draft from Body")
    }

    private var stepsList: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepRow(number: 1, title: "Open Shortcuts") {
                bodyText("Create a new shortcut in the Apple ")
                + emphasized("Shortcuts")
                + bodyText(" app.")
            }

            stepRow(number: 2, title: "Add the notification trigger") {
                bodyText("Add ")
                + emphasized("When I receive a notification")
                + bodyText(" and choose your bank or payment apps (e.g. myBCA, Jago, GoPay). Tap ")
                + emphasized("+")
                + bodyText(" to add more.")
            }

            stepRow(number: 3, title: "Add bilo's action") {
                bodyText("Search for ")
                + emphasized("bilo")
                + bodyText(" and add ")
                + emphasized("Create Expense from Notification")
                + bodyText(".")
            }

            stepRow(number: 4, title: "Pass the notification body") {
                bodyText("Tap the empty field in ")
                + emphasized("Create draft from")
                + bodyText(", tap ")
                + emphasized("Select Variable")
                + bodyText(", choose ")
                + emphasized("Notification")
                + bodyText(", then select ")
                + emphasized("Body")
                + bodyText(".")
            }

            stepRow(number: 5, title: "Set source for matching (optional)") {
                bodyText("Tap ")
                + emphasized(">")
                + bodyText(" on the action and fill ")
                + emphasized("Notification Source")
                + bodyText(" with the notification title or bank name to help match accounts and categories.")
            }
        }
    }

    private func bodyText(_ value: String) -> Text {
        Text(value)
            .font(.cabin(size: 13, weight: .medium))
            .foregroundStyle(Palette.muted)
    }

    private func emphasized(_ value: String) -> Text {
        Text(value)
            .font(.cabin(size: 13, weight: .semibold))
            .foregroundStyle(Palette.ink)
    }

    private func stepRow(number: Int, title: String, @ViewBuilder detail: () -> Text) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.cabin(size: 14, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Palette.muted)
                .frame(width: 20, alignment: .leading)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.cabin(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.ink)

                detail()
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var behaviorNote: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
                .overlay(Palette.line.opacity(0.6))

            Text("Matching alerts land silently in Overview as drafts for review. OTPs and promos are ignored automatically.")
                .font(.cabin(size: 13, weight: .medium))
                .foregroundStyle(Palette.muted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var appIconThumbnail: some View {
        if let icon = Self.appIconImage {
            Image(uiImage: icon)
                .resizable()
                .scaledToFill()
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                )
        } else {
            Image(systemName: "app.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 30, height: 30)
                .background(Palette.paper, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private var openShortcutsFooter: some View {
        Button {
            openURL(Self.shortcutsAppURL)
        } label: {
            HStack(spacing: 8) {
                Text("Open Shortcuts")
                    .font(.cabin(size: 17, weight: .semibold))
                Image(systemName: "arrow.up.forward")
                    .font(.system(size: 13, weight: .bold))
            }
            .foregroundStyle(Palette.paper)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Palette.system, in: Capsule())
            .overlay(Capsule().stroke(Palette.system.opacity(0.55), lineWidth: 1))
        }
        .buttonStyle(.biloSpring(scale: 0.97))
        .accessibilityIdentifier("notificationShortcut.openShortcutsButton")
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .background(
            LinearGradient(
                colors: [Palette.paper.opacity(0), Palette.paper.opacity(0.92), Palette.paper],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        )
    }
}

#Preview {
    NavigationStack {
        NotificationShortcutGuideView()
    }
    .preferredColorScheme(.dark)
}
