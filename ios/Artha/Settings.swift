import CommonCrypto
import LocalAuthentication
import SwiftUI

enum Lock {
  static var enabled: Bool { UserDefaults.standard.bool(forKey: "locked") }
  static func digest(_ pin: String, _ salt: Data) -> Data {
    var out = Data(count: 32)
    let status = out.withUnsafeMutableBytes { buf in
      salt.withUnsafeBytes { saltBuf in
        CCKeyDerivationPBKDF(
          CCPBKDFAlgorithm(kCCPBKDF2), pin, pin.utf8.count,
          saltBuf.bindMemory(to: UInt8.self).baseAddress, salt.count,
          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600000,
          buf.bindMemory(to: UInt8.self).baseAddress, 32)
      }
    }
    return status == kCCSuccess ? out : Data()
  }
  static func matches(_ pin: String) -> Bool {
    guard let data = try? KeyStore.get("pin"), data.count == 48 else { return false }
    return digest(pin, Data(data.prefix(16))) == Data(data.suffix(32))
  }
}
struct Unlock: View {
  @EnvironmentObject var s: Store
  @State var pin = ""
  @State var message = ""
  @State var attempts = 0
  @State var blocked = false
  func unlock() {
    s.locked = false
    s.refresh()
  }
  var body: some View {
    VStack(spacing: 22) {
      Image(systemName: "lock.fill").font(.largeTitle)
      Text("Artha is locked").font(.title)
      SecureField("PIN", text: $pin).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
      Button("Unlock") {
        if Lock.matches(pin) {
          unlock()
        } else {
          pin = ""
          attempts += 1
          message = "Incorrect PIN."
          if attempts >= 5 {
            blocked = true
            message = "Try again in 30 seconds."
            Task {
              try? await Task.sleep(for: .seconds(30))
              blocked = false
              message = ""
            }
          }
        }
      }.disabled(blocked || pin.isEmpty).buttonStyle(.borderedProminent)
      if UserDefaults.standard.bool(forKey: "bio") {
        Button("Use biometrics") {
          Task {
            if (try? await LAContext().evaluatePolicy(
              .deviceOwnerAuthenticationWithBiometrics, localizedReason: "Unlock Artha")) == true
            {
              unlock()
            } else {
              message = "Use your PIN."
            }
          }
        }
      }
      Text(message)
    }.padding(40)
  }
}
struct Privacy: View {
  @EnvironmentObject var s: Store
  @AppStorage("locked") var enabled = false
  @AppStorage("bio") var bio = false
  @State var pin = ""
  @State var repeatPIN = ""
  @State var useBio = false
  @Environment(\.dismiss) var dismiss
  var body: some View {
    Form {
      Section("Screen lock") {
        SecureField(enabled ? "Current PIN" : "Choose PIN", text: $pin).keyboardType(.numberPad)
        if !enabled {
          SecureField("Confirm PIN", text: $repeatPIN).keyboardType(.numberPad)
          Toggle("Allow Face ID or Touch ID", isOn: $useBio)
        }
        Button(enabled ? "Disable lock" : "Enable lock") {
          if enabled {
            guard Lock.matches(pin) else {
              s.error = "Incorrect PIN."
              return
            }
            enabled = false
            bio = false
            KeyStore.remove("pin")
          } else {
            guard pin == repeatPIN, (6...12).contains(pin.count),
              pin.utf8.allSatisfy({ (48...57).contains($0) })
            else {
              s.error = "Enter the same 6–12 digits twice."
              return
            }
            let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
            let hash = Lock.digest(pin, salt)
            guard hash.count == 32 else { return }
            do {
              KeyStore.remove("pin")
              try KeyStore.put("pin", salt + hash)
              bio = useBio
              enabled = true
            } catch {
              s.error = "Couldn’t save your PIN."
              return
            }
          }
          dismiss()
        }
        if enabled { Button("Lock now") { s.locked = true } }
      }
      Text(
        "Locks when Artha goes into the background. Keep a private backup and remember your PIN. The screen lock does not encrypt exports."
      )
    }.navigationTitle("Privacy")
  }
}

struct SettingsRows: View {
  @EnvironmentObject var s: Store
  @AppStorage("appearance") var appearance = "System"
  @State var export = false
  @State var backup: Export?
  @State var importing = false
  @State var restore: Ledger?
  var body: some View {
    Section("Workspace") {
      Button(s.demo ? "Switch to personal" : "Explore demo") { s.open(!s.demo) }.disabled(s.busy)
      Options(
        title: "Display currency",
        value: Binding(get: { s.db.currency }, set: { v in s.update { $0.currency = v } }),
        choices: currencies)
      Text("Currency changes labels only. Amounts stay the same.").font(.caption)
      Options(title: "Appearance", value: $appearance, choices: ["System", "Light", "Dark"])
      NavigationLink {
        Privacy()
      } label: {
        Label("App lock", systemImage: "lock")
      }
    }
    Section("Sync & backups") {
      if !s.demo {
        NavigationLink {
          Pairing()
        } label: {
          Label(s.status, systemImage: "arrow.triangle.2.circlepath")
        }
      }
      Button("Export backup", systemImage: "square.and.arrow.up") {
        do {
          backup = Export(try JSONEncoder().encode(s.db))
          export = true
        } catch { s.error = "Couldn’t prepare backup." }
      }
      Button("Restore backup", systemImage: "square.and.arrow.down") { importing = true }.disabled(
        s.busy)
      Text("JSON and CSV exports are unencrypted. Keep them private.").font(.footnote)
    }
    .fileExporter(
      isPresented: $export, document: backup, contentType: .json,
      defaultFilename: "Artha " + Date().ledgerDay
    ) { result in
      backup = nil
      if case .failure = result { s.error = "Couldn’t export backup." }
    }
    .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
      guard case .success(let url) = result else { return }
      let access = url.startAccessingSecurityScopedResource()
      defer { if access { url.stopAccessingSecurityScopedResource() } }
      do { restore = try Ledger.read(Data(contentsOf: url)) } catch {
        s.error = "Choose a valid Artha JSON backup."
      }
    }
    .confirmationDialog(
      "Replace the \(s.demo ? "demo":"personal") ledger?",
      isPresented: Binding(get: { restore != nil }, set: { if !$0 { restore = nil } }),
      titleVisibility: .visible, presenting: restore
    ) { db in
      Button("Replace ledger", role: .destructive) {
        if s.update({ $0 = db }) {
          s.filter = Filters()
          s.page = .home
        }
      }
    } message: { db in
      Text(
        "Load \(db.accounts.count) accounts and \(db.rows.count) transactions. This replaces current records"
          + (s.state.pair == nil ? "." : " and syncs them to your Mac."))
    }
  }
}
struct Pairing: View {
  @EnvironmentObject var s: Store
  @State var address = ""
  @State var code = ""
  @State var confirm = false
  @State var disconnect = false
  @State var reveal = false
  var body: some View {
    Form {
      Section("Mac database") {
        Text(s.status)
        if let p = s.state.pair {
          Text(p.server)
          if s.conflict {
            Button("Review Mac replacement") { confirm = true }
          } else {
            Button("Sync now") { Task { await s.sync(manual: true) } }
          }
          if reveal, let key = try? KeyStore.get(p.keyID) {
            Text(key.base64EncodedString()).textSelection(.enabled).privacySensitive()
          }
          Button(reveal ? "Hide pairing code" : "Show pairing code") { reveal.toggle() }
          Button("Disconnect", role: .destructive) { disconnect = true }
        } else {
          TextField("https://your-mac:4443", text: $address).keyboardType(.URL)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
          SecureField("Pairing code", text: $code)
          Button("Connect") { confirm = true }.disabled(address.isEmpty || code.isEmpty)
        }
        if s.busy { ProgressView() }
      }.disabled(s.busy)
      Text(
        "Use a trusted HTTPS server on your network. Get the code from the Mac’s Sync & backups screen. Keep it private. Artha syncs on save, on return and every 30 seconds while open."
      )
    }
    .navigationTitle("Mac sync")
    .confirmationDialog(
      "Replace iPhone records with the Mac ledger?", isPresented: $confirm,
      titleVisibility: .visible
    ) {
      Button("Load Mac ledger", role: .destructive) {
        let join = s.state.pair == nil ? (address, code) : nil
        Task {
          await s.sync(join: join, replace: true, manual: true)
          code = ""
        }
      }
    } message: {
      Text("Export a backup first. Local records won’t be merged.")
    }
    .confirmationDialog(
      "Keep this copy and stop syncing?", isPresented: $disconnect, titleVisibility: .visible
    ) { Button("Disconnect", role: .destructive) { s.disconnect() } }
  }
}
