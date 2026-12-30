import CryptoKit
import Foundation
import Security

// Keep screenshots, raw OCR/SMS, account numbers and references out of storage.
struct UPIDraft: Codable, Identifiable {
  enum Direction: String, Codable { case debit, credit }
  let id: String
  let payee: String
  let amount: String
  let day: String
  let created: Date
  var sms: Direction? // Absent for existing screenshot drafts.

  var title: String {
    guard let sms else { return "UPI expense" }
    return sms == .credit ? "SMS credit" : "SMS debit"
  }

  enum ScanError: LocalizedError {
    case notPaid, unreadable, invalidSMS, storage
    var errorDescription: String? {
      switch self {
      case .notPaid: "This looks like an incoming, failed or incomplete payment. Share a successful outgoing payment instead."
      case .unreadable: "Couldn’t identify a payment. Try a clear screenshot showing the amount and payment status."
      case .invalidSMS: "Share one completed INR debit or credit alert, including the transaction amount. Don’t share OTPs or payment requests."
      case .storage: "Couldn’t access the private inbox. Unlock your iPhone and try again."
      }
    }
  }

  static func parse(_ text: String) throws -> Self {
    let lines = text.components(separatedBy: .newlines)
      .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    let flat = lines.joined(separator: " ")
    if flat.contains(#/(?i)\b(failed|pending|processing|declined|unsuccessful|refunded|reversed|received|credited|cancelled|collect request|payment request|in progress|not successful|not debited)\b/#) {
      throw ScanError.notPaid
    }
    guard flat.contains(#/(?i)\b(paid|sent|debited|successful|success|completed|transferred|payment done)\b/#)
    else { throw ScanError.unreadable }

    // Google Pay repeats the amount in a confirmation. Vision can misread
    // ₹ there too; don't treat R or ₴ as INR outside a UPI confirmation.
    var amountText = flat
    if flat.contains(#/(?i)\bUPI\b/#) {
      amountText = flat.replacing(#/(?i)\bpayment of [R₴](?=\s*[0-9][0-9,.]* completed\b)/#, with: "Payment of ₹")
    }
    var values = Set<String>()
    for match in amountText.matches(of: #/(?i)(?:₹|INR\b|Rs\.?)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)(?![0-9.,])/#) {
      let raw = String(match.1).replacingOccurrences(of: ",", with: "")
      if let n = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")),
        n > 0, n < 1_000_000_000_000 {
        values.insert(NSDecimalNumber(decimal: n).stringValue)
      }
    }
    // Multiple currency amounts may include a balance or cashback. Don't guess.
    let amount = values.count == 1 ? values.first! : ""
    var payee = ""
    for (i, line) in lines.enumerated() {
      guard let match = line.firstMatch(of: #/(?i)^(?:paid to|payment to|sent to|transferred to|to|payee|merchant)(?:\s*:\s*|\s+|$)(.*)/#)
      else { continue }
      let candidate = match.1.isEmpty ? lines.dropFirst(i + 1).first ?? "" : String(match.1)
      if !candidate.contains("@"), !candidate.contains("₹"),
        !candidate.contains(#/(?i)^(?:upi|transaction|bank|account|from)\b/#),
        candidate.contains(where: \.isLetter) {
        payee = String(candidate.prefix(60))
        break
      }
    }
    guard !values.isEmpty || !payee.isEmpty else { throw ScanError.unreadable }
    return Self(id: fingerprint(flat), payee: payee, amount: amount,
      day: paymentDay(flat), created: Date())
  }

  static func parseSMS(_ text: String) throws -> Self {
    guard text.utf8.count <= 4096 else { throw ScanError.invalidSMS }
    let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    guard !flat.contains(#/(?i)\b(?:otp|pin|one[- ]time|verification code|failed|unsuccessful|declined|pending|processing|cancelled|canceled|reversed|scheduled|due|request(?:ed)?|will be|to be|not (?:been )?(?:debited|credited|successful|processed|completed))\b/#)
    else { throw ScanError.invalidSMS }

    // Balance, available credit and fraud-reporting footers aren't transaction details.
    let footer = flat.firstMatch(of: #/(?i)\b(?:avl|avail(?:able)?|bal(?:ance)?|limit|not you|if (?:not|this)|call|sms|report|https?)\b/#)
    let body = String(flat[..<(footer?.range.lowerBound ?? flat.endIndex)])
    let debit = body.contains(#/(?i)\b(?:debited|spent|paid|sent|withdrawn|transferred|dr|card\b.{0,35}\bused (?:at|for))\b/#)
    let credit = body.contains(#/(?i)\b(?:credited|received|deposited|cr)\b/#)
    // Some banks describe both sides: "A/c ... debited ... and ... credited".
    let recipientCredit = body.contains(#/(?i)\bdebited\b.+(?:\band\b|;).+\bcredited\b/#)
    guard debit != credit || recipientCredit else { throw ScanError.invalidSMS }
    let direction: Direction = debit ? .debit : .credit
    let amounts = body.matches(of: #/(?i)(?:₹|\bINR|\bRs\.?)\s*((?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,2}(?:,[0-9]{2})+,[0-9]{3}|[0-9]+)(?:\.[0-9]{1,2})?)(?![0-9]|[.,][0-9])/#)
    guard amounts.count == 1,
      let n = Decimal(string: String(amounts[0].1).replacingOccurrences(of: ",", with: ""),
        locale: Locale(identifier: "en_US_POSIX")), n > 0, n < 1_000_000_000_000
    else { throw ScanError.invalidSMS }
    return Self(id: fingerprint(flat, sms: direction), payee: counterparty(body, direction),
      amount: NSDecimalNumber(decimal: n).stringValue, day: paymentDay(body),
      created: Date(), sms: direction)
  }

  private static func counterparty(_ body: String, _ direction: Direction) -> String {
    // Only propose a short name, never a VPA, card/account suffix or phone number.
    for match in body.matches(of: #/(?i)(?:\b(to|at|from|by|merchant)\b(?:\s*:\s*|\s+)|;\s*(?=[a-z &'-]{1,60}\s+credited\b))/#) {
      let prefix = match.1?.lowercased() ?? ""
      guard (direction == .credit) == (prefix == "from" || prefix == "by") else { continue }
      let rest = body[match.range.upperBound...]
      guard !rest.prefix(while: { !$0.isWhitespace }).contains("@") else { continue }
      let stop = rest.firstMatch(of: #/(?i)[,;:()|.\n]|\s+(?:on|at|via|using|through|for|ref(?:erence)?|upi|txn|utr|imps|neft|id|and|credited|debited|from|to|inr|rs|a\/c|ac|account|card|no)\b/#)
      let name = rest[..<(stop?.range.lowerBound ?? rest.endIndex)].trimmingCharacters(in: .whitespaces)
      guard name.count <= 60, name.first?.isLetter == true,
        name.allSatisfy({ $0.isLetter || " &'-".contains($0) }),
        !name.contains(#/(?i)\b(?:bank|account|card|upi|vpa|ac|your|xx+|ref|txn|inr|rs)\b/#)
      else { continue }
      return name
    }
    return ""
  }

  private static func fingerprint(_ flat: String, sms: Direction? = nil) -> String {
    let ref = flat.firstMatch(of: #/(?i)\b(?:upi\s*(?:transaction|txn|ref(?:erence)?)\s*(?:id|no\.?|number)?|utr|upi)\s*[:#-]?\s*([0-9]{12})\b/#)
    let source = ref.map { "ref:" + String($0.1) } ?? (sms == nil ? "ocr:" : "sms:") + flat.lowercased()
    let fingerprint = SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
    return (sms == .credit ? "credit-" : "upi-") + fingerprint
  }

  private static func paymentDay(_ text: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_GB_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.isLenient = false
    guard let match = text.firstMatch(of: #/(?i)\b(?:\d{4}-\d{2}-\d{2}|\d{1,2}[/-]\d{1,2}[/-](?:\d{4}|\d{2})|\d{1,2}[- /]?[a-z]{3,9},?[- /]?(?:\d{4}|\d{2})|[a-z]{3,9}\s+\d{1,2},?\s+\d{4})\b/#)
    else { return "" }
    let raw = String(match.0).replacingOccurrences(of: ",", with: "")
      .replacingOccurrences(of: "/", with: "-")
    formatter.twoDigitStartDate = Date(timeIntervalSince1970: 946684800)
    for format in ["yyyy-MM-dd", "d-M-yyyy", "d MMM yyyy", "MMM d yyyy", "d-MMM-yyyy", "dMMMyyyy",
      "d-M-yy", "d MMM yy", "d-MMM-yy", "dMMMyy"] {
      formatter.dateFormat = format
      if let date = formatter.date(from: raw), formatter.calendar.component(.year, from: date) >= 1900 {
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
      }
    }
    return ""
  }
}

// The app can read the extension's default access group, not vice versa.
// Each draft is its own device-only item, so concurrent shares can't overwrite a queue.
enum UPIInbox {
  private static var query: [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "Artha.UPI.inbox"]
  }
  static func enqueue(_ draft: UPIDraft) throws {
    var item = query
    // Pasting in the app and sharing via the extension must use the same
    // access group so a repeated alert hits the same Keychain item.
    if let base = Bundle.main.object(forInfoDictionaryKey: "WidgetKeychainBase") as? String,
      !base.isEmpty {
      item[kSecAttrAccessGroup as String] = base + ".Share"
    }
    item[kSecAttrAccount as String] = draft.id
    item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    item[kSecValueData as String] = try JSONEncoder().encode(draft)
    let result = SecItemAdd(item as CFDictionary, nil)
    guard result == errSecSuccess || result == errSecDuplicateItem else { throw UPIDraft.ScanError.storage }
  }
  private static func matches() throws -> [[String: Any]] {
    var q = query
    q[kSecReturnAttributes as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitAll
    var items: CFTypeRef?
    let result = SecItemCopyMatching(q as CFDictionary, &items)
    if result == errSecItemNotFound { return [] }
    guard result == errSecSuccess, let attributes = items as? [[String: Any]] else {
      throw UPIDraft.ScanError.storage
    }
    return attributes
  }
  static func count() throws -> Int { try matches().count }
  static func pending() throws -> [UPIDraft] {
    // Password items require a separate data query per match.
    return try matches().map { item -> UPIDraft in
      var single = query
      single[kSecAttrAccount as String] = item[kSecAttrAccount as String]
      single[kSecReturnData as String] = true
      var value: CFTypeRef?
      guard SecItemCopyMatching(single as CFDictionary, &value) == errSecSuccess,
        let bytes = value as? Data else { throw UPIDraft.ScanError.storage }
      return try JSONDecoder().decode(UPIDraft.self, from: bytes)
    }.sorted { $0.created < $1.created }
  }
  static func remove(_ draft: UPIDraft) throws {
    var q = query
    q[kSecAttrAccount as String] = draft.id
    let result = SecItemDelete(q as CFDictionary)
    guard result == errSecSuccess || result == errSecItemNotFound else { throw UPIDraft.ScanError.storage }
  }
}
