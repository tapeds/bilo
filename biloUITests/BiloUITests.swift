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

    @MainActor
    func testAppLaunchesAndMainTabsWork() throws {
        let app = launchApp()

        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add transaction"].exists)

        app.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts["No activity yet"].waitForExistence(timeout: 3) || app.staticTexts["Spent"].exists)

        app.buttons["Bills"].tap()
        XCTAssertTrue(app.staticTexts["Next 7 days"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Coming up"].exists)

        app.buttons["Accounts"].tap()
        XCTAssertTrue(app.buttons["Add account"].waitForExistence(timeout: 3) || app.staticTexts["No accounts yet"].exists)
    }

    @MainActor
    func testCreateAccount() throws {
        let app = launchApp()

        app.buttons["Accounts"].tap()
        let addAccountButton = app.buttons["accounts.addButton"].exists ? app.buttons["accounts.addButton"] : app.buttons["Add account"].firstMatch
        XCTAssertTrue(addAccountButton.waitForExistence(timeout: 3))
        addAccountButton.tap()

        XCTAssertTrue(app.navigationBars["New account"].waitForExistence(timeout: 3))

        let nameField = app.textFields["e.g. Main bank"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("Wallet BCA\n")

        if app.buttons["Bank"].exists {
            app.buttons["Bank"].tap()
        }

        let saveButton = app.buttons["accountEditor.saveButton"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 3))
        saveButton.tap()

        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Wallet BCA'")).firstMatch.waitForExistence(timeout: 3))
    }

    @MainActor
    func testAddExpenseFlow() throws {
        let app = launchApp()

        let addButton = app.buttons["Add transaction"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()

        XCTAssertTrue(app.buttons["5"].waitForExistence(timeout: 3))
        app.buttons["5"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()

        let nextButton = app.buttons["Next"]
        XCTAssertTrue(nextButton.exists)
        nextButton.tap()

        XCTAssertTrue(app.staticTexts["Select category"].waitForExistence(timeout: 3))
        if app.buttons["Food & dining"].exists {
            app.buttons["Food & dining"].tap()
        }
        app.buttons["Save"].tap()

        XCTAssertTrue(app.buttons["Add transaction"].waitForExistence(timeout: 5))
        app.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Food & dining'")).firstMatch.waitForExistence(timeout: 3))
    }

    @MainActor
    func testAddIncomeFlow() throws {
        let app = launchApp()

        app.buttons["Add transaction"].tap()
        XCTAssertTrue(app.buttons["Income"].waitForExistence(timeout: 3))
        app.buttons["Income"].tap()

        app.buttons["1"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()
        app.buttons["0"].tap()

        app.buttons["Next"].tap()

        XCTAssertTrue(app.staticTexts["From where"].waitForExistence(timeout: 3))
        app.buttons["Save"].tap()

        app.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] '+' OR label CONTAINS[c] 'Salary'")).firstMatch.waitForExistence(timeout: 3))
    }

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

        let monthlyButton = app.buttons["Monthly"]
        if monthlyButton.waitForExistence(timeout: 2) {
            monthlyButton.tap()
        }

        app.buttons["Save"].tap()

        app.buttons["Bills"].tap()
        XCTAssertTrue(app.staticTexts["Next 7 days"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == 'Recurring'")).firstMatch.waitForExistence(timeout: 3))
    }

    @MainActor
    func testSettingsSheetAndToggles() throws {
        let app = launchApp()

        let settingsButton = app.buttons["Settings"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()

        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Monthly cycle"].exists)
        XCTAssertTrue(app.staticTexts["Month starts on"].exists)
        XCTAssertTrue(app.staticTexts["Upcoming bills"].exists)

        let resetButton = app.buttons["settings.resetAllDataButton"]
        if resetButton.waitForExistence(timeout: 2) {
            resetButton.tap()
            XCTAssertTrue(app.alerts["Reset All Data?"].waitForExistence(timeout: 2))
            app.alerts["Reset All Data?"].buttons["Cancel"].tap()
        }

        let footerText = app.staticTexts["settings.inspirationFooter"]
        XCTAssertTrue(footerText.waitForExistence(timeout: 2))

        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 3))

        let upcomingCard = app.staticTexts["Upcoming · 7d"]
        if upcomingCard.waitForExistence(timeout: 3) {
            upcomingCard.tap()
            XCTAssertTrue(app.staticTexts["Next 7 days"].waitForExistence(timeout: 3))
        }
    }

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

        let newWorkspaceButton = app.buttons["New workspace"]
        XCTAssertTrue(newWorkspaceButton.waitForExistence(timeout: 3))
        newWorkspaceButton.tap()

        XCTAssertTrue(app.navigationBars["New Workspace"].waitForExistence(timeout: 3))

        let nameField = app.textFields["e.g. Japan trip"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 3))
        nameField.tap()
        nameField.typeText("Japan Vacation\n")

        app.buttons["Create workspace"].tap()

        XCTAssertTrue(app.staticTexts["Japan Vacation"].waitForExistence(timeout: 3))

        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["workspacePicker"].waitForExistence(timeout: 3))
    }
}
