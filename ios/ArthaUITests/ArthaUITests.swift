import XCTest

final class ArthaUITests: XCTestCase {
  @MainActor
  func testDemoScreens() {
    let app = XCUIApplication()
    app.launchArguments = ["-testLedger", UUID().uuidString]
    app.launch()
    app.buttons["More"].tap()
    app.buttons["Explore demo"].tap()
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
    tap("entry-Lunch")
    XCTAssertTrue(app.textFields["Description"].waitForExistence(timeout: 5))
    tap("Cancel")
    tap("Insights")
    XCTAssertTrue(app.staticTexts["Net cash flow"].waitForExistence(timeout: 5))
    tap("More")
    tap("Explore demo")
    XCTAssertTrue(app.navigationBars["Artha · Demo"].waitForExistence(timeout: 5))
    tap("More")
    tap("Switch to personal")
    expect("entry-Lunch")
  }
}
