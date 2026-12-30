import CryptoKit
import Foundation
import Security

// Keep the screenshot, raw OCR, UPI handles and payment references out of storage.
struct UPIDraft: Codable, Identifiable {
  let id: String
  let payee: String
  let amount: String
  let day: String
  let created: Date

  enum ScanError: LocalizedError {
    case notPaid, unreadable, storage
    var errorDescription: String? {
      switch self {
      case .notPaid: "This looks like an incoming, failed or incomplete payment. Share a successful outgoing payment instead."
      case .unreadable: "Couldn’t identify a payment. Try a clear screenshot showing the amount and payment status."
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
    let ref = flat.firstMatch(of: #/(?i)\b(?:upi\s*(?:transaction|txn|ref(?:erence)?)\s*(?:id|no\.?|number)?|utr)\s*[:#-]?\s*([0-9]{12})\b/#)
    let source = ref.map { "ref:" + String($0.1) } ?? "ocr:" + flat.lowercased()
    let fingerprint = SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
    return Self(id: "upi-" + fingerprint, payee: payee, amount: amount,
      day: paymentDay(flat), created: Date())
  }

  private static func paymentDay(_ text: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_GB_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.isLenient = false
    guard let match = text.firstMatch(of: #/(?i)\b(?:\d{4}-\d{2}-\d{2}|\d{1,2}[/-]\d{1,2}[/-]\d{4}|\d{1,2}\s+[a-z]{3,9},?\s+\d{4}|[a-z]{3,9}\s+\d{1,2},?\s+\d{4})\b/#)
    else { return "" }
    let raw = String(match.0).replacingOccurrences(of: ",", with: "")
      .replacingOccurrences(of: "/", with: "-")
    for format in ["yyyy-MM-dd", "d-M-yyyy", "d MMM yyyy", "MMM d yyyy"] {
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
