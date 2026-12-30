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

  enum PairingError: Error {
    case malformedCode, rejected, wrongServer, unreadableLedger
  }

  static func pairingKey(_ code: String) throws -> Data {
    var text = code.filter { !$0.isWhitespace }
    if text.count == 43 { text += "=" }
    guard let data = Data(base64Encoded: text), data.count == 32,
      data.base64EncodedString() == text
    else { throw PairingError.malformedCode }
    return data
  }

  static func guidance(_ error: Error) -> String {
    switch error {
    case PairingError.malformedCode:
      return "Incomplete or invalid pairing code. Copy the full code from Show pairing code in Mac Settings."
    case PairingError.rejected:
      return "The server refused pairing. Use the iPhone sync URL from Start Artha Phone, copy the current Mac pairing code and check that the clocks are within two minutes."
    case PairingError.wrongServer:
      return "No Artha pairing service at this address. Restart Start Artha Phone on the Mac and use its iPhone sync URL."
    case PairingError.unreadableLedger:
      return "The Mac was verified, but Artha couldn’t read its ledger. Check that both apps are up to date."
    case URLError.badURL:
      return "Enter the iPhone sync URL printed on the Mac, including the port. On a physical iPhone, localhost and 127.0.0.1 refer to the phone."
    case URLError.notConnectedToInternet, URLError.dataNotAllowed:
      return "Check Wi-Fi and enable Artha in Settings → Privacy & Security → Local Network on your iPhone. Then try again."
    case URLError.cannotConnectToHost, URLError.cannotFindHost, URLError.timedOut, URLError.networkConnectionLost:
      return "Can’t reach the Mac. Open the same URL in Safari on this iPhone. Check the Wi-Fi, Mac server and Artha’s Local Network permission."
    case URLError.appTransportSecurityRequiresSecureConnection:
      return "iOS blocked this connection. Use the current Artha build and the private Wi-Fi IP printed by the launcher, or trusted HTTPS."
    case URLError.userAuthenticationRequired:
      return "The response could not be authenticated. Verify the Mac address and pairing code before retrying."
    default:
      let detail = error as NSError
      return "Sync failed (\(detail.domain) \(detail.code)). Check the server and retry."
    }
  }

  // No host names, alternate numeric spellings or public addresses over HTTP.
  static func privateIPv4(_ host: String) -> Bool {
    #if os(macOS) || targetEnvironment(simulator)
      if host == "127.0.0.1" { return true }
    #endif
    let parts = host.components(separatedBy: ".")
    let bytes = parts.compactMap { UInt8($0) }
    guard bytes.count == 4, bytes.map({ String($0) }) == parts else { return false }
    return bytes[0] == 10 || (bytes[0] == 172 && (16...31).contains(bytes[1]))
      || (bytes[0] == 192 && bytes[1] == 168)
  }

  init(_ address: String, _ key: Data) throws {
    let address = address.clean.contains("://") ? address.clean : "http://" + address.clean
    guard let url = URL(string: address.clean), let host = url.host, !host.isEmpty,
      url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
      url.path.isEmpty || url.path == "/", key.count == 32,
      url.port.map({ (1...65535).contains($0) }) ?? true
    else { throw URLError(.badURL) }
    let http = url.scheme?.lowercased() == "http"
    if http {
      let origin = "http://" + host + (url.port.map { ":\($0)" } ?? "")
      guard Self.privateIPv4(host), [origin, origin + "/"].contains(address.clean.lowercased())
      else { throw URLError(.badURL) }
    } else if url.scheme?.lowercased() != "https" {
      throw URLError(.badURL)
    }
    endpoint = url
    self.key = key
  }

  // Authenticate the exact body, operation and revision. Each response is
  // bound to one request, including empty acknowledgements and backup status.
  private func signature(_ fields: [String], _ body: Data) -> HMAC<SHA256> {
    let signing = HKDF<SHA256>.deriveKey(
      inputKeyMaterial: SymmetricKey(data: key),
      info: Data("Artha phone v1".utf8), outputByteCount: 32)
    var mac = HMAC<SHA256>(key: signing)
    mac.update(data: Data((fields.joined(separator: "\n") + "\n").utf8))
    mac.update(data: body)
    return mac
  }

  func request(_ version: Int, upload: Ledger? = nil, pairing: Bool = false) async throws -> (
    Int, Data, Bool
  ) {
    let signed = pairing || endpoint.scheme?.lowercased() == "http"
    var req = URLRequest(
      url: endpoint.appending(path: signed ? "phone" : "vault"),
      cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
    if let upload {
      req.httpMethod = "PUT"
      req.httpBody = try JSONEncoder().encode(Vault(upload, version: version, key: key))
    }
    var proof = ""
    if signed {
      let nonce = "\(Int(Date().timeIntervalSince1970)):\(UUID().uuidString)"
      let action = pairing && upload != nil ? "seed" : "sync"
      proof = Data(
        signature(
          ["request", req.httpMethod ?? "GET", action, nonce, String(version)],
          req.httpBody ?? Data()
        ).finalize()
      ).base64EncodedString()
      req.setValue(nonce, forHTTPHeaderField: "X-Artha-Nonce")
      req.setValue(action, forHTTPHeaderField: "X-Artha-Action")
      req.setValue(proof, forHTTPHeaderField: "X-Artha-Signature")
    } else {
      req.setValue(
        Data(SHA256.hash(data: key)).base64EncodedString(), forHTTPHeaderField: "X-Artha-Vault")
    }
    req.setValue(String(version), forHTTPHeaderField: "X-Artha-Version")
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpShouldSetCookies = false
    if endpoint.scheme?.lowercased() == "http" { configuration.allowsCellularAccess = false }
    let session = URLSession(configuration: configuration)
    defer { session.finishTasksAndInvalidate() }
    let (data, res) = try await session.data(for: req, delegate: NoRedirect())
    guard let response = res as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    let warning = response.value(forHTTPHeaderField: "X-Artha-Backup") ?? ""
    if signed {
      if response.statusCode == 403 { throw PairingError.rejected }
      if response.statusCode == 404 { throw PairingError.wrongServer }
      let expected = signature(["response", proof, String(response.statusCode), warning], data)
        .finalize()
      guard let header = response.value(forHTTPHeaderField: "X-Artha-Signature"),
        let actual = Data(base64Encoded: header), expected == actual
      else { throw URLError(.userAuthenticationRequired) }
    }
    return (response.statusCode, data, warning == "failed")
  }

  func preview() async throws -> (version: Int, count: Int) {
    let (status, data, _) = try await request(0, pairing: true)
    if status == 204 { return (0, 0) }
    guard status == 200 else { throw URLError(.badServerResponse) }
    do {
      let vault = try JSONDecoder().decode(Vault.self, from: data)
      return (vault.version, try vault.open(key).rows.count)
    } catch { throw PairingError.unreadableLedger }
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
    // Only replace the Mac revision the user actually reviewed. Never
    // install the preview on the phone, even if an upload fails.
    func seedMac(_ mac: Mac, version: Int) async {
      guard state.pair == nil, !busy, !demo, !locked, ready, modal == nil else { return }
      busy = true
      defer { busy = false }
      let base = revision
      var pair = Pair(
        server: mac.endpoint.absoluteString, keyID: UUID().uuidString, version: version + 1)
      do {
        try KeyStore.put(pair.keyID, mac.key)
        let (result, _, warning) = try await mac.request(version, upload: db, pairing: true)
        guard result == 204 else {
          KeyStore.remove(pair.keyID)
          error =
            result == 409
            ? "Mac records changed. Review the latest copy before trying again."
            : "The Mac could not back up or save your ledger. Your iPhone records are unchanged."
          return
        }
        pair.dirty = revision != base
        try persist(Snapshot(ledger: db, pair: pair))
        conflict = false
        status = pair.dirty ? "Saved locally · Pending" : "Synced with Mac"
        if warning { error = "Mac saved the ledger but its automatic backup failed." }
      } catch {
        KeyStore.remove(pair.keyID)
        self.error =
          "Couldn’t confirm pairing. Your iPhone records were kept. Check the Mac before retrying."
      }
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
          key = try Mac.pairingKey(join.1)
        } else {
          key = try KeyStore.get(pair.keyID)
        }
        let mac = try Mac(pair.server, key)
        pair.server = mac.endpoint.absoluteString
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
          self.error = Mac.guidance(error) + " Your iPhone copy was kept."
        }
      }
    }
  }
#endif
