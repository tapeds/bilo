//
//  BiloApp.swift
//  bilo
//
//  Created by Farrell Matthew Lim on 06/11/26.
//

import SwiftUI
import SwiftData
import UIKit

@main
struct BiloApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema(versionedSchema: FinanceSchemaV1.self)
        let isUITesting = ProcessInfo.processInfo.arguments.contains("--ui-testing")
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: isUITesting)

        do {
            return try ModelContainer(
                for: schema,
                migrationPlan: FinanceMigrationPlan.self,
                configurations: [modelConfiguration]
            )
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    init() {
        Self.applyCabinAppearance()
        if ProcessInfo.processInfo.arguments.contains("--ui-testing"),
           let bundleIdentifier = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleIdentifier)
            DraftExpenseStore.shared.clearAll()
        }
        WorkspaceManager.ensureDefaultWorkspace(in: sharedModelContainer.mainContext)
        TodayWidgetDataManager.shared.update(from: sharedModelContainer.mainContext)
    }

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                    TodayWidgetDataManager.shared.update(from: sharedModelContainer.mainContext)
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    TodayWidgetDataManager.shared.update(from: sharedModelContainer.mainContext)
                }
        }
        .modelContainer(sharedModelContainer)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active || newPhase == .background {
                TodayWidgetDataManager.shared.update(from: sharedModelContainer.mainContext)
            }
        }
    }

    /// Applies the Cabin typeface to native navigation bar titles and bar buttons.
    private static func applyCabinAppearance() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithDefaultBackground()
        appearance.titleTextAttributes = [.font: CabinFont.uiFont(size: 17, weight: .semibold)]
        appearance.largeTitleTextAttributes = [.font: CabinFont.uiFont(size: 34, weight: .bold)]

        let buttonAttributes: [NSAttributedString.Key: Any] = [.font: CabinFont.uiFont(size: 16, weight: .medium)]
        let buttonAppearance = UIBarButtonItemAppearance(style: .plain)
        buttonAppearance.normal.titleTextAttributes = buttonAttributes
        buttonAppearance.highlighted.titleTextAttributes = buttonAttributes
        buttonAppearance.disabled.titleTextAttributes = buttonAttributes
        appearance.buttonAppearance = buttonAppearance
        appearance.doneButtonAppearance = buttonAppearance

        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }
}
