import Foundation
import Security
import WidgetKit

// The Share extension can update the count but cannot read the summary.
// The widget has no access to the ledger, the PIN or individual UPI drafts.
enum WidgetCache: String {
  case summary = "Widgets"
  case inbox = "WidgetCount"

  private var query: [String: Any]? {
    guard let base = Bundle.main.object(forInfoDictionaryKey: "WidgetKeychainBase") as? String,
      !base.isEmpty else { return nil }
    return [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccessGroup as String: base + "." + rawValue,
      kSecAttrService as String: "Artha.widget",
      kSecAttrAccount as String: rawValue,
    ]
  }

  func read<T: Decodable>(_ type: T.Type) -> T? {
    guard var request = query else { return nil }
    request[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data else { return nil }
    return try? JSONDecoder().decode(type, from: data)
  }

  @discardableResult func publish<T: Codable & Equatable>(_ value: T) -> Bool {
    if read(T.self) == value { return true }
    guard let key = query, let data = try? JSONEncoder().encode(value) else { return false }
    let changes: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: self == .inbox
        ? kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly : kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
    ]
    var result = SecItemUpdate(key as CFDictionary, changes as CFDictionary)
    if result == errSecItemNotFound {
      result = SecItemAdd(key.merging(changes) { _, new in new } as CFDictionary, nil)
    }
    if result != errSecSuccess && self == .summary {
      // Avoid retaining an older, unmasked summary if protection changes.
      SecItemDelete(key as CFDictionary)
    }
    WidgetCenter.shared.reloadAllTimelines()
    return result == errSecSuccess
  }
}
