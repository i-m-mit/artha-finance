import Foundation

extension Ledger {
  func widgetSnapshot(on date: Date, demo: Bool, hidden: Bool) -> WidgetSnapshot {
    let today = date.ledgerDay
    if hidden { return WidgetSnapshot(day: today, demo: demo, totals: nil) }
    let month = String(today.prefix(7))
    let calendar = Calendar(identifier: .gregorian)
    let days = (-6...0).map { calendar.date(byAdding: .day, value: $0, to: date)!.ledgerDay }
    var daily = Dictionary(uniqueKeysWithValues: days.map { ($0, 0) })
    var spent = 0
    for row in rows where row.type == .expense {
      if daily[row.date] != nil { daily[row.date, default: 0] += row.amount }
      if row.date.hasPrefix(month), budgets[row.cat] != nil { spent += row.amount }
    }
    let renewals = activeSubscriptions.prefix(3).map {
      WidgetSnapshot.Renewal(name: String($0.entry.name.prefix(50)), day: $0.next,
        amount: $0.entry.amount, trial: $0.subscription?.trial == true)
    }
    return WidgetSnapshot(day: today, demo: demo, totals: .init(
      currency: currency, balance: accounts.reduce(0) { $0 + balance($1, through: month) },
      income: total(.income, in: month), expenses: total(.expense, in: month),
      daily: days.map { daily[$0] ?? 0 },
      budget: budgets.values.reduce(Decimal.zero) { $0 + Decimal($1) },
      spent: spent, renewals: renewals))
  }
}
