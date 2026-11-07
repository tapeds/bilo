//
//  BiloApp.swift
//  bilo
//
//  Created by Farrell Matthew Lim on 06/11/26.
//

import SwiftUI
import SwiftData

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
        if ProcessInfo.processInfo.arguments.contains("--ui-testing"),
           let bundleIdentifier = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleIdentifier)
        }
        WorkspaceManager.ensureDefaultWorkspace(in: sharedModelContainer.mainContext)
        TodayWidgetDataManager.shared.update(from: sharedModelContainer.mainContext)
    }

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainTabView()
        }
        .modelContainer(sharedModelContainer)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active || newPhase == .background {
                TodayWidgetDataManager.shared.update(from: sharedModelContainer.mainContext)
            }
        }
    }
}
