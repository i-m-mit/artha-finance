import SwiftUI
import UniformTypeIdentifiers

struct More: View {
  @EnvironmentObject var s: Store
  var body: some View {
    List {
      PaymentInbox()
      Section {
        if !s.demo {
          HStack {
            Label {
              VStack(alignment: .leading) {
                Text("Transaction SMS")
                Text("Copy an INR debit or credit alert").font(.caption).foregroundStyle(.secondary)
              }
            } icon: {
              Badge("message", Palette.income).icon(34)
            }
            Spacer()
            PasteButton(payloadType: String.self, onPaste: s.pasteSMS)
              .accessibilityIdentifier("pasteSMS")
          }
        }
        NavigationLink {
          Accounts()
        } label: {
          HStack(spacing: 12) {
            Badge("wallet.bifold.fill", Palette.accent).icon(34)
            Text("Accounts")
          }
        }
      }
      Section("Plan") {
        NavigationLink {
          Schedules()
        } label: {
          HStack(spacing: 12) {
            Badge("calendar", Palette.blue).icon(34)
            Text("Schedules")
          }
        }
        NavigationLink {
          Subscriptions()
        } label: {
          HStack(spacing: 12) {
            Badge("arrow.triangle.2.circlepath", Palette.purple).icon(34)
            Text("Subscriptions")
          }
        }
        NavigationLink {
          Bills()
        } label: {
          HStack(spacing: 12) {
            Badge("creditcard", Palette.amber).icon(34)
            Text("Card bills")
          }
        }
        NavigationLink {
          Loans()
        } label: {
          HStack(spacing: 12) {
            Badge("person.2", Palette.income).icon(34)
            Text("Loans")
          }
        }
      }
      Section("Organize") {
        NavigationLink {
          Labels(tags: false)
        } label: {
          HStack(spacing: 12) {
            Badge("square.grid.2x2", Palette.purple).icon(34)
            Text("Categories")
          }
        }
        NavigationLink {
          Labels(tags: true)
        } label: {
          HStack(spacing: 12) {
            Badge("number", Palette.pink).icon(34)
            Text("Tags")
          }
        }
      }
      SettingsRows()
    }
  }
}
private struct Accounts: View {
  @EnvironmentObject var s: Store
  @State private var selectedAccount: String?
  @State private var exportAllPDF = false
  var body: some View {
    let db = s.db
    List {
      MonthBar()
      Section {
        ForEach(db.accounts) { a in
          HStack {
            Button {
              selectedAccount = a.id
            } label: {
              HStack {
                Badge.account(a.kind).icon(36)
                Text(a.name).fontWeight(.medium)
                Spacer()
                if a.kind == "Credit card", let limit = a.creditLimit {
                  let balance = db.balance(a, through: s.key)
                  let outstanding = max(0, -balance)
                  VStack(alignment: .trailing, spacing: 2) {
                    Text(s.money(outstanding)).monospacedDigit()
                    Text("of \(s.money(limit))").font(.caption).foregroundStyle(.secondary)
                  }
                  .accessibilityLabel("Outstanding \(s.money(outstanding)) of \(s.money(limit))")
                } else {
                  Text(s.money(db.balance(a, through: s.key))).monospacedDigit()
                }
              }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("account-\(a.name)")
            Button("Edit " + a.name, systemImage: "pencil") { s.show(.account(a)) }.labelStyle(
              .iconOnly
            ).buttonStyle(.borderless)
          }
        }
        Button("Add account", systemImage: "plus") { s.show(.account(nil)) }
      }
    }
    .listSectionSpacing(14)
    .navigationTitle("Accounts")
    .toolbar {
      if !db.accounts.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Button("Export all PDF", systemImage: "arrow.down.doc") {
            exportAllPDF = true
          }
        }
      }
    }
    .fileExporter(
      isPresented: $exportAllPDF,
      document: exportAllPDF ? db.allAccountsLedgerPDF().map(Export.init) : nil,
      contentType: .pdf,
      defaultFilename: "Artha all ledgers \(Date().ledgerDay)"
    ) {
      if case .failure = $0 { s.error = "PDF export failed." }
    }
    .navigationDestination(item: $selectedAccount) { id in
      AccountLedgerView(accountID: id)
    }
  }
}

struct Schedules: View {
  @EnvironmentObject var s: Store
  @State var resume: Schedule?
  var body: some View {
    List {
      Button("Schedule transaction", systemImage: "plus") { s.show(.entry(nil, nil, true)) }
      ForEach(s.db.schedules.filter { $0.subscription == nil }.sorted { $0.next < $1.next }) { a in
        VStack(alignment: .leading, spacing: 10) {
          Button {
            s.show(.entry(nil, a, true))
          } label: {
            LabeledContent(a.entry.name, value: s.money(a.entry.amount))
          }.buttonStyle(.plain)
          Text(a.frequency + " · " + (a.paused ? "Paused" : "Next") + " " + a.next).font(.caption)
          HStack {
            Button("Edit") { s.show(.entry(nil, a, true)) }
            Spacer()
            Button(a.paused ? "Resume" : "Pause") {
              if a.paused && a.next < Date().ledgerDay { resume = a } else { toggle(a) }
            }
          }.buttonStyle(.borderless)
        }
      }
      Text(
        "Due entries post when Artha opens. No bank payments are made. Edit a repeating expense and turn on Track as subscription to move it to Subscriptions."
      ).font(.footnote).foregroundStyle(.secondary)
    }.navigationTitle("Schedules")
      .confirmationDialog(
        "Post missed entries?",
        isPresented: Binding(get: { resume != nil }, set: { if !$0 { resume = nil } }),
        titleVisibility: .visible, presenting: resume
      ) { a in Button("Resume and post") { toggle(a) } }
  }
  func toggle(_ a: Schedule) {
    s.update {
      if let i = $0.schedules.firstIndex(where: { $0.id == a.id }) {
        $0.schedules[i].paused.toggle()
      }
    }
  }
}
struct Subscriptions: View {
  @EnvironmentObject var s: Store
  @State private var status = "Active"
  @State private var stopping: Schedule?
  @State private var resuming: Schedule?

  var body: some View {
    let annual = s.db.annualSubscriptionCost
    let active = s.db.activeSubscriptions
    let paused = s.db.schedules.filter {
      $0.subscription != nil && $0.paused && $0.subscription?.cancelledOn == nil
    }.sorted { $0.next < $1.next }
    let cancelled = s.db.schedules.filter { $0.subscription?.cancelledOn != nil }
      .sorted { ($0.subscription?.cancelledOn ?? "") > ($1.subscription?.cancelledOn ?? "") }
    let list = status == "Active" ? active : status == "Paused" ? paused : cancelled
    List {
      Section {
        HStack(spacing: 16) {
          cost("Monthly", monthlyCost(annual))
          Divider()
          cost("Annual", annual)
        }.padding(.vertical, 6)
      } footer: {
        Text("Estimated at active rates, including trials after they convert.")
      }
      Button("Add subscription", systemImage: "plus") {
        status = "Active"
        s.show(.newSubscription)
      }
      Picker("Status", selection: $status) {
        Text("Active (\(active.count))").tag("Active")
        Text("Paused (\(paused.count))").tag("Paused")
        Text("Cancelled (\(cancelled.count))").tag("Cancelled")
      }.pickerStyle(.segmented).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
      Section(status == "Active" ? "Upcoming renewals" : status) {
        if list.isEmpty {
          Text("No \(status.lowercased()) subscriptions").foregroundStyle(.secondary)
        }
        ForEach(list) { plan in
          subscriptionRow(plan)
        }
      }
      Text("To move a recurring expense here, edit it in Schedules and turn on Track as subscription. Artha records expenses but never makes payments.")
        .font(.footnote).foregroundStyle(.secondary)
    }
    .listSectionSpacing(14).navigationTitle("Subscriptions")
    .confirmationDialog("Stop recording this subscription?", isPresented: Binding(
      get: { stopping != nil }, set: { if !$0 { stopping = nil } }),
      titleVisibility: .visible, presenting: stopping
    ) { plan in
      Button("Cancel subscription", role: .destructive) {
        updateStatus(plan) { $0.cancelSubscription(on: Date().ledgerDay) }
      }
    } message: { _ in
      Text("Past expenses stay in Activity. Cancel with the provider separately to stop billing.")
    }
    .confirmationDialog("Post missed renewals?", isPresented: Binding(
      get: { resuming != nil }, set: { if !$0 { resuming = nil } }),
      titleVisibility: .visible, presenting: resuming
    ) { plan in
      Button("Resume and post") { toggle(plan) }
      Button("Edit next date") { s.show(.entry(nil, plan, true)) }
    }
  }

  // Round the combined amount once, to the same minor unit as the web app.
  private func monthlyCost(_ annual: Decimal) -> Decimal {
    var amount = annual / 12
    var rounded = Decimal.zero
    NSDecimalRound(&rounded, &amount, 0, .plain)
    return rounded
  }

  private func cost(_ title: String, _ amount: Decimal) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.subheadline).foregroundStyle(.secondary)
      Text(s.moneyDecimal(amount)).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.5)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private func toggle(_ plan: Schedule) {
    updateStatus(plan) { $0.paused = !plan.paused }
  }

  private func updateStatus(_ plan: Schedule, change: (inout Schedule) -> Void) {
    // A sync can finish while the confirmation dialog is open.
    guard let index = s.db.schedules.firstIndex(where: { $0.id == plan.id }),
      let sub = s.db.schedules[index].subscription, sub.cancelledOn == nil,
      s.update({ change(&$0.schedules[index]) }),
      let updated = s.db.schedules.first(where: { $0.id == plan.id })
    else { return }
    status = updated.subscription?.cancelledOn != nil ? "Cancelled" : updated.paused ? "Paused" : "Active"
  }

  @ViewBuilder private func subscriptionRow(_ plan: Schedule) -> some View {
    if let sub = plan.subscription {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Badge.category(plan.entry.cat).icon(36)
          VStack(alignment: .leading, spacing: 4) {
            Text(plan.entry.name).font(.headline)
            Text(s.db.name(plan.entry.account)).font(.caption).foregroundStyle(.secondary)
          }
          Spacer()
          VStack(alignment: .trailing, spacing: 4) {
            Text(s.money(plan.entry.amount)).monospacedDigit()
            Text(plan.frequency).font(.caption).foregroundStyle(.secondary)
          }
        }
        if let end = sub.cancelledOn {
          Text("Stopped \(end)").font(.subheadline).foregroundStyle(.secondary)
        } else {
          Text((plan.paused ? "Paused · Next date " : sub.trial ? "Trial ends " : "Renews ") + plan.next)
            .font(.subheadline).foregroundStyle(sub.trial ? Palette.amber : Palette.accent)
          HStack {
            Button("Edit") { s.show(.entry(nil, plan, true)) }
            Spacer()
            Button(plan.paused ? "Resume" : "Pause") {
              if plan.paused && plan.next < Date().ledgerDay { resuming = plan }
              else { toggle(plan) }
            }
            Spacer()
            Button("Cancel", role: .destructive) { stopping = plan }
          }.buttonStyle(.borderless)
        }
        DisclosureGroup("Price history") {
          ForEach(sub.prices.indices.reversed(), id: \.self) { i in
            let price = sub.prices[i]
            LabeledContent(price.date, value: s.money(price.amount) + " · " + price.frequency)
          }
        }.font(.caption)
      }.padding(.vertical, 5)
    }
  }
}

struct Bills: View {
  @EnvironmentObject var s: Store
  @State var paid: Bill?
  var body: some View {
    List {
      Button("Add reminder", systemImage: "plus") { s.show(.bill(nil)) }
      ForEach(s.db.bills.sorted { $0.date < $1.date }) { b in
        VStack(alignment: .leading, spacing: 8) {
          LabeledContent(b.name, value: s.money(b.amount))
          Text((b.date < Date().ledgerDay ? "Overdue · " : "Due ") + b.date + " · " + b.frequency)
            .font(.caption)
          HStack {
            Button("Edit") { s.show(.bill(b)) }
            Spacer()
            Button("Mark paid") { paid = b }
          }.buttonStyle(.borderless)
        }
      }
      Text(
        "Reminders appear on Overview seven days before the due date. Record your payment separately."
      ).font(.footnote)
    }.navigationTitle("Card bills")
      .confirmationDialog(
        "Mark paid without creating a transaction?",
        isPresented: Binding(get: { paid != nil }, set: { if !$0 { paid = nil } }),
        titleVisibility: .visible, presenting: paid
      ) { b in
        Button("Mark paid") {
          s.update { db in
            if b.frequency == "Once" {
              db.bills.removeAll { $0.id == b.id }
            } else if let i = db.bills.firstIndex(where: { $0.id == b.id }) {
              db.bills[i].date = advance(b.date, "Monthly", b.anchor)
            }
          }
        }
      }
  }
}
struct Loans: View {
  @EnvironmentObject var s: Store
  var body: some View {
    List {
      Button("Add loan", systemImage: "plus") { s.show(.loan(nil)) }
      ForEach(s.db.loans) { l in
        Button {
          s.show(.loan(l))
        } label: {
          VStack(alignment: .leading) {
            LabeledContent(l.name, value: l.left == 0 ? "Settled" : s.money(l.left))
            Text(
              (l.kind == "Lent" ? "Owed to you" : "You owe")
                + (l.date.isEmpty ? "" : " · Due " + l.date)
            ).font(.caption)
          }
        }.buttonStyle(.plain)
      }
      Text("Repayments are tracked separately from your accounts.").font(.footnote)
    }.navigationTitle("Loans")
  }
}
struct Labels: View {
  @EnvironmentObject var s: Store
  let tags: Bool
  @State private var selection: String?
  var body: some View {
    List {
      if tags {
        MonthBar()
        section(nil, s.db.allTags)
      } else {
        section(.expense, s.db.choices(.expense))
        section(.income, s.db.choices(.income))
      }
    }.navigationTitle(tags ? "Tags" : "Categories")
      .navigationDestination(item: $selection) { name in
        ActivityDetail(filter: filters(for: name))
      }
  }
  private func filters(for name: String) -> Filters {
    tags ? Filters(tag: name) : Filters(cat: name, all: true)
  }
  func section(_ k: Kind?, _ names: [String]) -> some View {
    Section(k?.rawValue ?? "Hashtags") {
      ForEach(names, id: \.self) { name in
        let rows = s.db.results(filters(for: name), s.key)
        HStack {
          if !tags { Badge.category(name).icon(34) }
          Button {
            selection = name
          } label: {
            VStack(alignment: .leading) {
              Text((tags ? "#" : "") + name)
              Text(
                "\(rows.count) transactions"
                  + (tags
                    ? " · "
                      + s.money(rows.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount })
                      + " spent" : "")
              ).font(.caption).foregroundStyle(.secondary)
            }
          }.buttonStyle(.plain)
          Spacer()
          Button("Edit", systemImage: "pencil") { s.show(.label(k, name)) }.labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
      }
      Button(tags ? "Add tag" : "Add category", systemImage: "plus") { s.show(.label(k, "")) }
    }
  }
}

struct OtherForm: View {
  @ObservedObject var s: Store
  let kind: FormKind
  @State var name = ""
  @State var amount = ""
  @State var choice = ""
  @State var date = Date()
  @State var optional = false
  @State var payments = [Payment]()
  @State var paymentDate = Date()
  init(s: Store, kind: FormKind) {
    self.s = s
    self.kind = kind
    switch kind {
    case .budget(let cat, let annual):
      let limits = annual ? s.db.yearly : s.db.budgets
      _choice = State(
        initialValue: cat.isEmpty ? s.db.choices(.expense).first { limits[$0] == nil } ?? "" : cat)
      _amount = State(initialValue: limits[cat].map(Money.input) ?? "")
    case .view(let v, _): _name = State(initialValue: v?.name ?? "")
    case .label(_, let old): _name = State(initialValue: old)
    case .loan(let l):
      _name = State(initialValue: l?.name ?? "")
      _choice = State(initialValue: l?.kind ?? "Lent")
      _optional = State(initialValue: !(l?.date ?? "").isEmpty)
      _date = State(initialValue: dayDate(l?.date ?? "") ?? Date())
      _payments = State(initialValue: l?.payments ?? [])
    case .bill(let b):
      _name = State(initialValue: b?.name ?? "")
      _amount = State(initialValue: b.map { Money.input($0.amount) } ?? "")
      _choice = State(initialValue: b?.frequency ?? "Once")
      _date = State(initialValue: dayDate(b?.date ?? "") ?? Date())
    default: break
    }
  }
  var value: Int { Money.parse(amount) ?? 0 }
  var body: some View {
    switch kind {
    case .budget(let old, let annual):
      let limits = annual ? s.db.yearly : s.db.budgets
      Editor(
        title: annual ? "Yearly budget" : "Monthly budget", valid: value > 0,
        save: {
          s.update { db in
            if annual {
              db.yearly[old] = nil
              db.yearly[choice] = value
            } else {
              db.budgets[old] = nil
              db.budgets[choice] = value
            }
          }
        },
        delete: old.isEmpty
          ? nil : { s.update { if annual { $0.yearly[old] = nil } else { $0.budgets[old] = nil } } }
      ) {
        Options(
          title: "Category", value: $choice,
          choices: s.db.choices(.expense).filter { $0 == old || limits[$0] == nil })
        Amount(text: $amount)
        Text("Applies to every calendar " + (annual ? "year." : "month."))
      }
    case .view(let v, let filters):
      Editor(
        title: "Saved view", valid: !name.clean.isEmpty,
        save: {
          s.update {
            $0.views.put(
              SavedView(
                id: v?.id ?? UUID().uuidString, name: name.clean,
                filters: optional ? filters : v?.filters ?? filters))
          }
        }, delete: v == nil ? nil : { s.update { $0.views.removeAll { $0.id == v?.id } } }
      ) {
        TextField("View name", text: $name)
        if v != nil { Toggle("Replace with current filters", isOn: $optional) }
      }
    case .label(let k, let old): labelEditor(k, old)
    case .bill(let b):
      Editor(
        title: "Card bill", valid: value > 0 && !name.clean.isEmpty,
        save: {
          let day = date.ledgerDay
          let anchor = b?.date == day ? b!.anchor : Int(day.suffix(2)) ?? 1
          return s.update {
            $0.bills.put(
              Bill(
                id: b?.id ?? UUID().uuidString, name: name.clean, amount: value, date: day,
                anchor: anchor, frequency: choice))
          }
        }, delete: b == nil ? nil : { s.update { $0.bills.removeAll { $0.id == b?.id } } }
      ) {
        TextField("Card name", text: $name)
        Amount(text: $amount)
        DatePicker("Due", selection: $date, displayedComponents: .date)
        Options(title: "Repeat", value: $choice, choices: ["Once", "Monthly"])
      }
    case .loan(let l): loanEditor(l)
    default: EmptyView()
    }
  }
  func labelEditor(_ k: Kind?, _ old: String) -> some View {
    let tags = parseTags(name)
    let next = k == nil ? (tags?.count == 1 ? tags![0] : "") : name.clean
    let used =
      k == nil
      ? s.db.allTags : s.db.choices(.expense) + s.db.choices(.income) + reserved + ["Others"]
    let unique =
      !next.isEmpty && !used.contains { $0 != old && $0.lowercased() == next.lowercased() }
    let canRemove =
      !old.isEmpty
      && (k == nil
        || (s.db.choices(k!).count > 1 && !s.db.templates.contains { $0.cat == old }
          && s.db.budgets[old] == nil && s.db.yearly[old] == nil))
    return Editor(
      title: k == nil ? "Hashtag" : "Category", valid: unique, save: { rename(k, old, next) },
      delete: canRemove ? { rename(k, old, "") } : nil
    ) {
      TextField("Name", text: $name)
      if !unique { Text("Enter one unique name.") }
      Text(
        "Changes apply to transactions, schedules and saved views. Only unused categories without budgets can be deleted."
      ).font(.caption)
    }
  }
  func rename(_ k: Kind?, _ old: String, _ next: String) -> Bool {
    let ok = s.update { $0.rename(k, old, next) }
    if ok && !old.isEmpty {
      if k == nil && s.filter.tag == old { s.filter.tag = next }
      if k != nil && s.filter.cat == old { s.filter.cat = next }
    }
    return ok
  }
  func loanEditor(_ l: Loan?) -> some View {
    let left = (l?.amount ?? 0) - payments.reduce(0) { $0 + $1.amount }
    return Editor(
      title: l?.name ?? "New loan",
      valid: l == nil
        ? value > 0 && !name.clean.isEmpty : amount.isEmpty || (value > 0 && value <= left),
      save: {
        var record =
          l
          ?? Loan(
            name: name.clean, kind: choice, amount: value, date: optional ? date.ledgerDay : "")
        record.payments = payments
        if l != nil && value > 0 {
          record.payments.append(Payment(amount: value, date: paymentDate.ledgerDay))
        }
        return s.update { $0.loans.put(record) }
      }, delete: l == nil ? nil : { s.update { $0.loans.removeAll { $0.id == l?.id } } }
    ) {
      if let l {
        LabeledContent(l.kind, value: s.money(l.amount))
        LabeledContent("Remaining", value: s.money(left))
        Section("Payments") {
          ForEach(Array(payments.enumerated()), id: \.offset) { i, p in
            HStack {
              Text(p.date)
              Spacer()
              Text(s.money(p.amount))
              Button("Undo") { payments.remove(at: i) }.buttonStyle(.borderless)
            }
          }
        }
        if left > 0 {
          Section("Log repayment") {
            Amount(text: $amount)
            DatePicker("Date", selection: $paymentDate, displayedComponents: .date)
            if value > left { Text("Payment exceeds the remaining balance.") }
          }
        }
      } else {
        TextField("Person", text: $name)
        Options(title: "Direction", value: $choice, choices: ["Lent", "Borrowed"])
        Amount(text: $amount)
        Toggle("Set due date", isOn: $optional)
        if optional { DatePicker("Due", selection: $date, displayedComponents: .date) }
      }
    }
  }
}
