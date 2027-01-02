import Foundation

let upi = try UPIDraft.parse("Payment successful\nPaid to\nFresh Market\n₹1,250.50\n28 Dec 2026\nUTR: 123456789012")
precondition(upi.payee == "Fresh Market" && upi.day == "2026-12-28" && Money.parse(upi.amount) == 125050)
let repeatPayment = try UPIDraft.parse("Paid to: Fresh Market\nINR 1250.50\n28/12/2026\nUPI transaction ID\n123456789012")
precondition(repeatPayment.id == upi.id && repeatPayment.day == upi.day)
let ambiguous = try UPIDraft.parse("Payment successful\nTo: Corner Store\nRs. 45\nBalance ₹5,900")
precondition(ambiguous.amount.isEmpty && ambiguous.day.isEmpty && ambiguous.payee == "Corner Store")
let splitAmount = try UPIDraft.parse("Sent to Alice\n₹\n1,23,456.78\nDec 5, 2026")
precondition(splitAmount.day == "2026-12-05" && splitAmount.amount == "123456.78")
let googlePay = "To Tea Shop\n₴50\nPay again\nCompleted\n30 Dec 2026, 4:22pm\nBank 0212\nPayment of R50 completed\nUPI reference number\n123456789012"
let tea = try UPIDraft.parse(googlePay)
precondition(tea.amount == "50" && tea.payee == "Tea Shop" && tea.day == "2026-12-30")
let conflicting = try UPIDraft.parse(googlePay + "\nBalance ₹900")
precondition(conflicting.amount.isEmpty)
let otherCurrency = try UPIDraft.parse("To Tea Shop\nPayment of R50 completed")
precondition(otherCurrency.amount.isEmpty)
let leadingSeven = try UPIDraft.parse("To Tea Shop\nPayment of ₹750 completed\nUPI")
precondition(leadingSeven.amount == "750")
for text in ["Payment pending", "Failed", "Received from Amit", "Refunded", "Payment request"] {
  do {
    _ = try UPIDraft.parse(text + "\n₹500\nPaid to Shop")
    fatalError("Accepted non-expense")
  } catch UPIDraft.ScanError.notPaid {}
}
precondition((try? UPIDraft.parse("Balance ₹12,000")) == nil)
print("UPI screenshot parsing checks passed")

let debitSMS = "INR 1,250.50 debited from A/c XX9876 on 28-12-26 to Fresh Market via UPI Ref No. 123456789012. Avl Bal INR 85,000."
let debit = try UPIDraft.parseSMS(debitSMS)
precondition(debit.sms == .debit && debit.payee == "Fresh Market" && debit.day == "2026-12-28")
precondition(debit.amount == "1250.5" && debit.id == upi.id)
let encoded = try JSONEncoder().encode(debit)
let stored = String(decoding: encoded, as: UTF8.self)
precondition(!stored.contains("XX9876") && !stored.contains("123456789012") && !stored.contains("85,000"))
let oldDraft = try JSONDecoder().decode(UPIDraft.self, from: JSONEncoder().encode(upi))
precondition(oldDraft.sms == nil && oldDraft.id == upi.id)
let credit = try UPIDraft.parseSMS("A/c XX1234 credited with Rs.1,23,456.78 from Example Corp on 29Dec26. Available balance Rs. 2,00,000")
precondition(credit.sms == .credit && credit.amount == "123456.78" && credit.payee == "Example Corp")
precondition(credit.day == "2026-12-29")
let card = try UPIDraft.parseSMS("Rs. 750 spent on Credit Card XX4321 at Tea Shop on 30-Dec-2026. Avl limit Rs. 3000")
precondition(card.sms == .debit && card.amount == "750" && card.day == "2026-12-30" && card.payee == "Tea Shop")
let vpa = try UPIDraft.parseSMS("Sent ₹50 to person@bank on 28/12/26. UPI Ref 987654321098")
precondition(vpa.payee.isEmpty && vpa.day == "2026-12-28")
let repeatSMS = try UPIDraft.parseSMS("Sent ₹50 to person@bank\non 28/12/26. UPI Ref 987654321098")
precondition(repeatSMS.id == vpa.id)
let twoSides = try UPIDraft.parseSMS("Bank Acct XX9876 debited for Rs 50 on 28-Dec-26; Tea Shop credited. UPI:987654321098")
precondition(twoSides.sms == .debit && twoSides.payee == "Tea Shop" && twoSides.id == vpa.id)
let purchase = try UPIDraft.parseSMS("Your card ending 1234 was used for INR 850 at Balaji Stores. Avl limit: INR 5000")
precondition(purchase.sms == .debit && purchase.payee == "Balaji Stores")
for message in [
  "OTP 654321 for INR 500 spent at Store", "Rs 400 debited failed", "INR 500 will be debited tomorrow",
  "Your balance is INR 250", "Not debited Rs. 500", "Debited USD 10. Avl Bal INR 3500",
  "INR 40 debited, INR 90 credited", "Payment request received for ₹500", "Rs.0 paid", "Rs 10.123 spent",
  "INR 123,45,678 debited", "Your payment of INR 500 was not processed"
] {
  precondition((try? UPIDraft.parseSMS(message)) == nil, message)
}
print("Transaction SMS parsing checks passed")

let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: folder) }
let file = LedgerFile(url: folder.appendingPathComponent("ledger.json"))
var db = try file.load()
precondition(db.accounts.count == 1 && db.rows.isEmpty)
let cash = db.accounts[0]
let bank = Account(name: "Bank", opening: 5000)
db.accounts.append(bank)
precondition(Money.parse("123.4") == 12340 && Money.parse("0.09") == 9)
for input in ["", "-1", "1.234", "1,2", "1e5", "9999999999999999999"] {
  precondition(Money.parse(input) == nil)
}
db.rows = [
  Entry(
    name: "Work", amount: 10000, type: .income, account: bank.id, cat: "Salary", date: "2026-11-30"),
  Entry(
    name: "ATM", amount: 3000, type: .transfer, account: bank.id, to: cash.id, cat: "Transfer",
    date: "2026-12-01"),
  Entry(
    name: "Lunch", amount: 1250, type: .expense, account: cash.id, cat: "Food & dining",
    date: "2026-12-02"),
]
try file.save(db)
db.rows[1].to = bank.id
do {
  try file.save(db)
  fatalError("Accepted self-transfer")
} catch CocoaError.fileReadCorruptFile {}
let saved = try file.load()
precondition(saved.balance(bank, through: "2026-11") == 15000)
precondition(saved.balance(bank, through: "2026-12") == 12000)
precondition(saved.balance(cash, through: "2026-12") == 1750)
precondition(saved.total(.expense, in: "2026-12") == 1250)
precondition(saved.total(.income, in: "2026-12") == 0)
precondition(saved.entries(in: "2026-12").map(\.name) == ["Lunch", "ATM"])
var activity = saved
activity.rows.append(
  Entry(name: "Refund", amount: 500, type: .income, account: cash.id, cat: "Refunds",
    date: "2026-12-02"))
let days = ActivityDay.grouped(activity.results(Filters(all: true), "2026-12"))
precondition(days.map(\.id) == ["2026-12-02", "2026-12-01", "2026-11-30"])
precondition(days.map(\.net) == [-750, 0, 10000])
precondition(days[0].entries.map(\.name) == ["Refund", "Lunch"])
precondition(ActivityDay.grouped(activity.results(Filters(q: "Lunch"), "2026-12")).first?.net == -1250)
try Data("broken".utf8).write(to: file.url)
do {
  _ = try file.load()
  fatalError("Ignored corrupt file")
} catch {}
print("Ledger checks passed")

var streaming = saved
var details = Subscription(trial: true)
details.record(1250, frequency: "Quarterly", on: "2027-01-01")
streaming.schedules = [
  Schedule(id: "stream", entry: saved.rows[2], next: "2027-01-31",
    frequency: "Quarterly", anchor: 31, subscription: details)
]
try streaming.validate()
do {
  var ledger = activity
  ledger.budgets = ["Food & dining": 5000]
  ledger.rows.append(Entry(name: "Bus", amount: 250, type: .expense, account: cash.id,
    cat: "Transport", date: "2026-12-02"))
  ledger.rows.append(Entry(name: "Bus", amount: 200, type: .expense, account: cash.id,
    cat: "Transport", date: "2026-11-30"))
  var trial = streaming.schedules[0]
  trial.next = "2026-12-09"
  var paused = trial
  paused.id = "paused"
  paused.paused = true
  ledger.schedules = [paused, trial]
  let today = dayDate("2026-12-02")!
  let widget = ledger.widgetSnapshot(on: today, demo: true, hidden: false)
  let totals = widget.totals!
  precondition(widget.demo && widget.day == WidgetSnapshot.dayKey(today))
  precondition(totals.balance == 13800 && totals.income == 500 && totals.expenses == 1500)
  precondition(totals.spent == 1250 && totals.budget == 5000)
  precondition(widget.week(on: today) == [0, 0, 0, 0, 200, 0, 1500])
  precondition(widget.week(on: dayDate("2026-12-03")!) == [0, 0, 0, 200, 0, 1500, 0])
  precondition(widget.week(on: dayDate("2026-12-09")!) == Array(repeating: 0, count: 7))
  precondition(widget.upcoming(on: dayDate("2026-12-01")!).isEmpty)
  precondition(widget.upcoming(on: today).count == 1 && totals.renewals[0].trial)
  let hidden = ledger.widgetSnapshot(on: today, demo: false, hidden: true)
  precondition(hidden.totals == nil && hidden.week(on: today).isEmpty && hidden.upcoming(on: today).isEmpty)
  let encoded = try JSONEncoder().encode(widget)
  let roundtrip = try JSONDecoder().decode(WidgetSnapshot.self, from: encoded)
  precondition(roundtrip == widget)
  for route in WidgetDestination.allCases {
    precondition(WidgetDestination(url: route.url) == route)
  }
  for bad in ["https://widget/inbox", "artha-finance://widget/save",
    "artha-finance://widget/expense?amount=500", "artha-finance://other/voice"] {
    precondition(WidgetDestination(url: URL(string: bad)!) == nil)
  }
  print("Widget summary, privacy and shortcut checks passed")
}
precondition(streaming.annualSubscriptionCost == 5000)
streaming.post(through: "2027-01-30")
precondition(streaming.rows.count == saved.rows.count)
streaming.post(through: "2027-01-31")
precondition(streaming.schedules[0].next == "2027-04-30")
precondition(streaming.schedules[0].subscription?.trial == false)
streaming.schedules[0].paused = true
precondition(streaming.annualSubscriptionCost == 0)
streaming.post(through: "2027-04-30")
precondition(streaming.rows.count == saved.rows.count + 1)
streaming.schedules[0].paused = false
streaming.schedules[0].entry.amount = 1350
streaming.schedules[0].subscription?.record(1350, frequency: "Quarterly", on: "2027-04-01")
streaming.schedules[0].subscription?.record(1350, frequency: "Quarterly", on: "2027-04-02")
streaming.schedules[0].end = "2027-04-30"
streaming.post(through: "2027-07-31")
streaming.post(through: "2028-01-31")
let archived = try Ledger.read(JSONEncoder().encode(streaming))
precondition(archived.rows.suffix(2).map(\.amount) == [1250, 1350])
precondition(archived.activeSubscriptions.isEmpty)
precondition(archived.schedules[0].subscription?.cancelledOn == "2027-04-30")
precondition(archived.schedules[0].subscription?.prices.count == 2)
print("Subscription checks passed")

var plan = saved
plan.accounts[0].opening = -500
plan.budgets["Food & dining"] = 2000
plan.yearly["Food & dining"] = 12000
plan.rows[2].note = "Dinner #Weekend #goa"
plan.rows[2].tags = ["goa"]
plan.views.append(
  SavedView(name: "Trip", filters: Filters(cat: "Food & dining", tag: "goa", all: true)))
plan.schedules.append(
  Schedule(
    id: "rent", entry: plan.rows[2], next: "2027-01-31", frequency: "Monthly", anchor: 31,
    end: "2027-03-31"))
plan.rename(nil, "goa", "trip")
plan.rename(.expense, "Food & dining", "Meals")
precondition(plan.budgets["Meals"] == 2000 && plan.yearly["Meals"] == 12000)
precondition(plan.schedules.first?.entry.note == "Dinner #Weekend #trip")
precondition(plan.results(plan.views[0].filters, "2027-01").count == 1)
plan.post(through: "2027-02-28")
precondition(plan.schedules.first?.next == "2027-03-31")
plan.rows.removeAll { $0.id == "rent:2027-02-28" }
plan.post(through: "2027-04-01")
precondition(plan.rows.count == 5 && plan.schedules.isEmpty && plan.rows.last?.date == "2027-03-31")
precondition(plan.spent("Meals", "2027") == 2500)
precondition(plan.csv(plan.rows).contains("#trip"))
precondition(advance("2024-02-29", "Yearly", 29) == "2025-02-28")
precondition(advance("2024-12-31", "Every two weeks", 1) == "2025-01-14")
plan.loans = [
  Loan(
    name: "Test", kind: "Lent", amount: 100, payments: [Payment(amount: 101, date: "2027-01-01")])
]
do {
  try plan.validate()
  fatalError("Accepted overpayment")
} catch {}
let legacy = try Ledger.read(
  Data(#"{"accounts":[{"id":"cash","name":"Cash","opening":0}],"rows":[]}"#.utf8), legacy: true)
precondition(legacy.accounts[0].kind == "Cash")
print("Planning and migration checks passed")
if CommandLine.arguments.count == 3 {
  let input = URL(fileURLWithPath: CommandLine.arguments[1])
  let key = Data(0..<32)
  let payload = try JSONDecoder().decode(Vault.self, from: Data(contentsOf: input))
  var web = try payload.open(key)
  precondition(web.rows.count == 204 && web.views[0].filters.q == "coffee")
  web.post(through: "2027-01-31")
  web.rename(nil, "trip", "holiday")
  try web.validate()
  let result = try Vault(web, version: payload.version, key: key)
  try JSONEncoder().encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
  print("Read encrypted web ledger")
}

let testKey = Data(0..<32)
let pasted = try Mac.pairingKey(" \n" + testKey.base64EncodedString().dropLast() + " ")
precondition(pasted == testKey && (try? Mac.pairingKey("short")) == nil)
let lan = try Mac("192.168.1.2:4174", pasted)
precondition(lan.endpoint.absoluteString == "http://192.168.1.2:4174")
precondition(Mac.guidance(URLError(.notConnectedToInternet)).contains("Local Network"))
for address in [
  "http://192.168.0.1:4174", "http://10.0.0.2", "http://172.31.2.1/", "https://mac.local:4443",
] {
  _ = try Mac(address, testKey)
}
for address in [
  "http://example.com", "http://8.8.8.8", "http://172.32.1.1", "http://172.15.0.1",
  "http://192.168.1.3@other.com", "http://10.0.0.1/vault", "http://10.1.1.1?x",
  "http://10.01.0.1", "http://[::1]", "http://169.254.1.10", "http://10.2.3.4:99999",
] {
  precondition((try? Mac(address, testKey)) == nil, address)
}
if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--phone-test" {
  let origin = CommandLine.arguments[2]
  let key = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3]))
  let mac = try Mac(origin, key)
  let summary = try await mac.preview()
  precondition(summary.version == 1 && summary.count == 0)
  let (seeded, _, warning) = try await mac.request(summary.version, upload: saved, pairing: true)
  precondition(seeded == 204 && !warning)
  let (stale, _, _) = try await mac.request(1, upload: saved, pairing: true)
  precondition(stale == 409)
  let (unchanged, _, _) = try await mac.request(2)
  precondition(unchanged == 304)
  let (code, bytes, _) = try await mac.request(0)
  let restored = try JSONDecoder().decode(Vault.self, from: bytes).open(key)
  precondition(code == 200 && restored.rows.count == 3)
  var edited = restored
  edited.rows[0].name = "Phone edit"
  let (uploaded, _, _) = try await mac.request(2, upload: edited)
  precondition(uploaded == 204)
  do {
    _ = try await Mac(origin, Data(repeating: 0, count: 32)).preview()
    fatalError("Incorrect pairing key accepted")
  } catch Mac.PairingError.rejected {}
  print("Native HTTP sync checks passed")
}

// Account statement and PDF export checks
do {
  var stmtLedger = Ledger()
  let bank = Account(id: "bank", name: "HDFC (Main)", opening: 100_000, kind: "Bank")
  stmtLedger.accounts.append(bank)
  precondition(stmtLedger.accountStatement(for: "missing") == nil)
  precondition(stmtLedger.accountStatementPDF(for: "missing") == nil)
  let emptyPDF = stmtLedger.accountStatementPDF(for: "bank", exported: "2027-01-02")!
  let emptyStr = String(decoding: emptyPDF, as: UTF8.self)
  precondition(emptyStr.hasPrefix("%PDF-1.4\n"))
  precondition(emptyStr.hasSuffix("%%EOF\n"))
  precondition(emptyStr.contains("HDFC \\(Main\\)"))
  precondition(emptyStr.contains("Page 1 of 1"))

  for i in 1...30 {
    let isTransfer = i % 3 == 0
    stmtLedger.rows.append(
      Entry(
        id: String(format: "r%02d", i),
        name: "Item #\(i) (₹\(i)) \\ test",
        amount: i * 1000,
        type: isTransfer ? .transfer : .expense,
        account: "bank",
        to: isTransfer ? stmtLedger.accounts[0].id : nil,
        cat: isTransfer ? "Transfer" : "Food & dining",
        date: String(format: "2026-12-%02d", (i % 28) + 1)
      )
    )
  }
  let stmt = stmtLedger.accountStatement(for: "bank")!
  precondition(stmt.opening == 100_000 && stmt.entries.count == 30)
  let multiPDF = stmtLedger.accountStatementPDF(for: "bank", exported: "2027-01-02")!
  let multiStr = String(decoding: multiPDF, as: UTF8.self)
  precondition(multiStr.contains("/Count 2"))
  precondition(multiStr.contains("Page 1 of 2"))
  precondition(multiStr.contains("Page 2 of 2"))
  precondition(multiStr.contains("To Cash"))
  precondition(multiStr.contains("Item #1 \\(Rs. 1\\) \\\\ test"))

  var emptyAccountsLedger = Ledger()
  emptyAccountsLedger.accounts = []
  precondition(emptyAccountsLedger.allAccountsLedgerPDF(exported: "2027-01-02") == nil)

  var allLedger = Ledger()
  allLedger.accounts.append(Account(id: "bank", name: "HDFC Bank", opening: 50_000, kind: "Bank"))
  allLedger.rows.append(contentsOf: [
    Entry(id: "1", name: "Salary", amount: 25_000, type: .income, account: "bank", cat: "Salary", date: "2026-12-01"),
    Entry(id: "2", name: "ATM withdrawal", amount: 10_000, type: .transfer, account: "bank", to: allLedger.accounts[0].id, cat: "Transfer", date: "2026-12-02")
  ])
  let allPDF = allLedger.allAccountsLedgerPDF(exported: "2027-01-02")!
  let allStr = String(decoding: allPDF, as: UTF8.self)
  precondition(allStr.hasPrefix("%PDF-1.4\n"))
  precondition(allStr.hasSuffix("%%EOF\n"))
  precondition(allStr.contains("ALL ACCOUNTS LEDGER"))
  precondition(allStr.contains("Consolidated account statements"))
  precondition(allStr.contains("/Count 3"))
  precondition(allStr.contains("Page 1 of 3"))
  precondition(allStr.contains("Page 2 of 3"))
  precondition(allStr.contains("Page 3 of 3"))
  precondition(allStr.contains("HDFC Bank"))
  precondition(allStr.contains("ATM withdrawal"))
  print("Account statement PDF checks passed")
}
