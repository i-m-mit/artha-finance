import SwiftUI
import WidgetKit

struct WidgetFace: View {
  let face: Face
  let entry: WidgetEntry
  @Environment(\.colorScheme) private var scheme
  @Environment(\.widgetRenderingMode) private var rendering
  private var accent: Color {
    scheme == .dark ? Color(red: 0.71, green: 0.65, blue: 1) : Color(red: 0.31, green: 0.25, blue: 0.81)
  }
  private var today: String { WidgetSnapshot.dayKey(entry.date) }
  private var badge: String { entry.count.map { $0 > 99 ? "99+" : String($0) } ?? "–" }

  var body: some View {
    switch face {
    case .expense, .voice:
      ZStack {
        AccessoryWidgetBackground()
        Image(systemName: face == .expense ? "plus.circle" : "mic.fill").font(.title2)
      }
      .accessibilityLabel(face.title)
      .widgetURL(face == .expense ? WidgetDestination.expense.url : WidgetDestination.voice.url)
      .containerBackground(for: .widget) { Color.clear }
    case .inbox:
      VStack(alignment: .leading) {
        Label("Payment Inbox", systemImage: "tray").font(.headline).widgetAccentable()
        Text(entry.count.map { $0 == 0 ? "All caught up" : "\($0) to review" } ?? "Open to review")
          .font(.caption)
      }
      .widgetURL(WidgetDestination.inbox.url)
      .containerBackground(for: .widget) { Color.clear }
    case .quick:
      VStack(alignment: .leading, spacing: 7) {
        Text("Quick entry").font(.subheadline.bold())
        Link(destination: WidgetDestination.expense.url) {
          Label("Expense", systemImage: "plus")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(scheme == .dark ? Color.black : Color.white)
            .background(accent, in: RoundedRectangle(cornerRadius: 14))
        }
        Link(destination: WidgetDestination.inbox.url) {
          HStack(spacing: 4) {
            Text("Payment Inbox")
            Text(badge).font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 2)
              .background(accent.opacity(0.17), in: Capsule())
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .foregroundStyle(accent).background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
        }
      }
      .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
      .containerBackground(.background, for: .widget)
    default:
      financial
        .privacySensitive()
        .buttonStyle(.plain)
        .lineLimit(1).minimumScaleFactor(0.65)
        .widgetURL((face == .plan ? WidgetDestination.budget : face == .spending ? .spending : .overview).url)
        .containerBackground(for: .widget) {
          if face == .balance { BalanceArt() } else { Color(uiColor: .systemBackground) }
        }
    }
  }

  @ViewBuilder private var financial: some View {
    if let snapshot = entry.snapshot {
      if let totals = snapshot.totals {
        if face == .spending {
          spending(snapshot)
        } else if snapshot.day.prefix(7) != today.prefix(7) {
          message("Open Artha to refresh", icon: "arrow.clockwise")
        } else if face == .balance {
          balance(totals)
        } else {
          plan(snapshot, totals)
        }
      } else if face == .balance {
        balance(nil)
      } else {
        message("Amounts hidden", icon: "eye.slash")
      }
    } else {
      message("Open Artha to refresh", icon: "lock")
    }
  }

  private func message(_ text: String, icon: String) -> some View {
    VStack(spacing: 8) {
      Image(systemName: icon).font(.title2)
      Text(face.title).font(.headline)
      Text(text).font(.caption).lineLimit(2).multilineTextAlignment(.center)
    }.foregroundStyle(face == .balance && rendering == .fullColor ? Color.white : .primary)
  }

  private func money(_ units: Decimal) -> String {
    let code = entry.snapshot?.totals?.currency ?? "INR"
    return (units / 100).formatted(.currency(code: code)
      .locale(Locale(identifier: code == "INR" ? "en_IN" : "en_US"))
      .precision(.fractionLength(0...2)))
  }
  private func money(_ units: Int) -> String { money(Decimal(units)) }

  private func balance(_ values: WidgetSnapshot.Totals?) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      HStack {
        Label(entry.snapshot?.demo == true ? "Demo balance" : "Total balance", systemImage: "wallet.bifold")
          .font(.subheadline.bold())
        Spacer()
        Link(destination: WidgetDestination.expense.url) {
          Image(systemName: "plus").font(.headline).frame(width: 34, height: 34)
            .background(.white.opacity(0.19), in: Circle())
        }.accessibilityLabel("Add expense")
      }
      Text(values.map { money($0.balance) } ?? "••••").font(.system(size: 36, weight: .bold, design: .rounded))
      Spacer(minLength: 2)
      HStack(spacing: 30) {
        flow("Income", "arrow.down.left", values?.income)
        flow("Spent", "arrow.up.right", values?.expenses)
      }
    }.foregroundStyle(rendering == .fullColor ? Color.white : .primary)
  }

  private func flow(_ label: String, _ icon: String, _ amount: Int?) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Label(label + " · " + entry.date.formatted(.dateTime.month(.abbreviated)), systemImage: icon)
        .font(.caption).opacity(0.9)
      Text(amount.map(money) ?? "••••").font(.headline)
    }
  }

  private func spending(_ snapshot: WidgetSnapshot) -> some View {
    let week = snapshot.week(on: entry.date)
    let peak = max(1, week.max() ?? 0)
    return VStack(alignment: .leading, spacing: 5) {
      Label("Spent today", systemImage: "bag").font(.subheadline.bold()).foregroundStyle(accent)
      Text(money(week.last ?? 0)).font(.system(size: 26, weight: .bold, design: .rounded))
      GeometryReader { box in
        HStack(alignment: .bottom, spacing: 5) {
          ForEach(week.indices, id: \.self) { i in
            RoundedRectangle(cornerRadius: 3)
              .fill(accent.opacity(i == week.count - 1 ? 1 : 0.3))
              .frame(height: max(2, box.size.height * CGFloat(week[i]) / CGFloat(peak)))
          }
        }.frame(maxHeight: .infinity, alignment: .bottom)
      }.accessibilityHidden(true)
      Text(snapshot.demo ? "Demo · Last 7 days" : "Last 7 days").font(.caption).foregroundStyle(.secondary)
    }
  }

  private func plan(_ snapshot: WidgetSnapshot, _ values: WidgetSnapshot.Totals) -> some View {
    let left = values.budget - Decimal(values.spent)
    let ratio = values.budget > 0 ? Double(values.spent) / NSDecimalNumber(decimal: values.budget).doubleValue : 0
    let upcoming = snapshot.upcoming(on: entry.date)
    return VStack(alignment: .leading, spacing: 8) {
      Link(destination: WidgetDestination.budget.url) {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Image(systemName: "target").foregroundStyle(accent)
            Text(snapshot.demo ? "Demo budget" : "Monthly budget")
            Spacer()
            Text(entry.date, format: .dateTime.month(.wide)).font(.caption).foregroundStyle(.secondary)
          }.font(.headline)
          if values.budget > 0 {
            HStack {
              VStack(alignment: .leading, spacing: 5) {
                Text(left < 0 ? "Over budget" : "Left to spend").foregroundStyle(.secondary)
                Text(money(abs(left))).font(.title.bold())
                Text(money(values.spent) + " of " + money(values.budget)).font(.caption).foregroundStyle(.secondary)
              }
              Spacer()
              ZStack {
                Circle().stroke(accent.opacity(0.12), lineWidth: 9)
                Circle().trim(from: 0, to: min(1, ratio))
                  .stroke(left < 0 ? Color.red : accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                  .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                  Text(ratio.formatted(.percent.precision(.fractionLength(0)))).font(.title3.bold())
                  Text("used").font(.caption).foregroundStyle(.secondary)
                }.padding(7)
              }.frame(width: 84, height: 84).padding(5)
            }
          } else {
            Label("Set a monthly budget", systemImage: "plus.circle").foregroundStyle(accent)
          }
        }
      }
      Divider()
      Link(destination: WidgetDestination.renewals.url) {
        VStack(alignment: .leading, spacing: 9) {
          HStack {
            Text("Upcoming renewals").font(.headline)
            Spacer()
            Text("Next 7 days").font(.caption).foregroundStyle(.secondary)
          }
          if upcoming.isEmpty {
            Text("No renewals due").font(.subheadline).foregroundStyle(.secondary)
          }
          ForEach(upcoming.indices, id: \.self) { i in
            let item = upcoming[i]
            HStack {
              Image(systemName: renewalIcon(item))
                .foregroundStyle(accent).frame(width: 34, height: 34)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
              VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.subheadline.weight(.semibold))
                Text(renewalLabel(item)).font(.caption)
                  .foregroundStyle(item.trial ? (scheme == .dark ? Color.orange : Color.brown) : Color.secondary)
              }
              Spacer()
              Text(money(item.amount)).font(.subheadline.bold()).layoutPriority(1)
            }
          }
        }
      }
      Spacer(minLength: 0)
    }
  }

  private func renewalIcon(_ item: WidgetSnapshot.Renewal) -> String {
    let name = item.name.lowercased()
    if name.contains("cloud") || name.contains("storage") { return "cloud" }
    if name.contains("music") || name.contains("spotify") { return "music.note" }
    if name.contains("netflix") || name.contains("video") { return "film" }
    return item.trial ? "clock" : "arrow.triangle.2.circlepath"
  }

  private func renewalLabel(_ item: WidgetSnapshot.Renewal) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    let label = formatter.date(from: item.day)?.formatted(.dateTime.day().month(.abbreviated)) ?? item.day
    let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: entry.date)!
    let nextDay = item.day == WidgetSnapshot.dayKey(tomorrow)
    let status = item.day <= today ? "Due" : item.trial ? "Trial ends" : nextDay ? "Tomorrow" : "Renews"
    return status + " · " + label
  }
}
