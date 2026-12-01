import SwiftUI
import SwiftData

private struct CategoryBudgetTarget: Identifiable {
    let id: UUID
    let name: String
}

private struct AccountSheetTarget: Identifiable {
    let id = UUID()
    let existing: OnboardingAccountDraft?
    let initialKind: String
}

struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    let onComplete: () -> Void

    @State private var step: OnboardingStep = .welcome
    @State private var draft = OnboardingDraft()

    @State private var showingCSVSheet = false
    @State private var budgetTarget: CategoryBudgetTarget?
    @State private var budgetText = ""
    @State private var showingCustomCategory = false
    @State private var accountTarget: AccountSheetTarget?

    private var ambientGlowColorName: String {
        switch step {
        case .welcome: return "mint"
        case .payday: return "amber"
        case .currency: return "blue"
        case .accounts: return "violet"
        case .categories: return "rose"
        }
    }

    var body: some View {
        ZStack {
            Palette.paper.ignoresSafeArea()

            AmbientGlowView(tab: .overview, colorName: ambientGlowColorName)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            OnboardingOverviewStage(
                step: step,
                draft: $draft,
                onToggleCategory: toggleCategory,
                onEditCategoryBudget: { cat in
                    budgetText = cat.budget > 0 ? String(cat.budget) : ""
                    budgetTarget = CategoryBudgetTarget(id: cat.id, name: cat.name)
                },
                onAddCustomCategory: {
                    showingCustomCategory = true
                },
                onAddAccount: {
                    accountTarget = AccountSheetTarget(existing: nil, initialKind: "Bank")
                },
                onEditAccount: { acc in
                    accountTarget = AccountSheetTarget(existing: acc, initialKind: acc.kind)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Palette.paper, Palette.paper.opacity(0.86), Palette.paper.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 190)

                Spacer()

                LinearGradient(
                    colors: [Palette.paper.opacity(0), Palette.paper.opacity(0.92), Palette.paper],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: bottomScrimHeight)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 8)

                stepHeader
                    .id(step)
                    .transition(.opacity)
                    .padding(.horizontal, 20)
                    .padding(.top, 4)

                Spacer(minLength: 24)

                bottomControls
                    .id(step)
                    .transition(.opacity)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingCSVSheet) {
            OnboardingCSVImportSheet(
                currencyCode: draft.currencyCode,
                onImportAndFinish: {
                    onComplete()
                },
                onImportAndContinue: {
                    advance(to: .payday)
                }
            )
        }
        .sheet(item: $budgetTarget) { target in
            BalanceEntrySheet(
                balanceText: $budgetText,
                currencySymbol: MoneyFormatter.currencySymbol(for: draft.currencyCode),
                currencyCode: draft.currencyCode,
                title: "Monthly budget",
                subtitle: target.name,
                buttonTitle: "Set budget"
            )
            .onDisappear {
                applyBudgetText(for: target.id)
            }
        }
        .sheet(isPresented: $showingCustomCategory) {
            OnboardingCustomCategorySheet(currencyCode: draft.currencyCode) { newCategory in
                draft.categories.append(newCategory)
            }
        }
        .sheet(item: $accountTarget) { target in
            OnboardingAccountDraftSheet(
                existing: target.existing,
                initialKind: target.initialKind,
                currencyCode: draft.currencyCode,
                onSave: { saved in
                    if let idx = draft.accounts.firstIndex(where: { $0.id == saved.id }) {
                        draft.accounts[idx] = saved
                    } else {
                        draft.accounts.append(saved)
                    }
                },
                onDelete: target.existing.map { existing in
                    {
                        draft.accounts.removeAll { $0.id == existing.id }
                    }
                }
            )
        }
    }

    private var bottomScrimHeight: CGFloat {
        140
    }

    private var topBar: some View {
        HStack {
            if step == .welcome {
                Button {
                    showingCSVSheet = true
                } label: {
                    Text("Import CSV")
                        .font(.cabin(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted.opacity(0.55))
                        .padding(.vertical, 6)
                        .padding(.trailing, 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding.importCSVButton")
            } else {
                Button {
                    goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.ink.opacity(0.58))
                        .frame(width: 34, height: 34, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            }

            Spacer()

            Button {
                onComplete()
            } label: {
                Text("Skip")
                    .font(.cabin(size: 13, weight: .medium))
                    .foregroundStyle(Palette.muted.opacity(0.45))
                    .padding(.vertical, 6)
                    .padding(.leading, 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("onboarding.skipButton")
        }
        .frame(height: 36)
    }

    @ViewBuilder
    private var stepHeader: some View {
        switch step {
        case .welcome:
            headerBlock(
                title: "Know what’s safe to spend today.",
                subtitle: "Everything you need, on one screen."
            )
        case .currency:
            headerBlock(
                title: "Pick your currency",
                subtitle: "Scroll the symbol on the card to pick yours."
            )
        case .payday:
            headerBlock(
                title: "When’s payday?",
                subtitle: "Scroll the day on the card to set your reset date."
            )
        case .categories:
            headerBlock(
                title: "Pick your categories",
                subtitle: "Tap directly on the card to toggle or set budgets."
            )
        case .accounts:
            headerBlock(
                title: "Add your accounts",
                subtitle: "Tap + on the card to add balances, or continue."
            )
        }
    }

    private func headerBlock(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.cabin(size: 27, weight: .bold))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.cabin(size: 14, weight: .medium))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var bottomControls: some View {
        switch step {
        case .welcome:
            subtlePrimaryButton("Get started") {
                advance(to: .payday)
            }
            .accessibilityIdentifier("onboarding.getStartedButton")

        case .payday:
            subtlePrimaryButton("Continue") {
                advance(to: .currency)
            }

        case .currency:
            subtlePrimaryButton("Continue") {
                advance(to: .accounts)
            }

        case .accounts:
            subtlePrimaryButton("Continue") {
                advance(to: .categories)
            }

        case .categories:
            subtlePrimaryButton("Start using bilo") {
                OnboardingCoordinator.commit(draft, in: modelContext)
                onComplete()
            }
            .accessibilityIdentifier("onboarding.finishButton")
        }
    }

    private func subtlePrimaryButton(_ title: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.cabin(size: 15, weight: .semibold))
                .foregroundStyle(disabled ? Palette.muted : Palette.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.white.opacity(disabled ? 0.04 : 0.09))
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(Color.white.opacity(disabled ? 0.06 : 0.14), lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.biloSpring(scale: 0.98))
        .disabled(disabled)
    }

    private func advance(to target: OnboardingStep) {
        withAnimation(.spring(response: 0.46, dampingFraction: 0.88)) {
            step = target
        }
    }

    private func goBack() {
        guard let previous = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        withAnimation(.spring(response: 0.46, dampingFraction: 0.88)) {
            step = previous
        }
    }

    private func toggleCategory(_ id: UUID) {
        guard let idx = draft.categories.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.biloSelection) {
            draft.categories[idx].isSelected.toggle()
        }
    }

    private func applyBudgetText(for id: UUID) {
        guard let idx = draft.categories.firstIndex(where: { $0.id == id }) else { return }
        draft.categories[idx].budget = MoneyFormatter.parseInt(budgetText)
    }
}

#Preview {
    OnboardingView(onComplete: {})
        .modelContainer(for: FinanceSchema.models, inMemory: true)
}
