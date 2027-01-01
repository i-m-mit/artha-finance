import Foundation

enum Money {
  static func parse(_ text: String) -> Int? {
    let parts = text.trimmingCharacters(in: .whitespacesAndNewlines)
      .split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count <= 2, parts.joined().utf8.allSatisfy({ (48...57).contains($0) }),
      let whole = Int(parts[0]), whole <= 999_999_999_999
    else { return nil }
    let fraction = parts.count == 2 ? String(parts[1]) : ""
    guard fraction.count <= 2, let paise = Int((fraction + "00").prefix(2)) else { return nil }
    return whole * 100 + paise
  }

  static func format(_ amount: Int) -> String {
    (Decimal(amount) / 100).formatted(.currency(code: "INR").locale(Locale(identifier: "en_IN")))
  }
}

extension Date {
  var ledgerDay: String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    let parts = calendar.dateComponents([.year, .month, .day], from: self)
    return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
  }
}

struct Account: Codable, Identifiable {
  var id = UUID().uuidString
  var name: String
  var opening: Int
  var kind = "Cash"
  var creditLimit: Int?

  init(id: String = UUID().uuidString, name: String, opening: Int, kind: String = "Cash", creditLimit: Int? = nil) {
    self.id = id
    self.name = name
    self.opening = opening
    self.kind = kind
    self.creditLimit = creditLimit
  }

  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    id = try values.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
    name = try values.decode(String.self, forKey: .name)
    opening = try values.decode(Int.self, forKey: .opening)
    kind = try values.decodeIfPresent(String.self, forKey: .kind) ?? "Cash"
    creditLimit = try values.decodeIfPresent(Int.self, forKey: .creditLimit)
  }
}

enum Kind: String, Codable, CaseIterable {
  case expense = "Expense"
  case income = "Income"
  case transfer = "Transfer"

  var categories: [String] {
    switch self {
    case .expense:
      return [
        "Food & dining", "Shopping", "Transport", "Entertainment",
        "Bills & utilities", "Housing", "Groceries", "Health", "Travel", "Education", "Other",
      ]
    case .income: return ["Salary", "Freelance", "Investments", "Refunds", "Other income"]
    case .transfer: return ["Transfer"]
    }
  }
}

struct Entry: Codable, Identifiable {
  var id = UUID().uuidString
  var name: String
  var amount: Int
  var type: Kind
  var account: String
  var to: String?
  var cat: String
  var date: String
  var note: String?
  var tags: [String]?
  var receipt: String?
  var series: String?
  var labels: [String] {
    let inline = (note ?? "").matches(of: #/(?:^|\s)#([\p{L}\p{M}\p{N}_-]+)/#).map {
      String($0.1).lowercased()
    }
    return Array(Set((tags ?? []) + inline)).sorted()
  }
}

struct ActivityDay: Identifiable {
  let id: String
  var entries: [Entry] = []
  var net: Int {
    entries.reduce(0) { total, entry in
      switch entry.type {
      case .income: total + entry.amount
      case .expense: total - entry.amount
      case .transfer: total
      }
    }
  }

  // Results are already newest first, including insertion order within a day.
  static func grouped(_ results: [Entry]) -> [ActivityDay] {
    var days: [ActivityDay] = []
    for row in results {
      if days.last?.id != row.date { days.append(ActivityDay(id: row.date)) }
      days[days.count - 1].entries.append(row)
    }
    return days
  }
}

struct Ledger: Codable {
  var accounts = [Account(name: "Cash", opening: 0)]
  var rows: [Entry] = []
  var currency = "INR"
  var categories = ["Expense": Kind.expense.categories, "Income": Kind.income.categories]
  var budgets = [String: Int]()
  var yearly = [String: Int]()
  var schedules = [Schedule]()
  var tags = [String]()
  var views = [SavedView]()
  var loans = [Loan]()
  var bills = [Bill]()

  func balance(_ account: Account, through month: String) -> Int {
    rows.reduce(account.opening) { value, row in
      guard row.date.prefix(7) <= month else { return value }
      if row.to == account.id { return value + row.amount }
      guard row.account == account.id else { return value }
      return value + (row.type == .income ? row.amount : -row.amount)
    }
  }

  func entries(in month: String) -> [Entry] {
    rows.reversed().filter { $0.date.hasPrefix(month) }.sorted { $0.date > $1.date }
  }

  func total(_ kind: Kind, in month: String) -> Int {
    rows.filter { $0.date.hasPrefix(month) && $0.type == kind }.reduce(0) { $0 + $1.amount }
  }

  var templates: [Entry] { rows + schedules.map(\.entry) }
  var allTags: [String] { Set(tags + templates.flatMap(\.labels)).sorted() }
  func name(_ id: String?) -> String { accounts.first { $0.id == id }?.name ?? "" }
  func choices(_ k: Kind) -> [String] {
    k == .transfer ? ["Transfer"] : categories[k.rawValue] ?? []
  }
  func spent(_ cat: String, _ period: String) -> Int {
    rows.filter { $0.type == .expense && $0.cat == cat && $0.date.hasPrefix(period) }.reduce(0) {
      $0 + $1.amount
    }
  }
  func results(_ f: Filters, _ month: String) -> [Entry] {
    rows.reversed().filter { r in
      guard f.all || r.date.hasPrefix(month), f.type.isEmpty || f.type == r.type.rawValue,
        f.cat.isEmpty || f.cat == r.cat, f.tag.isEmpty || r.labels.contains(f.tag),
        f.account.isEmpty || f.account == r.account || f.account == r.to
      else { return false }
      let fields =
        [r.name, r.cat, r.note ?? "", name(r.account), name(r.to)] + r.labels.map { "#" + $0 }
      return f.q.isEmpty || fields.joined(separator: " ").localizedCaseInsensitiveContains(f.q)
    }.sorted { $0.date > $1.date }
  }
  func csv(_ list: [Entry]) -> String {
    func quote(_ s: String) -> String {
      let prefix = s.clean.first.map { "=+-@".contains($0) } == true ? "'" : ""
      return "\"" + prefix + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    let lines = list.map { r -> String in
      let fields = [
        r.date, r.name, r.type.rawValue, r.cat, name(r.account), name(r.to), Money.input(r.amount),
        currency, r.note ?? "", r.labels.map { "#" + $0 }.joined(separator: " "),
      ]
      return fields.map(quote).joined(separator: ",")
    }
    return (["Date,Name,Type,Category,Account,To,Amount,Currency,Note,Hashtags"] + lines).joined(
      separator: "\r\n")
  }
  mutating func rename(_ kind: Kind?, _ from: String, _ to: String) {
    func change(_ r: inout Entry) {
      if kind != nil {
        if r.cat == from { r.cat = to }
      } else {
        r.tags = r.tags?.compactMap { $0 == from ? (to.isEmpty ? nil : to) : $0 }
        r.note = r.note?.replacing(#/(^|\s)#([\p{L}\p{M}\p{N}_-]+)/#) { m in
          m.2.lowercased() == from
            ? String(m.1) + (to.isEmpty ? String(m.2) : "#" + to) : String(m.0)
        }
      }
    }
    if let k = kind?.rawValue {
      categories[k]?.removeAll { $0 == from }
      if !to.isEmpty { categories[k]?.append(to) }
      if let n = budgets.removeValue(forKey: from), !to.isEmpty { budgets[to] = n }
      if let n = yearly.removeValue(forKey: from), !to.isEmpty { yearly[to] = n }
    } else {
      tags.removeAll { $0 == from }
      if !to.isEmpty { tags.append(to) }
    }
    guard !from.isEmpty else { return }
    for i in rows.indices { change(&rows[i]) }
    for i in schedules.indices { change(&schedules[i].entry) }
    for i in views.indices {
      if kind == nil && views[i].filters.tag == from { views[i].filters.tag = to }
      if kind != nil && views[i].filters.cat == from { views[i].filters.cat = to }
    }
  }
  mutating func post(through day: String) {
    var ids = Set(rows.map(\.id))
    var active = [Schedule]()
    for var s in schedules {
      while !s.paused && !s.next.isEmpty && s.next <= day && (s.end.isEmpty || s.next <= s.end) {
        var r = s.entry
        r.id = s.id + ":" + s.next
        r.series = s.id
        r.date = s.next
        if ids.insert(r.id).inserted { rows.append(r) }
        let next = advance(s.next, s.frequency, s.anchor)
        if s.subscription != nil {
          s.subscription?.trial = false
          if !s.end.isEmpty && next > s.end {
            s.cancelSubscription(on: s.next)
            break
          }
        }
        s.next = next
      }
      if !s.next.isEmpty && (s.end.isEmpty || s.next <= s.end) { active.append(s) }
    }
    schedules = active
  }
  func validate() throws {
    func valid(_ s: String) -> Bool { !s.clean.isEmpty && s.utf16.count <= 250 }
    func tag(_ t: String) -> Bool { valid(t) && parseTags(t) == [t] }
    func unique<T: Identifiable>(_ list: [T]) -> Bool where T.ID == String {
      list.allSatisfy { valid($0.id) } && Set(list.map(\.id)).count == list.count
    }
    let ids = Set(accounts.map(\.id))
    let cats = choices(.expense) + choices(.income)
    let maxValue = 9_007_199_254_740_991
    func positive(_ n: Int) -> Bool { n > 0 && n <= maxValue }
    let invalid = CocoaError(.fileReadCorruptFile)
    guard currencies.contains(currency), !ids.isEmpty, unique(accounts), unique(rows),
      unique(schedules), unique(views), unique(loans), unique(bills),
      accounts.allSatisfy({ valid($0.name) && accountKinds.contains($0.kind)
        && ($0.creditLimit == nil || $0.creditLimit! > 0) }),
      !choices(.income).isEmpty, !choices(.expense).isEmpty, Set(cats).count == cats.count,
      cats.allSatisfy({ valid($0) && !reserved.contains($0) }),
      [budgets, yearly].allSatisfy({
        $0.allSatisfy { choices(.expense).contains($0.key) && positive($0.value) }
      }),
      tags.allSatisfy(tag), views.allSatisfy({ valid($0.name) })
    else { throw invalid }
    var room = maxValue
    for a in accounts {
      guard a.opening.magnitude <= UInt(room) else { throw invalid }
      room -= abs(a.opening)
    }
    for r in templates {
      guard valid(r.name), positive(r.amount), ids.contains(r.account), dayDate(r.date) != nil,
        choices(r.type).contains(r.cat), (r.tags ?? []).allSatisfy(tag),
        r.type == .transfer
          ? (r.to.map { ids.contains($0) && $0 != r.account } == true) : r.to == nil
      else { throw invalid }
      if let photo = r.receipt {
        guard photo.hasPrefix(photoPrefix),
          Data(base64Encoded: String(photo.dropFirst(photoPrefix.count))) != nil
        else { throw invalid }
      }
      guard r.amount <= room else { throw invalid }
      room -= r.amount
    }
    for s in schedules {
      guard frequencies.contains(s.frequency), (1...31).contains(s.anchor), dayDate(s.next) != nil,
        s.end.isEmpty || dayDate(s.end) != nil
      else { throw invalid }
      if let sub = s.subscription {
        guard s.entry.type == .expense, Subscription.cycles[s.frequency] != nil,
          s.end.isEmpty || s.next <= s.end,
          sub.cancelledOn.map({ s.paused && dayDate($0) != nil }) ?? true,
          sub.prices.last?.amount == s.entry.amount, sub.prices.last?.frequency == s.frequency,
          sub.prices.allSatisfy({
            positive($0.amount) && dayDate($0.date) != nil && Subscription.cycles[$0.frequency] != nil
          })
        else { throw invalid }
      }
    }
    for b in bills {
      guard valid(b.name), positive(b.amount), dayDate(b.date) != nil,
        ["Monthly", "Once"].contains(b.frequency), (1...31).contains(b.anchor)
      else { throw invalid }
    }
    for l in loans {
      guard valid(l.name), positive(l.amount), ["Lent", "Borrowed"].contains(l.kind),
        l.date.isEmpty || dayDate(l.date) != nil
      else { throw invalid }
      var left = l.amount
      for p in l.payments {
        guard positive(p.amount), p.amount <= left, dayDate(p.date) != nil else { throw invalid }
        left -= p.amount
      }
    }
  }
  // Supply missing fields from older native ledgers and sparse browser records.
  static func read(_ data: Data, legacy: Bool = false) throws -> Ledger {
    typealias Object = [String: Any]
    guard var obj = try JSONSerialization.jsonObject(with: data) as? Object,
      var accounts = obj["accounts"] as? [Object], obj["rows"] != nil
    else { throw CocoaError(.fileReadCorruptFile) }
    if legacy && obj["currency"] == nil {
      obj["currency"] = "INR"
      obj["budgets"] = Object()
      for i in accounts.indices {
        accounts[i]["kind"] = accounts[i]["name"] as? String == "Cash" ? "Cash" : "Bank"
      }
      obj["accounts"] = accounts
    }
    let defaults = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Ledger())) as! Object
    for k in ["categories", "yearly", "schedules", "tags", "views", "loans", "bills"]
    where obj[k] == nil { obj[k] = defaults[k] }
    if var list = obj["schedules"] as? [Object] {
      for i in list.indices {
        if var e = list[i]["entry"] as? Object {
          e["id"] = list[i]["id"]
          list[i]["entry"] = e
        }
        if list[i]["paused"] == nil { list[i]["paused"] = false }
        if list[i]["end"] == nil { list[i]["end"] = "" }
      }
      obj["schedules"] = list
    }
    if var loans = obj["loans"] as? [Object] {
      for i in loans.indices where loans[i]["date"] == nil { loans[i]["date"] = "" }
      obj["loans"] = loans
    }
    if var list = obj["views"] as? [Object] {
      let empty = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Filters())) as! Object
      for i in list.indices {
        if let f = list[i]["filters"] as? Object {
          list[i]["filters"] = empty.merging(f) { _, v in v }
        }
      }
      obj["views"] = list
    }
    let db = try JSONDecoder().decode(
      Ledger.self, from: JSONSerialization.data(withJSONObject: obj))
    try db.validate()
    return db
  }
}
let currencies = ["INR", "USD", "EUR", "GBP", "CAD", "AUD"]
let accountKinds = ["Bank", "Cash", "Credit card", "Investment", "Other"]
let frequencies = ["Once", "Daily", "Weekly", "Every two weeks", "Monthly", "Quarterly", "Yearly"]
let reserved = [
  "Transfer", "__proto__", "constructor", "toString", "toLocaleString", "valueOf", "hasOwnProperty",
  "propertyIsEnumerable", "isPrototypeOf", "__defineGetter__", "__defineSetter__",
  "__lookupGetter__", "__lookupSetter__",
]
let photoPrefix = "data:image/jpeg;base64,"
extension String { var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) } }
extension Money {
  static func input(_ n: Int) -> String {
    (n < 0 ? "-" : "") + String(abs(n) / 100) + String(format: ".%02d", abs(n) % 100)
  }
  static func signed(_ s: String) -> Int? {
    s.hasPrefix("-") ? parse(String(s.dropFirst())).map { -$0 } : parse(s)
  }
}
func parseTags(_ s: String) -> [String]? {
  let parts = s.precomposedStringWithCanonicalMapping.lowercased().split {
    $0.isWhitespace || $0 == "#" || $0 == ","
  }.map(String.init)
  guard parts.allSatisfy({ $0.wholeMatch(of: #/[\p{L}\p{M}\p{N}_-]+/#) != nil }) else { return nil }
  return Set(parts).sorted()
}
func dayDate(_ s: String) -> Date? {
  let p = s.split(separator: "-")
  guard p.count == 3, s.utf8.count == 10, let y = Int(p[0]), (1900...9999).contains(y),
    let m = Int(p[1]), (1...12).contains(m), let d = Int(p[2]), (1...31).contains(d),
    let date = Calendar(identifier: .gregorian).date(
      from: DateComponents(year: y, month: m, day: d, hour: 12)), date.ledgerDay == s
  else { return nil }
  return date
}
func advance(_ s: String, _ frequency: String, _ anchor: Int) -> String {
  guard let date = dayDate(s), frequency != "Once" else { return "" }
  let cal = Calendar(identifier: .gregorian)
  if let days = ["Daily": 1, "Weekly": 7, "Every two weeks": 14][frequency] {
    return cal.date(byAdding: .day, value: days, to: date)?.ledgerDay ?? ""
  }
  let months = ["Monthly": 1, "Quarterly": 3, "Yearly": 12][frequency] ?? 1
  guard let next = cal.date(byAdding: .month, value: months, to: date),
    let days = cal.range(of: .day, in: .month, for: next)
  else { return "" }
  return next.ledgerDay.prefix(8) + String(format: "%02d", min(anchor, days.count))
}
struct Filters: Codable, Equatable {
  var q = "", cat = "", type = "", account = "", tag = "", all = false
}
struct SavedView: Codable, Identifiable {
  var id = UUID().uuidString
  var name: String, filters: Filters
}
struct Subscription: Codable {
  static let cycles = [
    "Daily": 365, "Weekly": 52, "Every two weeks": 26, "Monthly": 12, "Quarterly": 4, "Yearly": 1,
  ]
  struct Price: Codable {
    var date: String, amount: Int, frequency: String
  }
  var trial = false
  var cancelledOn: String?
  var prices: [Price] = []

  mutating func record(_ amount: Int, frequency: String, on day: String) {
    if prices.last?.amount != amount || prices.last?.frequency != frequency {
      prices.append(Price(date: day, amount: amount, frequency: frequency))
    }
  }
}

extension Ledger {
  var activeSubscriptions: [Schedule] {
    schedules.filter { $0.subscription != nil && !$0.paused }.sorted { $0.next < $1.next }
  }
  var annualSubscriptionCost: Decimal {
    activeSubscriptions.reduce(Decimal.zero) {
      $0 + Decimal($1.entry.amount) * Decimal(Subscription.cycles[$1.frequency] ?? 0)
    }
  }
}

struct Schedule: Codable, Identifiable {
  var id = UUID().uuidString
  var entry: Entry, next: String, frequency: String, anchor: Int, end = "",
    paused = false
  var subscription: Subscription?

  mutating func cancelSubscription(on day: String) {
    paused = true
    subscription?.cancelledOn = day
  }
}
struct Payment: Codable { var amount: Int, date: String }
struct Loan: Codable, Identifiable {
  var id = UUID().uuidString
  var name: String, kind: String, amount: Int, date = "",
    payments = [Payment]()
  var left: Int { amount - payments.reduce(0) { $0 + $1.amount } }
}
struct Bill: Codable, Identifiable {
  var id = UUID().uuidString
  var name: String, amount: Int, date: String, anchor: Int,
    frequency: String
  enum CodingKeys: String, CodingKey {
    case id, name, amount, date, anchor
    case frequency = "repeat"
  }
}
struct Pair: Codable { var server: String, keyID: String, version: Int, dirty = false }
struct Snapshot: Codable {
  var ledger: Ledger
  var pair: Pair?
}
struct LedgerFile {
  let url: URL
  func snapshot() throws -> Snapshot {
    do {
      let data = try Data(contentsOf: url)
      if let state = try? JSONDecoder().decode(Snapshot.self, from: data) {
        try state.ledger.validate()
        return state
      }
      return Snapshot(ledger: try Ledger.read(data, legacy: true))
    } catch CocoaError.fileReadNoSuchFile { return Snapshot(ledger: Ledger()) }
  }
  func load() throws -> Ledger { try snapshot().ledger }
  func save(_ ledger: Ledger, pair: Pair? = nil) throws {
    try ledger.validate()
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    var options: Data.WritingOptions = .atomic
    #if os(iOS)
      options.insert(.completeFileProtection)
    #endif
    try JSONEncoder().encode(Snapshot(ledger: ledger, pair: pair)).write(to: url, options: options)
  }
}
