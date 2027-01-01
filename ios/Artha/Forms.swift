import PhotosUI
import SwiftUI

struct Editor<Fields: View>: View {
  @Environment(\.dismiss) var dismiss
  @State var confirm = false
  let title: String
  let valid: Bool
  let save: () -> Bool
  var delete: (() -> Bool)? = nil
  var deleteTitle = "Delete"
  @ViewBuilder var fields: () -> Fields
  var body: some View {
    NavigationStack {
      Form {
        fields()
        if let delete {
          Button(deleteTitle, role: .destructive) { confirm = true }
            .confirmationDialog(
              deleteTitle == "Delete" ? "Delete this record?" : "Discard this shared draft?",
              isPresented: $confirm, titleVisibility: .visible
            ) {
              Button(deleteTitle, role: .destructive) { if delete() { dismiss() } }
            }
        }
      }
      .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") { if save() { dismiss() } }.disabled(!valid)
        }
      }
    }
  }
}
struct Options: View {
  let title: String
  @Binding var value: String
  let choices: [String]
  var body: some View {
    Picker(title, selection: $value) {
      ForEach(choices, id: \.self) { Text($0.isEmpty ? "All" : $0).tag($0) }
    }
  }
}
struct Amount: View {
  @EnvironmentObject var s: Store
  @Binding var text: String
  var signed = false
  var body: some View {
    HStack {
      if signed {
        Button("Change sign", systemImage: "plus.forwardslash.minus") {
          text = text.hasPrefix("-") ? String(text.dropFirst()) : "-" + text
        }.labelStyle(.iconOnly).buttonStyle(.borderless)
      }
      TextField("Amount (\(s.db.currency=="INR" ? "₹":s.db.currency))", text: $text).keyboardType(
        .decimalPad
      )
      .onChange(of: text) {
        if text.contains(",") { text = text.replacingOccurrences(of: ",", with: ".") }
      }
    }
    if !text.isEmpty && (signed ? Money.signed(text) == nil : (Money.parse(text) ?? 0) <= 0) {
      Text("Use up to two decimal places, for example 125.50.").font(.caption)
    }
  }
}
struct AccountForm: View {
  @EnvironmentObject var s: Store
  let account: Account?
  @State var name: String
  @State var opening: String
  @State var kind: String
  @State var creditLimit: String
  init(account: Account?) {
    self.account = account
    _name = State(initialValue: account?.name ?? "")
    _opening = State(initialValue: Money.input(account?.opening ?? 0))
    _kind = State(initialValue: account?.kind ?? "Bank")
    _creditLimit = State(initialValue: account?.creditLimit.map(Money.input) ?? "")
  }
  var body: some View {
    let id = account?.id ?? UUID().uuidString
    let duplicate = s.db.accounts.contains {
      $0.id != id && $0.name.lowercased() == name.clean.lowercased()
    }
    let removable =
      account != nil && s.db.accounts.count > 1
      && !s.db.templates.contains { $0.account == id || $0.to == id }
      && !s.db.views.contains { $0.filters.account == id }
    let limitValid = kind != "Credit card" || (Money.parse(creditLimit) ?? 0) > 0
    Editor(
      title: account == nil ? "New account" : "Edit account",
      valid: !name.clean.isEmpty && !duplicate && Money.signed(opening) != nil && limitValid,
      save: {
        s.update { db in
          let next = Account(
            id: id, name: name.clean, opening: Money.signed(opening) ?? 0, kind: kind,
            creditLimit: kind == "Credit card" ? Money.parse(creditLimit) : nil)
          db.accounts.put(next)
        }
      }, delete: removable ? { s.update { $0.accounts.removeAll { $0.id == id } } } : nil
    ) {
      TextField("Account name", text: $name)
      if duplicate { Text("Choose a different name.") }
      Options(title: "Type", value: $kind, choices: accountKinds)
      if kind == "Credit card" {
        Section("Credit limit") {
          Amount(text: $creditLimit)
          Text("The limit is borrowing capacity, not income. Card purchases are expenses; payments should be transfers to this account.")
            .font(.caption)
        }
      }
      Section("Opening balance") {
        Amount(text: $opening, signed: true)
        Text("Use a negative balance for debt. Only unused accounts can be removed.").font(.caption)
      }
    }
  }
}
extension Array where Element: Identifiable {
  mutating func put(_ item: Element) {
    if let i = firstIndex(where: { $0.id == item.id }) { self[i] = item } else { append(item) }
  }
}

struct PaymentInbox: View {
  @EnvironmentObject var s: Store
  var body: some View {
    if !s.payments.isEmpty {
      Section("Shared payments") {
        if s.demo {
          Button("Switch to personal to review") { s.open(false) }.disabled(s.busy)
        } else {
          if s.db.currency != "INR" {
            Text("Shared payments are in INR. Artha cannot convert them to \(s.db.currency).")
          }
          ForEach(s.payments) { payment in
            Button {
              s.show(.payment(payment))
            } label: {
              LabeledContent {
                Text(s.db.currency == "INR" ? Money.parse(payment.amount).map(s.money) ?? "Check amount" : "INR")
              } label: {
                VStack(alignment: .leading) {
                  if !payment.payee.isEmpty { Text(payment.payee) }
                  Text(payment.title).font(.caption).foregroundStyle(.secondary)
                }
              }
            }
          }
        }
      }
    }
  }
}

struct EntryForm: View {
  @ObservedObject var s: Store
  let row: Entry?
  let schedule: Schedule?
  let plan: Bool
  let subscriptionMode: Bool
  let voiceEntry: Bool
  let payment: UPIDraft?
  @State var trackSubscription = false
  @State var trial: Bool
  @State var item: Entry
  @State var amount: String
  @State var tags: String
  @State var note: String
  @State var date: Date
  @State var frequency: String
  @State var ends: Bool
  @State var end: Date
  @State var photo: PhotosPickerItem?
  @State var loading = false
  @State var zoom = false
  @StateObject private var voice = Voice()
  init(s: Store, row: Entry?, schedule: Schedule?, plan: Bool, subscription: Bool = false,
    payment: UPIDraft? = nil, quick: Bool = false, voiceEntry: Bool = false, filters f: Filters = Filters()) {
    self.s = s
    self.row = row
    self.schedule = schedule
    self.plan = plan
    self.payment = payment
    self.voiceEntry = voiceEntry
    subscriptionMode = subscription || schedule?.subscription != nil
    _trial = State(initialValue: schedule?.subscription?.trial ?? false)
    let type: Kind = payment?.sms == .credit ? .income :
      Kind(rawValue: f.type) ?? (s.db.choices(.income).contains(f.cat) ? .income : .expense)
    let choices = s.db.choices(type)
    let day = quick || plan || s.key == Date().key ? Date().ledgerDay : s.key + "-01"
    var r =
      schedule?.entry ?? row
      ?? Entry(
        name: "", amount: 0, type: type,
        account: s.db.accounts.first { $0.id == f.account }?.id ?? s.db.accounts[0].id,
        cat: choices.contains(f.cat) ? f.cat : choices[0], date: day,
        tags: f.tag.isEmpty ? [] : [f.tag])
    if let payment {
      r.id = payment.id
      r.name = payment.payee
      r.amount = s.db.currency == "INR" ? Money.parse(payment.amount) ?? 0 : 0
      r.date = payment.day.isEmpty ? Date().ledgerDay : payment.day
      let previous = s.db.rows.last { $0.type == type && !$0.name.isEmpty &&
        $0.name.localizedCaseInsensitiveCompare(payment.payee) == .orderedSame }
      r.account = previous?.account ?? r.account
      let fallback = type == .income ? "Other income" : "Other"
      r.cat = previous?.cat ?? (choices.contains(fallback) ? fallback : choices[0])
    }
    _item = State(initialValue: r)
    _amount = State(initialValue: r.amount > 0 ? Money.input(r.amount) : "")
    _tags = State(initialValue: (r.tags ?? []).joined(separator: " "))
    _note = State(initialValue: r.note ?? "")
    _date = State(initialValue: dayDate(schedule?.next ?? r.date) ?? Date())
    _frequency = State(initialValue: schedule?.frequency ?? (plan ? "Monthly" : "Once"))
    _ends = State(initialValue: !(schedule?.end ?? "").isEmpty)
    _end = State(initialValue: dayDate(schedule?.end ?? "") ?? Date())
  }
  var others: [Account] { s.db.accounts.filter { $0.id != item.account } }
  var target: String? { others.first { $0.id == item.to }?.id ?? others.first?.id }
  var recurring: Bool {
    payment == nil && row == nil && (plan || frequency != "Once" || date.ledgerDay > Date().ledgerDay)
  }
  var alreadySaved: Bool {
    payment != nil && s.db.rows.contains { $0.id == item.id }
  }
  var isSubscription: Bool {
    subscriptionMode || (trackSubscription && item.type == .expense && frequency != "Once")
  }
  var valid: Bool {
    !alreadySaved && (payment == nil || (s.db.currency == "INR" && date.ledgerDay <= Date().ledgerDay))
      && !voice.active && !loading && !item.name.clean.isEmpty && (Money.parse(amount) ?? 0) > 0
      && parseTags(tags) != nil
      && (item.type != .transfer || target != nil)
      && (!isSubscription || !trial || date.ledgerDay > Date().ledgerDay)
      && (!ends || frequency == "Once" || end.ledgerDay >= date.ledgerDay)
  }
  func save() -> Bool {
    guard valid else { return false }
    var r = item
    r.name = r.name.clean
    r.amount = Money.parse(amount) ?? 0
    r.tags = parseTags(tags)
    r.note = note
    r.date = date.ledgerDay
    r.to = r.type == .transfer ? target : nil
    let ok = s.update { db in
      if recurring {
        let anchor = schedule?.next == r.date ? schedule!.anchor : Int(r.date.suffix(2)) ?? 1
        var subscription: Subscription?
        if isSubscription {
          var details = schedule?.subscription ?? Subscription()
          details.trial = trial
          details.record(r.amount, frequency: frequency, on: Date().ledgerDay)
          subscription = details
        }
        db.schedules.put(
          Schedule(
            id: schedule?.id ?? UUID().uuidString, entry: r, next: r.date, frequency: frequency,
            anchor: anchor, end: ends && frequency != "Once" ? end.ledgerDay : "",
            paused: schedule?.paused ?? false, subscription: subscription))
      } else {
        db.rows.put(r)
      }
    }
    if ok && !recurring { s.month = date }
    if ok, let payment { s.clearPayment(payment) }
    return ok
  }
  func remove() -> Bool {
    if let payment {
      s.clearPayment(payment)
      return true
    }
    return s.update { db in
      if let schedule {
        db.schedules.removeAll { $0.id == schedule.id }
      } else {
        db.rows.removeAll { $0.id == item.id }
      }
    }
  }
  var body: some View {
    Editor(
      title: payment.map { "Review " + $0.title } ?? (isSubscription ? "Subscription" : plan ? "Schedule" : row == nil ? "New transaction" : "Edit transaction"), valid: valid,
      save: save, delete: payment != nil || row != nil || (schedule != nil && !subscriptionMode) ? remove : nil,
      deleteTitle: payment == nil ? "Delete" : "Discard draft"
    ) {
      if let payment {
        Section {
          if s.db.currency != "INR" {
            Text("This payment is in INR and cannot be added to a \(s.db.currency) ledger. Cancel to keep the draft or discard it below.")
          } else if alreadySaved {
            Label("Already recorded. Discard this draft to keep the original transaction.", systemImage: "checkmark.circle")
          } else {
            Text("Check the payment details, account and category before saving.")
            if payment.amount.isEmpty { Text("Amount unclear. Enter it from the screenshot.").foregroundStyle(Palette.amber) }
            if payment.day.isEmpty { Text("Date not found. Using today.").foregroundStyle(Palette.amber) }
            if date.ledgerDay > Date().ledgerDay { Text("Choose a date no later than today.") }
            if s.db.rows.contains(where: { $0.type == item.type && $0.date == date.ledgerDay &&
              $0.amount == Money.parse(amount) }) {
              Text("Possible duplicate: a transaction with this amount already exists on this date.")
                .foregroundStyle(Palette.amber)
            }
          }
        }
      }
      if !subscriptionMode && (payment == nil || payment?.sms != nil) {
        Picker("Type", selection: $item.type) {
          ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented)
          .onChange(of: item.type) { item.cat = s.db.choices(item.type)[0] }
      }
      Section {
        HStack(spacing: 12) {
          Badge.category(item.cat).icon(36)
          TextField("Description", text: $item.name)
        }
        Amount(text: $amount)
          .font(.system(.title2, design: .rounded, weight: .semibold))
          .foregroundStyle(
            item.type == .income
              ? Palette.income : item.type == .expense ? Palette.expense : Palette.accent)
        HStack {
          Button(voice.active ? "Stop" : voiceEntry ? "Start voice entry" : "Voice",
            systemImage: voice.active ? "stop.circle" : "mic")
          {
            if voice.active { voice.stop() } else { Task { await voice.start(s.db.currency) } }
          }
          .fontWeight(voiceEntry ? .bold : .regular)
          if !voiceEntry || !item.name.isEmpty {
            Spacer()
            Button("Parse description") { parse() }.disabled(voice.active || item.name.isEmpty)
          }
        }.buttonStyle(.borderless)
        if voice.active { Text(voice.phrase.isEmpty ? "Listening…" : voice.phrase) }
        if !voice.issue.isEmpty { Text(voice.issue).font(.caption) }
      } footer: {
        Text("Say “Coffee 120” or type it above. Review the amount and category.")
      }
      Section {
        if isSubscription {
          Toggle("Free trial", isOn: $trial)
        }
        DatePicker(
          isSubscription ? (trial ? "First charge" : "Next renewal") : plan ? "Next date" : "Date",
          selection: $date, in: dayDate("1900-01-01")!...,
          displayedComponents: .date)
        if isSubscription && trial {
          Text("Choose a future first charge date. No expense posts during the trial.").font(.caption)
        }
        Picker(item.type == .transfer ? "From" : "Account", selection: $item.account) {
          ForEach(s.db.accounts) { Text($0.name).tag($0.id) }
        }
        if item.type == .transfer {
          if let target {
            Picker("To", selection: Binding(get: { target }, set: { item.to = $0 })) {
              ForEach(others) { Text($0.name).tag($0.id) }
            }
          } else {
            Text("Add a second account for transfers.")
          }
        } else {
          Options(title: "Category", value: $item.cat, choices: s.db.choices(item.type))
        }
        if row == nil && payment == nil {
          Options(title: "Repeat", value: $frequency,
            choices: subscriptionMode ? Array(frequencies.dropFirst()) : frequencies)
          if frequency != "Once" {
            if !subscriptionMode && item.type == .expense {
              Toggle("Track as subscription", isOn: $trackSubscription)
            }
            Toggle("End date", isOn: $ends)
            if ends { DatePicker("Through", selection: $end, displayedComponents: .date) }
          }
          if recurring {
            Text(isSubscription
              ? "Artha records each charge when due. Manage it in More → Subscriptions."
              : "Due entries post when Artha is open. Manage future entries in More → Schedules.")
              .font(.caption)
          }
        }
      }
      Section {
        TextField("Hashtags", text: $tags).textInputAutocapitalization(.never)
        if parseTags(tags) == nil { Text("Use letters, numbers, hyphens or underscores.") }
        TextField("Note", text: $note, axis: .vertical)
        PhotosPicker(selection: $photo, matching: .images) {
          Label("Attach receipt", systemImage: "paperclip")
        }
        .task(id: photo) {
          guard let photo else { return }
          loading = true
          defer { loading = false }
          if let data = try? await photo.loadTransferable(type: Data.self),
            let img = UIImage(data: data),
            let small = await img.byPreparingThumbnail(ofSize: CGSize(width: 1200, height: 1200)),
            let jpeg = small.jpegData(compressionQuality: 0.68)
          {
            item.receipt = photoPrefix + jpeg.base64EncodedString()
          } else {
            s.error = "Couldn’t open that image."
          }
        }
        if loading { ProgressView() }
        if let receipt = item.receipt,
          let data = Data(base64Encoded: String(receipt.dropFirst(photoPrefix.count))),
          let img = UIImage(data: data)
        {
          Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: zoom ? 1200 : 140)
            .onTapGesture { zoom.toggle() }
          Button("Remove receipt") {
            photo = nil
            item.receipt = nil
          }
        }
      }
    }
    .onChange(of: voice.active) {
      if !voice.active && !voice.phrase.isEmpty {
        item.name = voice.phrase
        parse()
      }
    }
    .onDisappear { voice.stop() }
  }
  func parse() {
    let text = item.name.replacing(#/(\d),(?=\d)/#) { String($0.1) }
    guard let match = text.firstMatch(of: #/\d+(?:\.\d{1,2})?/#) else {
      s.error = "Include a number, like Coffee 120."
      return
    }
    amount = String(match.0)
    item.name =
      text.replacingCharacters(in: match.range, with: " ").replacing(
        #/(?i)\b(i|spent|paid|for|at|on|rupees?|rs|inr|dollars?)\b|[₹$]/#, with: " "
      ).clean
    if item.name.isEmpty { item.name = item.type.rawValue }
  }
}
