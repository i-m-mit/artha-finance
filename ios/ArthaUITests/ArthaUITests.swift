import XCTest

final class ArthaUITests: XCTestCase {
  @MainActor
  private func exploreDemo(in app: XCUIApplication) {
    let demo = app.buttons["Explore demo"]
    if !demo.waitForExistence(timeout: 1) || !demo.isHittable { app.swipeUp() }
    demo.tap()
  }

  #if targetEnvironment(simulator)
  @MainActor
  func testPasteTransactionSMS() {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    app.launch()
    UIPasteboard.general.setItems(
      [["public.utf8-plain-text": "INR 250.50 credited to A/c XX4321 from Example Corp. Avl Bal INR 8900"]],
      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
    app.buttons["More"].tap()
    let paste = app.buttons["pasteSMS"]
    XCTAssertTrue(paste.waitForExistence(timeout: 5))
    paste.tap()
    XCTAssertTrue(app.navigationBars["Review SMS credit"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Income"].isSelected)
    XCTAssertEqual(app.textFields["Description"].value as? String, "Example Corp")
    XCTAssertEqual(app.textFields["Amount (₹)"].value as? String, "250.50")
    app.buttons["Cancel"].tap()
    app.buttons.matching(NSPredicate(format: "label CONTAINS 'Example Corp'")).firstMatch.tap()
    app.buttons["Save"].tap()
    app.buttons["Activity"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["entry-Example Corp"].firstMatch.waitForExistence(timeout: 5))
  }
  #endif

  @MainActor
  private func swipeBack(in app: XCUIApplication) {
    let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5))
    let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
    edge.press(forDuration: 0.05, thenDragTo: end)
  }

  @MainActor
  func testAccountSwipeBack() {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    app.launch()
    app.buttons["More"].tap()
    app.buttons["Accounts"].tap()
    let cash = app.buttons["account-Cash"]
    XCTAssertTrue(cash.waitForExistence(timeout: 5))
    cash.tap()
    XCTAssertTrue(app.buttons["Clear · All dates · Cash"].waitForExistence(timeout: 5))
    swipeBack(in: app)
    XCTAssertTrue(app.navigationBars["Accounts"].waitForExistence(timeout: 5))
    XCTAssertTrue(cash.isHittable)
    app.buttons["Activity"].tap()
    XCTAssertTrue(app.buttons["chooseMonth"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testCategorySwipeBack() {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    app.launch()
    app.buttons["More"].tap()
    exploreDemo(in: app)
    XCTAssertTrue(app.staticTexts["dashboardBalance"].waitForExistence(timeout: 5))

    func checkReturn(to title: String, allDates: Bool) {
      let category = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Housing'")).firstMatch
      for _ in 0..<5 {
        if category.exists && category.isHittable { break }
        app.swipeUp()
      }
      category.tap()
      let filter = allDates ? "Clear · All dates · Housing" : "Clear · Housing"
      XCTAssertTrue(app.buttons[filter].waitForExistence(timeout: 5))
      swipeBack(in: app)
      XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
      XCTAssertTrue(category.isHittable)
    }

    app.buttons["Insights"].tap()
    checkReturn(to: "Insights", allDates: false)
    app.buttons["More"].tap()
    app.buttons["Categories"].tap()
    checkReturn(to: "Categories", allDates: true)
    app.buttons["Activity"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["entry-Market"].firstMatch.waitForExistence(timeout: 5))
  }

  @MainActor
  func testWidgetShortcuts() {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    func open(_ action: String) {
      app.open(URL(string: "artha-finance://widget/" + action)!)
    }
    open("expense")
    let description = app.textFields["Description"]
    XCTAssertTrue(description.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Expense"].isSelected)
    description.tap()
    description.typeText("Unsaved")
    // Application.open performs a cold launch; use the system for a warm link.
    XCUIDevice.shared.system.open(URL(string: "artha-finance://widget/budget")!)
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let confirm = springboard.alerts.buttons["Open"]
    if confirm.waitForExistence(timeout: 2) { confirm.tap() }
    XCTAssertEqual(description.value as? String, "Unsaved")
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.navigationBars["Budgets"].waitForExistence(timeout: 5))
    open("voice")
    XCTAssertTrue(app.buttons["Start voice entry"].waitForExistence(timeout: 5))
    open("inbox")
    XCTAssertTrue(app.navigationBars["Payment Inbox"].waitForExistence(timeout: 5))
    open("renewals")
    XCTAssertTrue(app.navigationBars["Subscriptions"].waitForExistence(timeout: 5))
    open("overview")
    XCTAssertTrue(app.staticTexts["dashboardBalance"].waitForExistence(timeout: 5))
    open("spending")
    XCTAssertTrue(app.buttons["Clear · Expense"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testSubscriptionLifecycle() {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    app.launch()
    func tap(_ title: String) {
      let button = app.buttons[title].firstMatch
      XCTAssertTrue(button.waitForExistence(timeout: 5), title)
      button.tap()
    }
    tap("More")
    tap("Subscriptions")
    tap("Add subscription")
    app.textFields["Description"].tap()
    app.textFields["Description"].typeText("Stream")
    app.textFields["Amount (₹)"].tap()
    app.textFields["Amount (₹)"].typeText("150")
    tap("Save")
    XCTAssertTrue(app.staticTexts["Stream"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts[Decimal(1800).formatted(
      .currency(code: "INR").locale(Locale(identifier: "en_IN")))].exists)
    tap("Pause")
    tap("Resume")
    tap("Cancel")
    tap("Cancel subscription")
    XCTAssertTrue(app.staticTexts["Stream"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Pause"].exists)
    tap("Activity")
    XCTAssertTrue(app.descendants(matching: .any)["entry-Stream"].firstMatch.waitForExistence(timeout: 5))
  }

  @MainActor
  func testQuickSwitchKeepsActivityDraft() {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString, "-locked", "YES"]
    app.launch()
    app.buttons["Activity"].tap()
    app.buttons["Add transaction"].tap()
    let description = app.textFields["Description"]
    description.tap()
    description.typeText("Groceries")
    XCUIDevice.shared.press(.home)
    app.activate()
    XCTAssertTrue(description.waitForExistence(timeout: 5))
    XCTAssertTrue(description.isHittable)
    XCTAssertEqual(description.value as? String, "Groceries")
    XCTAssertFalse(app.buttons["Unlock"].exists)
  }

  @MainActor
  func testPhoneFirstPairing() throws {
    let env = ProcessInfo.processInfo.environment
    guard let origin = env["ARTHA_TEST_URL"], origin.hasPrefix("http://127.0.0.1:"),
      let code = env["ARTHA_TEST_CODE"]
    else { throw XCTSkip("Requires a disposable loopback server") }
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    app.launch()
    func tap(_ label: String) {
      let button = app.buttons[label].firstMatch
      if !button.waitForExistence(timeout: 1) || !button.isHittable { app.swipeUp() }
      XCTAssertTrue(button.waitForExistence(timeout: 8), label)
      button.tap()
    }
    func fill(_ field: XCUIElement, _ value: String) {
      field.tap()
      field.typeText(value)
    }
    tap("Add transaction")
    fill(app.textFields["Description"], "Phone purchase")
    fill(app.textFields["Amount (₹)"], "123")
    tap("Save")
    tap("More")
    tap("On this iPhone")
    fill(app.textFields.firstMatch, origin)
    fill(app.secureTextFields["Pairing code"], code)
    tap("Use iPhone records")
    tap("Back up Mac and use iPhone")
    XCTAssertTrue(app.staticTexts["Synced with Mac"].waitForExistence(timeout: 10))
    app.terminate()
    app.launch()
    XCTAssertTrue(app.descendants(matching: .any)["entry-Phone purchase"].firstMatch.waitForExistence(timeout: 5))
    tap("More")
    tap("Synced with Mac")
    tap("Disconnect")
    tap("Disconnect")
    XCTAssertTrue(app.buttons["Use iPhone records"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testDemoScreens() {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    app.launch()
    app.buttons["More"].tap()
    exploreDemo(in: app)
    XCTAssertTrue(app.staticTexts["dashboardBalance"].waitForExistence(timeout: 5))
    for tab in ["Overview", "Activity", "Budgets", "Insights", "More"] {
      app.buttons[tab].firstMatch.tap()
      let shot = XCTAttachment(screenshot: app.screenshot())
      shot.name = tab
      shot.lifetime = .keepAlways
      add(shot)
    }
  }

  @MainActor
  func testActivityMonthPicker() {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    app.launch()
    app.buttons["Activity"].tap()
    let picker = app.buttons["chooseMonth"].firstMatch
    XCTAssertTrue(picker.waitForExistence(timeout: 5))
    let original = picker.label
    picker.tap()
    app.buttons["Previous year"].tap()
    let october = app.buttons["month-10"]
    XCTAssertTrue(october.isHittable)
    XCTAssertFalse(october.label.hasPrefix("M10"))
    XCTAssertTrue(app.buttons["This month"].isHittable)
    let preview = XCTAttachment(screenshot: app.screenshot())
    preview.lifetime = .keepAlways
    add(preview)
    october.tap()
    XCTAssertTrue(picker.waitForExistence(timeout: 5))
    XCTAssertNotEqual(picker.label, original)
    picker.tap()
    app.buttons["This month"].tap()
    XCTAssertTrue(picker.waitForExistence(timeout: 5))
    XCTAssertEqual(picker.label, original)
  }

  @MainActor
  func testLedgerFlow() throws {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    app.launch()
    func fill(_ field: XCUIElement, _ value: String) {
      field.tap()
      field.typeText(value)
    }
    func tap(_ name: String) {
      let button = app.buttons[name].firstMatch
      XCTAssertTrue(button.waitForExistence(timeout: 5), name)
      button.tap()
    }
    func expect(_ identifier: String) {
      let label = app.descendants(matching: .any)[identifier].firstMatch
      XCTAssertTrue(label.waitForExistence(timeout: 5), identifier)
    }
    XCTAssertFalse(app.buttons["Add account"].exists)
    tap("More")
    tap("Accounts")
    tap("Add account")
    fill(app.textFields["Account name"], "Bank")
    tap("Save")
    expect("account-Bank")
    tap("Overview")
    tap("Add transaction")
    fill(app.textFields["Description"], "Lunch")
    fill(app.textFields["Amount (₹)"], "125.50")
    tap("Save")
    expect("entry-Lunch")
    XCTAssertEqual(
      app.staticTexts["dashboardBalance"].label,
      Decimal(string: "-125.50")!.formatted(
        .currency(code: "INR").locale(Locale(identifier: "en_IN"))))
    app.terminate()
    app.launch()
    expect("entry-Lunch")
    expect("dashboardBalance")
    XCTAssertEqual(
      app.staticTexts["dashboardBalance"].label,
      Decimal(string: "-125.50")!.formatted(
        .currency(code: "INR").locale(Locale(identifier: "en_IN"))))
    XCTAssertFalse(app.buttons["account-Bank"].exists)
    tap("More")
    tap("Accounts")
    expect("account-Bank")
    tap("Edit Bank")
    tap("Cancel")
    app.navigationBars.buttons.firstMatch.tap()
    tap("Budgets")
    tap("Add budget")
    fill(app.textFields["Amount (₹)"], "150")
    tap("Save")
    XCTAssertTrue(app.staticTexts["83%"].waitForExistence(timeout: 6))
    tap("Activity")
    expect("entry-Lunch")
    let dailyNet = app.staticTexts.matching(
      NSPredicate(format: "identifier BEGINSWITH 'activityNet-'")).firstMatch
    XCTAssertEqual(dailyNet.label, "Net " + Decimal(string: "-125.50")!.formatted(
      .currency(code: "INR").locale(Locale(identifier: "en_IN"))))
    tap("entry-Lunch")
    XCTAssertTrue(app.textFields["Description"].waitForExistence(timeout: 5))
    tap("Cancel")
    tap("Insights")
    XCTAssertTrue(app.staticTexts["Net cash flow"].waitForExistence(timeout: 5))
    tap("More")
    exploreDemo(in: app)
    XCTAssertTrue(app.navigationBars["Artha · Demo"].waitForExistence(timeout: 5))
    tap("More")
    tap("Switch to personal")
    expect("entry-Lunch")
  }
}
