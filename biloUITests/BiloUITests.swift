import XCTest

final class BiloUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        return app
    }

    // MARK: - 1. Core Navigation

    @MainActor
    func testAppLaunchesAndMainTabsWork() throws {
        let app = launchApp()

        // Verify Overview tab elements
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add transaction"].exists)

        // Switch to Activity
        app.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts["No activity yet"].waitForExistence(timeout: 3) || app.staticTexts["Spent"].exists)

        // Switch to Bills
        app.buttons["Bills"].tap()
        XCTAssertTrue(app.staticTexts["Next 30 days"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Coming up"].exists)

        // Switch to Accounts
        app.buttons["Accounts"].tap()
        XCTAssertTrue(app.buttons["Add account"].waitForExistence(timeout: 3) || app.staticTexts["No accounts yet"].exists)
    }

    // MARK: - 2. Account Management

    @MainActor
    func testCreateAccount() throws {
        let app = launchApp()

        app.buttons["Accounts"].tap()
        let addAccountButton = app.buttons["accounts.addButton"].exists ? app.buttons["accounts.addButton"] : app.buttons["Add account"].firstMatch
        XCTAssertTrue(addAccountButton.waitForExistence(timeout: 3))
        addAccountButton.tap()

        XCTAssertTrue(app.navigationBars["New account"].waitForExistence(timeout: 3))

        // Enter account name
        let nameField = app.textFields["e.g. Main bank"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("Wallet BCA\n")

        // Select type
        if app.buttons["Bank"].exists {
            app.buttons["Bank"].tap()
        }

        // Save
        let saveButton = app.buttons["accountEditor.saveButton"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 3))
        saveButton.tap()

        // Verify account appears in list
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Wallet BCA'")).firstMatch.waitForExistence(timeout: 3))
    }

    // MARK: - 3. Add Expense Flow

    @MainActor
    func testAddExpenseFlow() throws {
        let app = launchApp()

        let addButton = app.buttons["Add transaction"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        // Keypad entry: 5, 0, 0, 0
        XCTAssertTrue(app.buttons["5"].waitForExistence(timeout: 3))
        app.buttons["5"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()

        // Next to details
        let nextButton = app.buttons["Next"]
        XCTAssertTrue(nextButton.exists)
        nextButton.tap()

        // Select Category & Save
        XCTAssertTrue(app.staticTexts["Select category"].waitForExistence(timeout: 3))
        if app.buttons["Food & dining"].exists {
            app.buttons["Food & dining"].tap()
        }
        app.buttons["Save"].tap()

        // Check Activity tab for new expense
        XCTAssertTrue(app.buttons["Add transaction"].waitForExistence(timeout: 5))
        app.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Food & dining'")).firstMatch.waitForExistence(timeout: 3))
    }

    // MARK: - 4. Add Income Flow

    @MainActor
    func testAddIncomeFlow() throws {
        let app = launchApp()

        app.buttons["Add transaction"].tap()
        XCTAssertTrue(app.buttons["Income"].waitForExistence(timeout: 3))
        app.buttons["Income"].tap()

        // Keypad entry: 1, 0, 0, 0, 0
        app.buttons["1"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()

        app.buttons["Next"].tap()

        // Verify income fields
        XCTAssertTrue(app.staticTexts["From where"].waitForExistence(timeout: 3))
        app.buttons["Save"].tap()

        // Check Activity tab
        app.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] '+' OR label CONTAINS[c] 'Salary'")).firstMatch.waitForExistence(timeout: 3))
    }

    // MARK: - 5. Recurring Transaction in Bills

    @MainActor
    func testRecurringTransactionShowsInBills() throws {
        let app = launchApp()

        app.buttons["Add transaction"].tap()
        XCTAssertTrue(app.buttons["2"].waitForExistence(timeout: 3))
        app.buttons["2"].tap()
        app.buttons["5"].tap()
        app.buttons["0"].tap()

        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["Select category"].waitForExistence(timeout: 3))

        // Toggle Recurring
        let recurringSwitch = app.switches.matching(NSPredicate(format: "label CONTAINS[c] 'recurring'")).firstMatch
        let recurringButton = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'recurring'")).firstMatch
        if recurringSwitch.exists {
            recurringSwitch.switches.firstMatch.tap()
        } else if recurringButton.exists {
            recurringButton.tap()
        }

        app.buttons["Save"].tap()

        // Check Bills tab
        app.buttons["Bills"].tap()
        XCTAssertTrue(app.staticTexts["Next 30 days"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == 'Recurring'")).firstMatch.waitForExistence(timeout: 3))
    }

    // MARK: - 6. Settings & Upcoming Bills Card

    @MainActor
    func testSettingsSheetAndToggles() throws {
        let app = launchApp()

        let settingsButton = app.buttons["Settings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()

        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Monthly cycle"].exists)
        XCTAssertTrue(app.staticTexts["Month starts on"].exists)

        // Verify Reset all data button exists
        let resetButton = app.buttons["settings.resetAllDataButton"]
        if resetButton.waitForExistence(timeout: 2) {
            resetButton.tap()
            XCTAssertTrue(app.alerts["Reset All Data?"].waitForExistence(timeout: 2))
            app.alerts["Reset All Data?"].buttons["Cancel"].tap()
        }

        // Verify inspiration footer text
        let footerText = app.staticTexts["settings.inspirationFooter"]
        XCTAssertTrue(footerText.waitForExistence(timeout: 2))

        // Dismiss settings
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 3))

        // Tap Upcoming card on overview and verify navigation to Bills
        let upcomingCard = app.staticTexts["Upcoming"]
        if upcomingCard.waitForExistence(timeout: 3) {
            upcomingCard.tap()
            XCTAssertTrue(app.staticTexts["Next 30 days"].waitForExistence(timeout: 3))
        }
    }

    // MARK: - 7. Workspace Management

    @MainActor
    func testWorkspaceManagementAndCreation() throws {
        let app = launchApp()

        let picker = app.buttons["workspacePicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()

        let manageButton = app.buttons["Manage workspaces"]
        XCTAssertTrue(manageButton.waitForExistence(timeout: 3))
        manageButton.tap()

        XCTAssertTrue(app.navigationBars["Manage workspaces"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Default"].exists)

        // Tap New workspace
        let newWorkspaceButton = app.buttons["New workspace"]
        XCTAssertTrue(newWorkspaceButton.waitForExistence(timeout: 3))
        newWorkspaceButton.tap()

        XCTAssertTrue(app.navigationBars["New Workspace"].waitForExistence(timeout: 3))

        let nameField = app.textFields["e.g. Japan trip"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("Japan Vacation\n")

        app.buttons["Create workspace"].tap()

        // Verify Japan Vacation appears in Manage Workspaces
        XCTAssertTrue(app.staticTexts["Japan Vacation"].waitForExistence(timeout: 3))

        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["workspacePicker"].waitForExistence(timeout: 3))
    }
}
