import CryptoKit
import Foundation
import Security

enum KeyStore {
  static func query(_ id: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "Artha.local",
      kSecAttrAccount as String: id,
    ]
  }
  static func put(_ id: String, _ data: Data) throws {
    var q = query(id)
    q[kSecValueData as String] = data
    q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else {
      throw CocoaError(.fileWriteUnknown)
    }
  }
  static func get(_ id: String) throws -> Data {
    var q = query(id)
    q[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data
    else { throw CocoaError(.fileReadUnknown) }
    return data
  }
  static func remove(_ id: String) { SecItemDelete(query(id) as CFDictionary) }
}

struct Vault: Codable {
  let version: Int
  let iv: Data
  let data: Data
  init(_ ledger: Ledger, version: Int, key: Data) throws {
    self.version = version
    let box = try AES.GCM.seal(JSONEncoder().encode(ledger), using: SymmetricKey(data: key))
    iv = Data(box.nonce)
    data = box.ciphertext + box.tag
  }
  func open(_ key: Data) throws -> Ledger {
    guard data.count > 16, iv.count == 12, version > 0, version < Int.max else {
      throw URLError(.cannotDecodeContentData)
    }
    let box = try AES.GCM.SealedBox(
      nonce: AES.GCM.Nonce(data: iv), ciphertext: data.dropLast(16), tag: data.suffix(16))
    return try Ledger.read(AES.GCM.open(box, using: SymmetricKey(data: key)))
  }
}
final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
struct Mac {
  let endpoint: URL
  let key: Data
  init(_ address: String, _ key: Data) throws {
    guard let url = URL(string: address.clean), url.scheme?.lowercased() == "https",
      url.host != nil, url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
      url.path.isEmpty || url.path == "/", key.count == 32
    else { throw URLError(.badURL) }
    endpoint = url.appending(path: "vault")
    self.key = key
  }
  func request(_ version: Int, upload: Ledger? = nil) async throws -> (Int, Data, Bool) {
    var req = URLRequest(
      url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
    req.setValue(
      Data(SHA256.hash(data: key)).base64EncodedString(), forHTTPHeaderField: "X-Artha-Vault")
    if version > 0 { req.setValue(String(version), forHTTPHeaderField: "X-Artha-Version") }
    if let upload {
      req.httpMethod = "PUT"
      req.httpBody = try JSONEncoder().encode(Vault(upload, version: version, key: key))
    }
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let (data, res) = try await session.data(for: req, delegate: NoRedirect())
    guard let response = res as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    return (
      response.statusCode, data, response.value(forHTTPHeaderField: "X-Artha-Backup") == "failed"
    )
  }
}

#if os(iOS)
  extension Store {
    func disconnect() {
      guard !busy, let pair = state.pair else { return }
      do {
        try persist(Snapshot(ledger: db))
        KeyStore.remove(pair.keyID)
        status = "On this iPhone"
        conflict = false
      } catch { self.error = "Couldn’t disconnect." }
    }
    // The local snapshot stores the base version and dirty bit atomically with the ledger.
    // An in-flight request must never replace a newer edit or a different workspace.
    func sync(join: (String, String)? = nil, replace: Bool = false, manual: Bool = false) async {
      guard !busy, !demo, !locked, ready, modal == nil, state.pair != nil || join != nil,
        !conflict || replace
      else { return }
      let base = revision
      var pair =
        state.pair ?? Pair(server: join?.0.clean ?? "", keyID: UUID().uuidString, version: 0)
      busy = true
      defer { busy = false }
      do {
        let key: Data
        if let join {
          guard let raw = Data(base64Encoded: join.1.clean) else { throw URLError(.badURL) }
          key = raw
        } else {
          key = try KeyStore.get(pair.keyID)
        }
        let mac = try Mac(pair.server, key)
        let (code, data, _) = try await mac.request(replace ? 0 : pair.version)
        guard revision == base, !locked, modal == nil else { return }
        if code == 200 {
          let v = try JSONDecoder().decode(Vault.self, from: data)
          let remote = try v.open(key)
          if !replace && (pair.dirty || v.version <= pair.version) {
            conflict = true
            status = "Sync paused · Review changes"
            return
          }
          pair.version = v.version
          pair.dirty = false
          if join != nil { try KeyStore.put(pair.keyID, key) }
          do { try persist(Snapshot(ledger: remote, pair: pair)) } catch {
            if join != nil { KeyStore.remove(pair.keyID) }
            throw error
          }
          conflict = false
          filter = Filters()
        } else if code == 304 && pair.version > 0 && !replace {
          if pair.dirty {
            let (result, _, warning) = try await mac.request(pair.version, upload: db)
            guard state.pair?.keyID == pair.keyID else { return }
            if result == 409 {
              conflict = true
              status = "Sync paused · Review changes"
              return
            }
            guard result == 204 else { throw URLError(.badServerResponse) }
            pair.version += 1
            pair.dirty = revision != base
            try persist(Snapshot(ledger: db, pair: pair))
            if warning { self.error = "Mac saved the ledger but its automatic backup failed." }
          }
        } else {
          throw URLError(.badServerResponse)
        }
        status = pair.dirty ? "Pending" : "Synced with Mac"
        if db.schedules.contains(where: { !$0.paused && $0.next <= Date().ledgerDay }) {
          update { _ in }
        }
      } catch {
        guard base == revision else { return }
        status =
          state.pair == nil
          ? "On this iPhone" : pair.dirty ? "Offline · Pending" : "Offline · Local copy"
        if manual || replace {
          self.error =
            "Couldn’t sync. Check the trusted HTTPS address, Mac server and pairing code. Your iPhone copy was kept."
        }
      }
    }
  }
#endif
