import Foundation

enum WidgetDestination: String, CaseIterable {
  case overview, expense, spending, inbox, voice, budget, renewals

  var url: URL { URL(string: "artha-finance://widget/" + rawValue)! }
  init?(url: URL) {
    guard let destination = Self.allCases.first(where: { $0.url.absoluteString == url.absoluteString })
    else { return nil }
    self = destination
  }
}

struct WidgetSnapshot: Codable, Equatable {
  struct Renewal: Codable, Equatable {
    let name: String
    let day: String
    let amount: Int
    let trial: Bool
  }
  // All amounts use ledger minor units. No accounts, transaction rows or receipts.
  struct Totals: Codable, Equatable {
    let currency: String
    let balance: Int
    let income: Int
    let expenses: Int
    let daily: [Int]
    let budget: Decimal
    let spent: Int
    let renewals: [Renewal]
  }
  let day: String
  let demo: Bool
  let totals: Totals? // Absent when masked or protected by app lock.

  static func dayKey(_ date: Date) -> String {
    let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
  }

  func week(on date: Date) -> [Int] {
    guard let totals else { return [] }
    let calendar = Calendar(identifier: .gregorian)
    for offset in 0..<7 {
      if let previous = calendar.date(byAdding: .day, value: -offset, to: date),
        Self.dayKey(previous) == day {
        return Array(totals.daily.dropFirst(offset)) + Array(repeating: 0, count: offset)
      }
    }
    return Array(repeating: 0, count: 7)
  }

  func upcoming(on date: Date) -> [Renewal] {
    let calendar = Calendar(identifier: .gregorian)
    let horizon = Self.dayKey(calendar.date(byAdding: .day, value: 7, to: date)!)
    return totals?.renewals.filter { $0.day <= horizon } ?? []
  }
}
