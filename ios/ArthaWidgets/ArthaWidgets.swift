import SwiftUI
import WidgetKit

@main
struct ArthaWidgets: WidgetBundle {
  var body: some Widget {
    BalanceWidget()
    SpendingWidget()
    QuickWidget()
    PlanWidget()
    ExpenseWidget()
    InboxWidget()
    VoiceWidget()
  }
}

enum Face: String {
  case balance, spending, quick, plan, expense, inbox, voice

  var family: WidgetFamily {
    switch self {
    case .balance: .systemMedium
    case .quick, .spending: .systemSmall
    case .plan: .systemLarge
    case .expense, .voice: .accessoryCircular
    case .inbox: .accessoryRectangular
    }
  }
  var title: String {
    switch self {
    case .balance: "Monthly balance"
    case .spending: "Spent today"
    case .quick: "Quick entry"
    case .plan: "Budget & renewals"
    case .expense: "Add expense"
    case .inbox: "Payment Inbox"
    case .voice: "Voice entry"
    }
  }
  var detail: String {
    switch self {
    case .balance: "See your total balance, monthly income and expenses."
    case .spending: "Compare today’s spending with the last six days."
    case .quick: "Add an expense or review shared payments."
    case .plan: "See your monthly budget and the next three renewals or trials."
    case .expense: "Open a new expense in Artha."
    case .inbox: "Check how many shared payments need review."
    case .voice: "Open Artha for voice entry."
    }
  }
}

struct WidgetEntry: TimelineEntry {
  let date: Date
  let snapshot: WidgetSnapshot?
  let count: Int?

  static var example: Self {
    let date = Date()
    func day(_ offset: Int) -> String {
      WidgetSnapshot.dayKey(Calendar.current.date(byAdding: .day, value: offset, to: date)!)
    }
    return WidgetEntry(date: date, snapshot: WidgetSnapshot(day: day(0), demo: false,
      totals: .init(currency: "INR", balance: 12_485_000, income: 8_500_000, expenses: 4_265_000,
        daily: [70000, 110000, 36000, 162000, 72000, 45000, 125000],
        budget: 5_000_000, spent: 3_600_000, renewals: [
          .init(name: "Netflix", day: day(1), amount: 64900, trial: false),
          .init(name: "Spotify", day: day(4), amount: 11900, trial: true),
          .init(name: "iCloud+", day: day(6), amount: 21900, trial: false),
        ])), count: 2)
  }
}

private struct Provider: TimelineProvider {
  let face: Face

  func placeholder(in context: Context) -> WidgetEntry { .example }
  func getSnapshot(in context: Context, completion: @escaping (WidgetEntry) -> Void) {
    completion(context.isPreview ? .example : current())
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetEntry>) -> Void) {
    let entry = current()
    let calendar = Calendar(identifier: .gregorian)
    let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: entry.date))!
    let retry = entry.snapshot == nil && [.balance, .spending, .plan].contains(face)
    let refresh = retry ? min(midnight, entry.date.addingTimeInterval(1800)) : midnight
    completion(Timeline(entries: [entry], policy: .after(refresh)))
  }
  private func current() -> WidgetEntry {
    switch face {
    case .balance, .spending, .plan:
      WidgetEntry(date: Date(), snapshot: WidgetCache.summary.read(WidgetSnapshot.self), count: nil)
    case .inbox, .quick:
      WidgetEntry(date: Date(), snapshot: nil, count: WidgetCache.inbox.read(Int.self))
    case .voice, .expense:
      WidgetEntry(date: Date(), snapshot: nil, count: nil)
    }
  }
}

private struct BalanceWidget: ArthaWidget { let face = Face.balance }
private struct SpendingWidget: ArthaWidget { let face = Face.spending }
private struct QuickWidget: ArthaWidget { let face = Face.quick }
private struct PlanWidget: ArthaWidget { let face = Face.plan }
private struct ExpenseWidget: ArthaWidget { let face = Face.expense }
private struct InboxWidget: ArthaWidget { let face = Face.inbox }
private struct VoiceWidget: ArthaWidget { let face = Face.voice }

private protocol ArthaWidget: Widget { var face: Face { get } }
extension ArthaWidget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "Artha." + face.rawValue, provider: Provider(face: face)) { entry in
      WidgetFace(face: face, entry: entry)
    }
    .configurationDisplayName(face.title)
    .description(face.detail)
    .supportedFamilies([face.family])
  }
}
