import Charts
import SwiftUI
import UniformTypeIdentifiers

struct Export: FileDocument {
  static var readableContentTypes: [UTType] { [.json, .commaSeparatedText, .pdf] }
  let data: Data
  init(_ data: Data) { self.data = data }
  init(configuration: ReadConfiguration) throws {
    data = configuration.file.regularFileContents ?? Data()
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}
struct AccountLedgerView: View {
  @EnvironmentObject var s: Store
  let accountID: String
  @State private var exportPDF = false

  var body: some View {
    let db = s.db
    let statement = db.accountStatement(for: accountID)
    List {
      if let statement {
        Section {
          HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
              Text(statement.account.kind)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .textCase(.uppercase)
              Text(statement.account.name)
                .font(.title2.bold())
              Text("Opening balance \(s.money(statement.opening))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
              Text("Current balance")
                .font(.caption)
                .foregroundStyle(.secondary)
              Text(s.money(statement.closing))
                .font(.title3.bold())
                .monospacedDigit()
                .foregroundStyle(statement.closing < 0 ? Palette.expense : .primary)
            }
          }
          .padding(.vertical, 4)
        }
        Section("Statement") {
          HStack {
            VStack(alignment: .leading, spacing: 2) {
              Text("Opening balance").fontWeight(.medium)
              Text("Before recorded transactions").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(s.money(statement.opening))
              .fontWeight(.semibold)
              .monospacedDigit()
          }
          if statement.entries.isEmpty {
            Text("No transactions have been recorded for this account.")
              .foregroundStyle(.secondary)
          } else {
            ForEach(statement.entries) { entry in
              let r = entry.row
              let other = db.name(entry.counterpartID)
              let dir = other.isEmpty ? "" : " · " + (entry.incoming ? "From " : "To ") + other
              let cat = r.cat != "Transfer" ? " · " + r.cat : ""
              Button {
                s.show(.entry(r, nil, false))
              } label: {
                HStack(alignment: .top, spacing: 12) {
                  VStack(alignment: .leading, spacing: 3) {
                    Text(r.name).fontWeight(.medium).foregroundStyle(.primary)
                    Text("\(r.type.rawValue)\(dir)\(cat)")
                      .font(.caption)
                      .foregroundStyle(.secondary)
                    if let d = dayDate(r.date) {
                      Text(d, format: .dateTime.day().month(.abbreviated).year())
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    } else {
                      Text(r.date).font(.caption2).foregroundStyle(.tertiary)
                    }
                  }
                  Spacer()
                  VStack(alignment: .trailing, spacing: 3) {
                    if entry.debit > 0 {
                      Text("−" + s.money(entry.debit))
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.expense)
                    } else if entry.credit > 0 {
                      Text("+" + s.money(entry.credit))
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Palette.income)
                    }
                    Text("Bal \(s.money(entry.balance))")
                      .font(.caption.weight(.medium))
                      .monospacedDigit()
                      .foregroundStyle(entry.balance < 0 ? Palette.expense : .secondary)
                  }
                }
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
            }
          }
        }
      } else {
        Text("Account not found.").foregroundStyle(.secondary)
      }
    }
    .listSectionSpacing(12)
    .navigationTitle("Ledger")
    .scrollContentBackground(.hidden)
    .background(Palette.canvas)
    .toolbar {
      if statement != nil {
        ToolbarItem(placement: .topBarTrailing) {
          Button("Download PDF", systemImage: "arrow.down.doc") {
            exportPDF = true
          }
        }
      }
      ToolbarItem(placement: .topBarTrailing) {
        Button("Add transaction", systemImage: "plus.circle.fill") {
          s.show(.entry(nil, nil, false, filters: Filters(account: accountID, all: true)))
        }
      }
    }
    .fileExporter(
      isPresented: $exportPDF,
      document: exportPDF ? (db.accountStatementPDF(for: accountID).map(Export.init)) : nil,
      contentType: .pdf,
      defaultFilename: "Artha \(statement?.account.name ?? "account") ledger \(Date().ledgerDay)"
    ) {
      if case .failure = $0 { s.error = "PDF export failed." }
    }
  }
}

struct ActivityDetail: View {
  @EnvironmentObject var s: Store
  @State var filter: Filters

  var body: some View {
    Activity(filter: $filter)
      .navigationTitle(Page.transactions.rawValue)
      .scrollContentBackground(.hidden).background(Palette.canvas)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button("Add transaction", systemImage: "plus.circle.fill") {
            s.show(.entry(nil, nil, false, filters: filter))
          }
        }
      }
  }
}

struct Activity: View {
  @Binding var filter: Filters
  @EnvironmentObject var s: Store
  @State var filters = false
  @State var export = false
  var body: some View {
    let db = s.db
    let list = db.results(filter, s.key)
    List {
      if !filter.all { Section { MonthBar() } }
      DisclosureGroup("Filters & saved views", isExpanded: $filters) {
        Toggle("All dates", isOn: $filter.all)
        Options(title: "Type", value: $filter.type, choices: [""] + Kind.allCases.map(\.rawValue))
        Options(
          title: "Category", value: $filter.cat,
          choices: [""] + Kind.allCases.flatMap { db.choices($0) })
        Picker("Account", selection: $filter.account) {
          Text("All").tag("")
          ForEach(db.accounts) { Text($0.name).tag($0.id) }
        }
        Options(title: "Hashtag", value: $filter.tag, choices: [""] + db.allTags)
        Button("Save view") { s.show(.view(nil, filter)) }
        ForEach(db.views) { v in
          HStack {
            Button(v.name) {
              filter = v.filters
              filters = false
            }.buttonStyle(.borderless)
            Spacer()
            Button("Edit view", systemImage: "pencil") { s.show(.view(v, filter)) }.labelStyle(.iconOnly)
              .buttonStyle(.borderless)
          }
        }
      }
      if filter != Filters() {
        Button(
          "Clear · "
            + [
              filter.all ? "All dates" : "", filter.type, filter.cat,
              db.name(filter.account), filter.tag, filter.q,
            ].filter { !$0.isEmpty }.joined(separator: " · ")
        ) { filter = Filters() }
      }
      HStack {
        Text("\(list.count) transactions").foregroundStyle(.secondary)
        Spacer()
        Button("CSV", systemImage: "square.and.arrow.up") { export = true }
          .buttonStyle(.borderless)
      }.font(.subheadline)
      if list.isEmpty { Text("No matching transactions").foregroundStyle(.secondary) }
      ForEach(ActivityDay.grouped(list)) { day in
        Section {
          HStack {
            if let date = dayDate(day.id) {
              Text(date, format: filter.all
                ? .dateTime.day().month(.wide).year() : .dateTime.day().month(.wide))
            } else {
              Text(day.id)
            }
            Spacer()
            Text(s.money(day.net)).foregroundStyle(.secondary).monospacedDigit()
              .accessibilityLabel("Net \(s.money(day.net))")
              .accessibilityIdentifier("activityNet-\(day.id)")
          }.font(.headline).listRowSeparator(.hidden)
          ForEach(day.entries) { r in Row(r: r, showDate: false) }
        }
      }
    }.listSectionSpacing(12)
      .searchable(text: $filter.q, prompt: "Search or #hashtag")
      .fileExporter(
        isPresented: $export, document: export ? Export(Data(db.csv(list).utf8)) : nil,
        contentType: .commaSeparatedText, defaultFilename: "Artha transactions"
      ) { if case .failure = $0 { s.error = "CSV export failed." } }
  }
}
struct Limit: Identifiable {
  let cat: String, amount: Int, limit: Int
  var id: String { cat }
  var ratio: Double { Double(amount) / Double(limit) }
  var percent: String { String(Int(ratio * 100)) + "%" }
  var color: Color {
    ratio >= 1 ? Palette.expense : ratio >= 0.8 ? Palette.amber : Badge.category(cat).ink
  }
}
extension Ledger {
  func limits(_ key: String, _ annual: Bool) -> [Limit] {
    let period = annual ? String(key.prefix(4)) : key
    return (annual ? yearly : budgets).map {
      Limit(cat: $0.key, amount: spent($0.key, period), limit: $0.value)
    }.sorted { $0.ratio > $1.ratio }
  }
}
struct Alerts: View {
  @EnvironmentObject var s: Store
  var body: some View {
    ForEach([false, true], id: \.self) { annual in
      ForEach(s.db.limits(s.key, annual).filter { $0.ratio >= 0.8 }) { l in
        Button {
          s.annual = annual
          s.page = .budgets
        } label: {
          Label(
            "\(l.cat) · \(l.percent) of \(annual ? "yearly":"monthly") budget",
            systemImage: "exclamationmark.circle"
          ).font(.subheadline.weight(.medium)).foregroundStyle(l.color)
        }
        .listRowBackground(l.color.opacity(0.12))
      }
    }
    let horizon = advance(Date().ledgerDay, "Weekly", 1)
    ForEach(s.db.activeSubscriptions.filter { $0.next <= horizon }) { plan in
      NavigationLink {
        Subscriptions()
      } label: {
        Label {
          VStack(alignment: .leading) {
            Text(plan.entry.name + " · " + s.money(plan.entry.amount))
            Text((plan.subscription?.trial == true ? "Trial ends " : "Renews ") + plan.next)
              .font(.caption).foregroundStyle(.secondary)
          }
        } icon: {
          Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Palette.purple)
        }
      }
    }
    ForEach(s.db.bills.filter { $0.date <= horizon }) { b in
      Button {
        s.show(.bill(b))
      } label: {
        Label(
          b.name + " · " + (b.date < Date().ledgerDay ? "Overdue " : "Due ") + b.date,
          systemImage: "creditcard")
      }
    }
  }
}
struct Budgets: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let limits = s.db.limits(s.key, s.annual)
    List {
      Section { MonthBar() }
      Picker("Period", selection: $s.annual) {
        Text("Monthly").tag(false)
        Text("Yearly").tag(true)
      }.pickerStyle(.segmented)
      if limits.isEmpty {
        ContentUnavailableView(
          "Set a spending limit", systemImage: "target",
          description: Text("Get an alert at 80% and see how much you have left."))
      }
      if !limits.isEmpty { BudgetGauge(limits: limits) }
      ForEach(limits) { l in
        Button {
          s.show(.budget(l.cat, s.annual))
        } label: {
          VStack(alignment: .leading, spacing: 10) {
            HStack {
              Badge.category(l.cat).icon(34)
              Text(l.cat).bold()
              Spacer()
              Text(l.percent).foregroundStyle(l.color)
            }
            ProgressView(value: min(1, l.ratio)).tint(Badge.category(l.cat).fill).scaleEffect(
              x: 1, y: 1.6)
            Text(
              s.money(l.amount) + " of " + s.money(l.limit) + " · "
                + s.money(abs(l.limit - l.amount)) + (l.amount > l.limit ? " over" : " left")
            ).font(.caption)
          }.padding(.vertical, 6)
        }.buttonStyle(.plain)
      }
      if limits.count < s.db.choices(.expense).count {
        Button("Add budget", systemImage: "plus") { s.show(.budget("", s.annual)) }
      }
    }.listSectionSpacing(14)
  }
}
struct Insights: View {
  @EnvironmentObject var s: Store
  var body: some View {
    let db = s.db
    let key = s.key
    let expense = db.total(.expense, in: key)
    let income = db.total(.income, in: key)
    let avg = (1...3).reduce(0) { $0 + db.total(.expense, in: s.month.shift(-$1).key) }
    List {
      MonthBar()
      Section("Monthly summary") {
        LabeledContent("Net cash flow", value: s.money(income - expense)).fontWeight(.semibold)
          .foregroundStyle(income >= expense ? Palette.income : Palette.expense)
        if income > 0 {
          LabeledContent(
            "Savings rate",
            value: (Double(income - expense) / Double(income)).formatted(
              .percent.precision(.fractionLength(1))))
        }
        LabeledContent(
          "Spending vs last month",
          value: s.money(expense - db.total(.expense, in: s.month.shift(-1).key)))
        LabeledContent("Prior 3-month average", value: s.money((avg + 1) / 3))
      }
      FlowChart()
      Spending()
    }
  }
}
struct FlowChart: View {
  @EnvironmentObject var s: Store
  @State var count = 6
  struct Point: Identifiable {
    let month: String, kind: Kind, value: Int
    var id: String { month + kind.rawValue }
  }
  var points: [Point] {
    (0..<count).reversed().flatMap { i in
      let key = s.month.shift(-i).key
      return [Kind.income, .expense].map {
        Point(month: key, kind: $0, value: s.db.total($0, in: key))
      }
    }
  }
  var body: some View {
    Section("Cash flow") {
      Picker("Range", selection: $count) {
        ForEach([3, 6, 12], id: \.self) { Text("\($0) months").tag($0) }
      }.pickerStyle(.segmented)
      if s.masked {
        Text("Show amounts to see cash flow.")
      } else {
        Chart(points) { p in
          BarMark(x: .value("Month", p.month), y: .value("Amount", Double(p.value) / 100))
            .position(by: .value("Type", p.kind.rawValue))
            .foregroundStyle(by: .value("Type", p.kind.rawValue)).cornerRadius(4)
        }
        .chartForegroundStyleScale(["Income": Palette.income, "Expense": Palette.expense])
        .chartXAxis {
          AxisMarks { v in
            AxisValueLabel {
              if let key = v.as(String.self), let d = dayDate(key + "-01") {
                Text(d.formatted(.dateTime.month(.abbreviated)))
              }
            }
          }
        }
        .chartXSelection(
          value: Binding<String?>(
            get: { nil },
            set: { key in
              if let key, let d = dayDate(key + "-01") {
                s.month = d
                s.activity(Filters())
              }
            })
        )
        .frame(height: 190).padding(.vertical, 8)
      }
    }
  }
}
struct Spending: View {
  @EnvironmentObject var s: Store
  struct Slice: Identifiable { let id: String, value: Int }

  private func shareText(_ value: Int, total: Int) -> String {
    let share = Double(value) / Double(total)
    if share < 0.01 {
      return share.formatted(.percent.precision(.fractionLength(1)))
    }
    return share.formatted(.percent.precision(.fractionLength(0)))
  }

  var body: some View {
    let total = s.db.total(.expense, in: s.key)
    let slices = s.db.choices(.expense).map { Slice(id: $0, value: s.db.spent($0, s.key)) }.filter {
      $0.value > 0
    }.sorted { $0.value > $1.value }
    Section("Spending by category") {
      if let first = slices.first {
        Chart(Array(slices.indices), id: \.self) { i in
          SectorMark(
            angle: .value("Share", Double(slices[i].value) / Double(total)),
            innerRadius: .ratio(0.73)
          ).foregroundStyle(Badge.category(slices[i].id).fill)
        }.frame(height: 180).accessibilityHidden(s.masked)
          .overlay {
            VStack {
              Text("Spent").font(.caption)
              Text(s.money(total)).font(.headline).minimumScaleFactor(0.5).lineLimit(1)
            }.frame(width: 115)
          }
        Text(first.id + " was your largest category.").font(.caption).foregroundStyle(.secondary)
        ForEach(slices.indices, id: \.self) { i in
          let slice = slices[i]
          NavigationLink {
            ActivityDetail(filter: Filters(cat: slice.id))
          } label: {
            HStack {
              Badge.category(slice.id).icon(34)
              Text(slice.id)
              Text(shareText(slice.value, total: total)).foregroundStyle(.secondary)
              Spacer()
              Text(s.money(slice.value))
            }
          }.buttonStyle(.plain)
        }
      } else {
        Text("No expenses this month.")
      }
    }
  }
}

private struct BudgetGauge: View {
  @EnvironmentObject var s: Store
  let limits: [Limit]
  var body: some View {
    let spent = limits.reduce(0) { $0 + $1.amount }
    let total = limits.reduce(Decimal.zero) { $0 + Decimal($1.limit) }
    let left = total - Decimal(spent)
    let fraction = min(1, Double(spent) / NSDecimalNumber(decimal: total).doubleValue)
    let color = fraction >= 1 ? Palette.expense : fraction >= 0.8 ? Palette.amber : Palette.accent
    VStack(spacing: 10) {
      ZStack(alignment: .bottom) {
        ZStack {
          Circle().trim(from: 0, to: 0.5).stroke(
            Color.secondary.opacity(0.12), style: StrokeStyle(lineWidth: 16, lineCap: .round))
          if fraction > 0 {
            Circle().trim(from: 0, to: fraction * 0.5)
              .stroke(
                LinearGradient(
                  colors: [color.opacity(0.65), color], startPoint: .trailing, endPoint: .leading),
                style: StrokeStyle(lineWidth: 16, lineCap: .round))
          }
        }.frame(width: 224, height: 224).rotationEffect(.degrees(180)).frame(
          height: 112, alignment: .top)
        VStack(spacing: 6) {
          Text(left < 0 ? "Over budget" : "Remaining").font(.caption).foregroundStyle(.secondary)
          Text(s.moneyDecimal(abs(left))).font(.system(.title2, design: .rounded, weight: .bold))
            .lineLimit(1).minimumScaleFactor(0.45).frame(width: 164).foregroundStyle(color)
        }
      }.padding(.top, 12)
      HStack {
        VStack(alignment: .leading) {
          Text("Spent").font(.caption).foregroundStyle(.secondary)
          Text(s.money(spent)).bold()
        }
        Spacer()
        VStack(alignment: .trailing) {
          Text("Budget").font(.caption).foregroundStyle(.secondary)
          Text(s.moneyDecimal(total)).bold()
        }
      }
    }.padding(.vertical, 10)
  }
}
