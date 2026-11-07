import XCTest

final class BiloUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAppOpensEmptyAndMainTabs() throws {
        let app = launchApp()

        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Plan your spending"].exists)
        XCTAssertTrue(app.staticTexts["Running Hot"].exists || app.staticTexts["On Track"].exists)

        app.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts["Spent"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["No activity"].exists)

        app.buttons["Bills"].tap()
        XCTAssertTrue(app.staticTexts["Next 30 days"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Nothing due in the next 30 days."].exists)

        app.buttons["Accounts"].tap()
        XCTAssertTrue(app.staticTexts["No accounts yet"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testTransactionIsSavedAndAppearsInActivity() throws {
        let app = launchConfiguredApp()

        app.buttons["Add transaction"].tap()
        let accountPicker = app.buttons["transaction.accountPicker"]
        XCTAssertTrue(accountPicker.waitForExistence(timeout: 3))
        accountPicker.tap()
        app.buttons["Cash"].tap()

        app.buttons["1"].tap()
        app.buttons["2"].tap()
        app.buttons["5"].tap()
        app.buttons["Next"].tap()
        XCTAssertTrue(app.staticTexts["Select Category"].waitForExistence(timeout: 3))
        app.buttons["Save"].tap()

        XCTAssertTrue(app.buttons["Add transaction"].waitForExistence(timeout: 3))
        app.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts["Food & dining"].waitForExistence(timeout: 3))
        app.buttons["activity.categoryFilter"].tap()
        app.buttons["Food & dining"].tap()
        XCTAssertTrue(app.staticTexts["Food & dining"].exists)

        app.buttons["Previous activity cycle"].tap()
        XCTAssertTrue(app.staticTexts["No activity"].waitForExistence(timeout: 3))
        app.buttons["Next activity cycle"].tap()
        XCTAssertTrue(app.staticTexts["Food & dining"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testBillsCalendarFiltersTheUpcomingList() throws {
        let app = launchConfiguredApp()
        app.buttons["Bills"].tap()
        XCTAssertTrue(app.staticTexts["Nothing due in the next 30 days."].waitForExistence(timeout: 3))

        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date()))!
        let tomorrowLabel = tomorrow.formatted(.dateTime.weekday(.wide).month(.wide).day())
        let tomorrowButton = app.buttons[tomorrowLabel]
        XCTAssertTrue(tomorrowButton.waitForExistence(timeout: 3))
        tomorrowButton.tap()

        XCTAssertTrue(app.staticTexts["Nothing due on this day."].waitForExistence(timeout: 3))
    }

    @MainActor
    func testAccountBalanceCanBeEdited() throws {
        let app = launchConfiguredApp()
        app.buttons["Accounts"].tap()
        let cashAccount = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Cash")).firstMatch
        XCTAssertTrue(cashAccount.waitForExistence(timeout: 3))
        cashAccount.tap()

        XCTAssertTrue(app.navigationBars["Edit balance"].waitForExistence(timeout: 3))
        let balanceField = app.textFields.firstMatch
        XCTAssertTrue(balanceField.exists)
        balanceField.tap()
        balanceField.typeText("1000")
        app.buttons["Save balance"].tap()

        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "1.000")).firstMatch.waitForExistence(timeout: 3))
    }

    @MainActor
    func testSettingsAndWorkspaceCreation() throws {
        let app = launchConfiguredApp()

        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Month starts on"].exists)
        let safeToSpendToggle = app.switches["Safe to spend"]
        XCTAssertTrue(safeToSpendToggle.exists)
        let originalToggleValue = safeToSpendToggle.value as? String
        safeToSpendToggle.tap()
        XCTAssertNotEqual(safeToSpendToggle.value as? String, originalToggleValue)
        safeToSpendToggle.tap()
        XCTAssertEqual(safeToSpendToggle.value as? String, originalToggleValue)
        app.buttons["Categories & accounts"].tap()
        XCTAssertTrue(app.navigationBars["Edit your setup"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        app.buttons["Done"].tap()

        app.buttons["workspacePicker"].tap()
        app.buttons["Manage workspaces"].tap()
        XCTAssertTrue(app.navigationBars["Manage workspaces"].waitForExistence(timeout: 3))
        let workspaceName = "Trip Test"
        let nameField = app.textFields["Workspace name"]
        nameField.tap()
        nameField.typeText(workspaceName)
        app.buttons["Create workspace"].tap()
        app.buttons["Done"].tap()

        XCTAssertTrue(app.staticTexts[workspaceName].waitForExistence(timeout: 3))
    }

    @MainActor
    private func launchConfiguredApp() -> XCUIApplication {
        let app = launchApp()
        app.buttons["Settings"].tap()
        app.buttons["Categories & accounts"].tap()
        XCTAssertTrue(app.navigationBars["Edit your setup"].waitForExistence(timeout: 3))
        completeSetup(in: app)
        app.buttons["Done"].tap()
        return app
    }

    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        return app
    }

    @MainActor
    private func completeSetup(in app: XCUIApplication) {
        for _ in 0..<4 {
            let continueButton = app.buttons["Continue"]
            XCTAssertTrue(continueButton.waitForExistence(timeout: 3))
            continueButton.tap()
        }
        let finishButton = app.buttons["Finish setup"]
        XCTAssertTrue(finishButton.waitForExistence(timeout: 3))
        finishButton.tap()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 5))
    }
}
