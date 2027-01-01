import SwiftUI

@main
struct ArthaApp: App {
  var body: some Scene { WindowGroup { Root() } }
}
enum Page: String, CaseIterable {
  case home = "Overview"
  case transactions = "Activity"
  case budgets = "Budgets"
  case insights = "Insights"
  case more = "More"
  var icon: String {
    switch self {
    case .home: "house"
    case .transactions: "list.bullet"
    case .budgets: "target"
    case .insights: "chart.bar"
    case .more: "ellipsis.circle"
    }
  }
}
enum FormKind {
  case account(Account?)
  case entry(Entry?, Schedule?, Bool, filters: Filters = Filters())
  case quickExpense(voice: Bool)
  case newSubscription
  case payment(UPIDraft)
  case budget(String, Bool)
  case label(Kind?, String)
  case view(SavedView?, Filters)
  case bill(Bill?)
  case loan(Loan?)
}
struct Modal: Identifiable {
  let id = UUID()
  let kind: FormKind
}
extension Date {
  var key: String { String(ledgerDay.prefix(7)) }
  func shift(_ n: Int) -> Date {
    Calendar(identifier: .gregorian).date(byAdding: .month, value: n, to: self) ?? self
  }
}
@MainActor final class Store: ObservableObject {
  @Published var state = Snapshot(ledger: Ledger())
  @Published var ready = false
  @Published var demo = false
  @Published var month = Date()
  @Published var page = Page.home
  @Published var filter = Filters()
  @Published var modal: Modal?
  @Published var error = ""
  @Published var masked = false
  @Published var status = ""
  @Published var busy = false
  @Published var conflict = false
  @Published var locked = false
  @Published var annual = false
  @Published var payments: [UPIDraft] = []
  @Published var overviewDetail: WidgetDestination?
  private var widgetDay = ""
  func publishWidgets() {
    guard ready, testID == nil else { return }
    let snapshot = db.widgetSnapshot(on: Date(), demo: demo, hidden: masked || Lock.enabled)
    widgetDay = WidgetCache.summary.publish(snapshot) ? snapshot.day : ""
  }
  private var offeredPayments = Set<String>()
  func checkPayments(offer: Bool = true) {
    guard ready, !locked, testID == nil else { return }
    do {
      payments = try UPIInbox.pending()
      WidgetCache.inbox.publish(payments.count)
      guard offer, modal == nil, overviewDetail != .inbox, !demo, db.currency == "INR", error.isEmpty,
        let draft = payments.first(where: { !offeredPayments.contains($0.id) })
      else { return }
      offeredPayments.insert(draft.id)
      show(.payment(draft))
    } catch { self.error = error.localizedDescription }
  }
  func pasteSMS(_ messages: [String]) {
    do {
      guard messages.count == 1 else { throw UPIDraft.ScanError.invalidSMS }
      let draft = try UPIDraft.parseSMS(messages[0])
      if testID == nil {
        try UPIInbox.enqueue(draft)
        checkPayments(offer: false)
      } else if !payments.contains(where: { $0.id == draft.id }) {
        payments.append(draft)
      }
      offeredPayments.insert(draft.id)
      show(.payment(payments.first { $0.id == draft.id } ?? draft))
    } catch { self.error = error.localizedDescription }
  }
  func clearPayment(_ draft: UPIDraft) {
    do {
      if testID == nil { try UPIInbox.remove(draft) }
      offeredPayments.remove(draft.id)
      payments.removeAll { $0.id == draft.id }
      if testID == nil, let count = try? UPIInbox.count() { WidgetCache.inbox.publish(count) }
    } catch { self.error = error.localizedDescription }
  }
  var revision = UUID()
  var db: Ledger { state.ledger }
  var key: String { month.key }
  var testID: String? {
    #if DEBUG
      if let id = UserDefaults.standard.string(forKey: "testLedger").flatMap(UUID.init(uuidString:))
      {
        return id.uuidString
      }
    #endif
    return nil
  }
  func file(_ sample: Bool) -> LedgerFile {
    let root =
      testID.map { URL.temporaryDirectory.appending(path: $0 + "-files") }
      ?? URL.applicationSupportDirectory.appending(path: "Artha")
    return LedgerFile(url: root.appending(path: sample ? "demo.json" : "ledger.json"))
  }
  func open(_ sample: Bool, offerPayments: Bool = true) {
    do {
      let target = file(sample)
      if sample && !FileManager.default.fileExists(atPath: target.url.path) {
        try target.save(.sample())
      }
      state = try target.snapshot()
      demo = sample
      revision = UUID()
      ready = true
      filter = Filters()
      month = Date()
      page = .home
      overviewDetail = nil
      status = state.pair == nil ? "On this iPhone" : "Waiting for Mac"
      conflict = false
      if testID == nil { UserDefaults.standard.set(sample, forKey: "demo") }
      publishWidgets()
      refresh()
      if offerPayments { checkPayments() }
    } catch { self.error = "Couldn’t open this ledger. The file was left unchanged." }
  }
  func persist(_ next: Snapshot) throws {
    try file(demo).save(next.ledger, pair: next.pair)
    revision = UUID()
    state = next
    publishWidgets()
  }
  @discardableResult func update(_ change: (inout Ledger) -> Void) -> Bool {
    var next = state
    change(&next.ledger)
    next.pair?.dirty = true
    do {
      try next.ledger.validate()
      next.ledger.post(through: Date().ledgerDay)
      try persist(next)
      if state.pair != nil {
        status = "Saved locally · Pending"
        Task { await sync() }
      }
      return true
    } catch {
      self.error = "Couldn’t save. Check names, dates, amounts and available storage."
      return false
    }
  }
  func refresh() {
    if ready && widgetDay != Date().ledgerDay { publishWidgets() }
    guard ready, !locked, modal == nil else { return }
    if db.schedules.contains(where: { !$0.paused && $0.next <= Date().ledgerDay }) {
      update { _ in }
    }
    Task { await sync() }
  }
  func money(_ n: Int) -> String { moneyDecimal(Decimal(n)) }
  func moneyDecimal(_ n: Decimal) -> String {
    if masked { return "••••" }
    return (n / 100).formatted(
      .currency(code: db.currency).locale(
        Locale(identifier: db.currency == "INR" ? "en_IN" : "en_US")))
  }
  func show(_ kind: FormKind) { modal = Modal(kind: kind) }
  func activity(_ f: Filters) {
    filter = f
    page = .transactions
  }
}
extension Ledger {
  static func sample() -> Ledger {
    var db = Ledger()
    let bank = Account(name: "Everyday", opening: 2_400_000, kind: "Bank")
    db.accounts.append(bank)
    for i in 0..<12 {
      let date = Date().shift(-i).key + "-01"
      func add(_ label: String, _ n: Int, _ cat: String, _ type: Kind = .expense) {
        db.rows.append(
          Entry(name: label, amount: n * 100, type: type, account: bank.id, cat: cat, date: date))
      }
      add("Salary", 65000 + i % 3 * 1000, "Salary", .income)
      add("Rent", 18000, "Housing")
      add("Market", 4200 + i % 4 * 850, "Groceries")
      add("Metro", 1400 + i * 60, "Transport")
      add("Weekend meals", 3800 + i % 5 * 900, "Food & dining")
      db.rows[db.rows.count - 1].note = "Dinner #friends"
    }
    db.budgets = ["Groceries": 500000, "Food & dining": 600000]
    return db
  }
}

struct Root: View {
  @StateObject private var s = Store()
  @Environment(\.scenePhase) var phase
  @State private var awaySince: ContinuousClock.Instant?
  @State private var shortcut: WidgetDestination?
  @State private var openedFromWidget = false
  @AppStorage("appearance") var appearance = "System"
  var body: some View {
    ZStack {
      if s.ready {
        TabView(selection: $s.page) {
          ForEach(Page.allCases, id: \.self) { page in
            NavigationStack {
              Group {
                switch page {
                case .home:
                  Home().navigationDestination(item: $s.overviewDetail) { detail in
                    if detail == .renewals {
                      Subscriptions()
                    } else {
                      List {
                        if s.payments.isEmpty {
                          ContentUnavailableView("No pending payments", systemImage: "tray",
                            description: Text("Share a transaction SMS or UPI screenshot with Artha to review it here."))
                        } else {
                          PaymentInbox()
                        }
                      }.navigationTitle("Payment Inbox")
                    }
                  }
                case .transactions: Activity(filter: $s.filter)
                case .budgets: Budgets()
                case .insights: Insights()
                case .more: More()
                }
              }
              .scrollContentBackground(.hidden).background(Palette.canvas)
              .navigationTitle(page == .home ? (s.demo ? "Artha · Demo" : "Artha") : page.rawValue)
              .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                  Button(
                    s.masked ? "Show amounts" : "Hide amounts",
                    systemImage: s.masked ? "eye.slash" : "eye"
                  ) {
                    s.masked.toggle()
                    if s.testID == nil { UserDefaults.standard.set(s.masked, forKey: "masked") }
                    s.publishWidgets()
                  }
                }
                ToolbarItem(placement: .topBarTrailing) {
                  Button("Add transaction", systemImage: "plus.circle.fill") {
                    s.show(.entry(nil, nil, false, filters: page == .transactions ? s.filter : Filters()))
                  }
                }
              }
            }.tabItem { Label(page.rawValue, systemImage: page.icon) }.tag(page)
          }
        }
        .sheet(item: $s.modal, onDismiss: { s.refresh(); openShortcut() }) { m in
          Group {
            switch m.kind {
            case .entry(let row, let schedule, let plan, let filters):
              EntryForm(s: s, row: row, schedule: schedule, plan: plan, filters: filters)
            case .quickExpense(let voice):
              EntryForm(s: s, row: nil, schedule: nil, plan: false, quick: true, voiceEntry: voice)
            case .newSubscription:
              EntryForm(s: s, row: nil, schedule: nil, plan: true, subscription: true)
            case .payment(let draft):
              EntryForm(s: s, row: nil, schedule: nil, plan: false, payment: draft)
            case .account(let account): AccountForm(account: account)
            default: OtherForm(s: s, kind: m.kind)
            }
          }.alert("Artha", isPresented: errorBinding) {
            Button("OK") {}
          } message: {
            Text(s.error)
          }
        }
      } else {
        Button("Open ledger") { s.open(false) }
      }
    }
    .background {
      if s.locked || awaySince != nil {
        PrivacyWindow(store: s, locked: s.locked)
      }
    }
    .environmentObject(s)
    .tint(Palette.accent)
    .preferredColorScheme(appearance == "Dark" ? .dark : appearance == "Light" ? .light : nil)
    .alert(
      "Artha",
      isPresented: Binding(
        get: { !s.error.isEmpty && s.modal == nil }, set: { if !$0 { s.error = "" } })
    ) {
      Button("OK") {}
    } message: {
      Text(s.error)
    }
    .onAppear {
      guard !s.ready else { return }
      if s.testID == nil {
        s.masked = UserDefaults.standard.bool(forKey: "masked")
        s.locked = Lock.enabled
      }
      s.open(s.testID == nil && UserDefaults.standard.bool(forKey: "demo"), offerPayments: false)
    }
    .onOpenURL { url in
      guard let destination = WidgetDestination(url: url) else { return }
      shortcut = destination
      openedFromWidget = true
      openShortcut()
    }
    .task(id: phase == .active && awaySince == nil && s.ready && !s.locked) {
      guard phase == .active, awaySince == nil, s.ready, !s.locked else { return }
      openShortcut()
      // Give a launch URL priority over automatically presenting a shared payment.
      try? await Task.sleep(for: .milliseconds(350))
      guard !Task.isCancelled, !openedFromWidget else { return }
      s.checkPayments()
    }
    .onChange(of: phase) { _, new in
      if new == .background { openedFromWidget = false }
      if new == .background && Lock.enabled && !s.locked && awaySince == nil {
        awaySince = .now
      }
      if new == .active {
        if let awaySince, awaySince.duration(to: .now) >= .seconds(60), Lock.enabled {
          s.locked = true
        }
        awaySince = nil
        s.refresh()
      }
    }
    .task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(30))
        if phase == .active { s.refresh() }
      }
    }
  }
  private func openShortcut() {
    // Keep an unfinished form intact. Resume the requested action after dismissal/unlock.
    guard let shortcut, phase == .active, awaySince == nil, s.ready, !s.locked,
      s.modal == nil else { return }
    self.shortcut = nil
    openedFromWidget = true
    s.checkPayments(offer: false)
    switch shortcut {
    case .expense, .voice:
      s.show(.quickExpense(voice: shortcut == .voice))
    case .overview, .inbox, .renewals:
      if shortcut == .overview { s.month = Date() }
      s.page = .home
      s.overviewDetail = shortcut == .overview ? nil : shortcut
    case .spending:
      s.month = Date()
      s.activity(Filters(type: Kind.expense.rawValue))
    case .budget:
      s.month = Date()
      s.annual = false
      s.page = .budgets
    }
  }
  var errorBinding: Binding<Bool> {
    Binding(get: { !s.error.isEmpty }, set: { if !$0 { s.error = "" } })
  }
}
struct MonthBar: View {
  @EnvironmentObject var s: Store
  @State private var choosing = false
  var body: some View {
    HStack {
      Button {
        s.month = s.month.shift(-1)
      } label: {
        Image(systemName: "chevron.left").frame(width: 44, height: 44)
      }.accessibilityLabel("Previous month").disabled(s.key == "1900-01")
      Spacer()
      Button(s.month.formatted(.dateTime.month(.wide).year())) { choosing = true }
        .font(.headline).frame(minHeight: 44).accessibilityIdentifier("chooseMonth")
      Spacer()
      Button {
        s.month = s.month.shift(1)
      } label: {
        Image(systemName: "chevron.right").frame(width: 44, height: 44)
      }.accessibilityLabel("Next month").disabled(s.key == "9999-12")
    }
    .buttonStyle(.borderless).listRowBackground(Color.clear).listRowSeparator(.hidden)
    .listRowInsets(EdgeInsets())
    .sheet(isPresented: $choosing) { MonthChooser(selection: $s.month) }
  }
}

private struct MonthChooser: View {
  @Binding var selection: Date
  @State private var year: Int
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var size
  private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = .autoupdatingCurrent
    return calendar
  }()

  init(selection: Binding<Date>) {
    _selection = selection
    _year = State(initialValue: calendar.component(.year, from: selection.wrappedValue))
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 18) {
          HStack {
            Button {
              year -= 1
            } label: {
              Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }.accessibilityLabel("Previous year").disabled(year == 1900)
            Spacer()
            Menu {
              ForEach(max(1900, year - 10)...min(9999, year + 10), id: \.self) { y in
                Button(String(y)) { year = y }
              }
            } label: {
              Label(String(year), systemImage: "chevron.down").labelStyle(.titleAndIcon)
                .font(.title3.bold()).frame(minHeight: 44)
            }
            Spacer()
            Button {
              year += 1
            } label: {
              Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }.accessibilityLabel("Next year").disabled(year == 9999)
          }
          LazyVGrid(
            columns: Array(
              repeating: GridItem(.flexible(), spacing: 12),
              count: size.isAccessibilitySize ? 2 : 3), spacing: 12
          ) {
            ForEach(1...12, id: \.self) { month in
              let selected =
                calendar.component(.year, from: selection) == year
                && calendar.component(.month, from: selection) == month
              Button {
                if let date = calendar.date(
                  from: DateComponents(year: year, month: month, day: 1, hour: 12))
                {
                  selection = date
                  dismiss()
                }
              } label: {
                Text(calendar.shortStandaloneMonthSymbols[month - 1])
                  .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                  .frame(maxWidth: .infinity, minHeight: 50)
                  .foregroundStyle(selected ? Color.white : Color.primary)
                  .background(
                    selected
                      ? Color.indigo : Color.secondary.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 14))
              }
              .buttonStyle(.plain)
              .accessibilityLabel(calendar.standaloneMonthSymbols[month - 1])
              .accessibilityIdentifier("month-\(month)")
              .accessibilityAddTraits(selected ? .isSelected : [])
            }
          }
          Button("This month") {
            selection = Date()
            dismiss()
          }
          .font(.headline).frame(minHeight: 44)
        }.padding(.horizontal, 24).padding(.vertical, 10)
      }
      .navigationTitle("Choose month").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
      }
    }
    .presentationDetents(size.isAccessibilitySize ? [.large] : [.height(454), .large])
    .presentationDragIndicator(.visible)
  }
}
struct Home: View {
  @Environment(\.dynamicTypeSize) private var size
  @EnvironmentObject var s: Store
  func trend(_ n: Int, _ previous: Int) -> some View {
    let change = (Double(n) - Double(previous)) / max(1, abs(Double(previous)))
    return Text(
      (change > 0 ? "+" : "") + change.formatted(.percent.precision(.fractionLength(1)))
        + " vs last month"
    ).font(.caption2).foregroundStyle(.white.opacity(0.85))
  }
  var body: some View {
    let db = s.db
    let key = s.key
    let balance = db.accounts.reduce(0) { $0 + db.balance($1, through: key) }
    let entries = db.entries(in: key)
    let prev = s.month.shift(-1).key
    let old = db.accounts.reduce(0) { $0 + db.balance($1, through: prev) }
    List {
      MonthBar()
      Section {
        VStack(spacing: 12) {
          VStack(alignment: .leading, spacing: 9) {
            HStack {
              Label("Total balance", systemImage: "wallet.bifold.fill").font(
                .subheadline.weight(.medium))
              Spacer()
              Text(s.demo ? "Sample data" : s.status).font(.caption).padding(.horizontal, 10)
                .padding(.vertical, 5).background(.white.opacity(0.15), in: Capsule())
            }
            Text(s.money(balance)).font(.system(.largeTitle, design: .rounded, weight: .bold))
              .lineLimit(1)
              .minimumScaleFactor(0.4).accessibilityIdentifier("dashboardBalance")
            if old != 0 { trend(balance, old) }
          }.padding(20).foregroundStyle(.white).background(BalanceArt()).clipShape(
            RoundedRectangle(cornerRadius: 24))
          if size.isAccessibilitySize {
            CashTile(kind: .income)
            CashTile(kind: .expense)
          } else {
            HStack(spacing: 12) {
              CashTile(kind: .income)
              CashTile(kind: .expense)
            }.fixedSize(horizontal: false, vertical: true)
          }
        }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
      }
      PaymentInbox()
      Alerts()
      Section("Recent transactions") {
        if entries.isEmpty {
          Button("Add transaction", systemImage: "plus") { s.show(.entry(nil, nil, false)) }
        }
        ForEach(entries.prefix(5)) { r in Row(r: r) }
        if !entries.isEmpty { Button("All transactions") { s.activity(Filters()) } }
      }
      if !db.rows.isEmpty {
        FlowChart()
        Spending()
      }
    }.listSectionSpacing(14)
  }
}
struct Row: View {
  @EnvironmentObject var s: Store
  let r: Entry
  var showDate = true
  var body: some View {
    VStack(alignment: .leading) {
      Button {
        s.show(.entry(r, nil, false))
      } label: {
        HStack(alignment: .top, spacing: 12) {
          Badge.category(r.cat).icon()
            .frame(width: 36, height: 36, alignment: .top)
          VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              Text(r.name).fontWeight(.medium).lineLimit(2).layoutPriority(1)
              if r.receipt != nil { Image(systemName: "paperclip").font(.caption) }
              Spacer()
              Text((r.type == .expense ? "−" : r.type == .income ? "+" : "") + s.money(r.amount))
                .monospacedDigit().foregroundStyle(
                  r.type == .income ? Palette.income : Color.primary)
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
              if showDate { Text(r.date) }
              Text(r.cat)
              Text("·").foregroundStyle(.tertiary)
              Text(s.db.name(r.account) + (r.to == nil ? "" : " → " + s.db.name(r.to)))
                .lineLimit(2)
            }.font(.caption).foregroundStyle(.secondary)
          }
        }.padding(.vertical, 3)
      }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier(
        "entry-\(r.name)")
      if !r.labels.isEmpty {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack {
            ForEach(r.labels, id: \.self) { tag in
              Button("#" + tag) { s.activity(Filters(tag: tag, all: true)) }
                .font(.caption).buttonStyle(.bordered).buttonBorderShape(.capsule)
            }
          }
        }
      }
    }
  }
}
