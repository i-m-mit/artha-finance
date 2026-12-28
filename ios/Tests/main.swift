import Foundation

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
try Data("broken".utf8).write(to: file.url)
do {
  _ = try file.load()
  fatalError("Ignored corrupt file")
} catch {}
print("Ledger checks passed")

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
