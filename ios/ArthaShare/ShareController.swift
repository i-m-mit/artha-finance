import SwiftUI
import UniformTypeIdentifiers
import Vision

final class ShareController: UIViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
    let providers = items.flatMap { $0.attachments ?? [] }
    let image = providers.first {
      $0.hasItemConformingToTypeIdentifier(UTType.image.identifier)
    }
    let text = providers.first { $0.canLoadObject(ofClass: NSString.self) }
    let content = items.compactMap { $0.attributedContentText?.string }.first
    let host = UIHostingController(rootView: SharePayment(image: image, text: text, content: content) { [weak self] saved in
      if saved {
        self?.extensionContext?.completeRequest(returningItems: nil)
      } else {
        self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
      }
    })
    addChild(host)
    host.view.frame = view.bounds
    host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(host.view)
    host.didMove(toParent: self)
  }
}

private struct SharePayment: View {
  let image: NSItemProvider?
  let text: NSItemProvider?
  let content: String?
  let finish: (Bool) -> Void
  @State private var draft: UPIDraft?
  @State private var issue = ""

  var body: some View {
    NavigationStack {
      Form {
        if !issue.isEmpty {
          Text(issue)
        } else if let draft {
          Section(draft.title) {
            LabeledContent(draft.sms == .credit ? "Received from" : "Paid to",
              value: draft.payee.isEmpty ? "Check in Artha" : draft.payee)
            LabeledContent("Amount", value: draft.amount.isEmpty ? "Check in Artha" : "₹" + draft.amount)
            LabeledContent("Date", value: draft.day.isEmpty ? "Check in Artha" : draft.day)
          }
          Section {
            Button("Send to Artha") {
              do {
                try UPIInbox.enqueue(draft)
                if let count = try? UPIInbox.count() { WidgetCache.inbox.publish(count) }
                finish(true)
              } catch { issue = error.localizedDescription }
            }
          } footer: {
            Text("Open Artha to review the account and category, then save. The original message or screenshot isn’t stored.")
          }
        } else {
          ProgressView("Reading payment on this iPhone…")
        }
      }
      .navigationTitle("Artha").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { finish(false) } }
      }
    }
    .task {
      guard let image else {
        if let text {
          text.loadObject(ofClass: NSString.self) { value, _ in
            DispatchQueue.main.async { readSMS(value as? String ?? content) }
          }
        } else {
          readSMS(content)
        }
        return
      }
      image.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
        // NSItemProvider calls this completion on a background queue.
        do {
          guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil),
            let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, [
              kCGImageSourceCreateThumbnailFromImageAlways: true,
              kCGImageSourceCreateThumbnailWithTransform: true,
              kCGImageSourceThumbnailMaxPixelSize: 2400,
            ] as CFDictionary)
          else { throw UPIDraft.ScanError.unreadable }
          let request = VNRecognizeTextRequest()
          request.recognitionLevel = .accurate
          request.usesLanguageCorrection = false
          request.recognitionLanguages = ["en-US"]
          try VNImageRequestHandler(cgImage: picture).perform([request])
          let lines = request.results?.compactMap { observation -> String? in
            guard let line = observation.topCandidates(1).first?.string else { return nil }
            // Vision can read ₹ as 7, ₴ or R. Verify the glyph before
            // replacing it so a real leading 7 is never stripped by text alone.
            if line.wholeMatch(of: #/[7₴R]\s*\d[\d,]*(?:\.\d{1,2})?/#) != nil,
              hasRupeeBars(picture, observation.boundingBox) {
              return "₹" + line.dropFirst()
            }
            return line
          } ?? []
          let payment = try UPIDraft.parse(lines.joined(separator: "\n"))
          DispatchQueue.main.async { draft = payment }
        } catch {
          DispatchQueue.main.async { issue = error.localizedDescription }
        }
      }
    }
  }

  private func readSMS(_ message: String?) {
    do { draft = try UPIDraft.parseSMS(message ?? "") }
    catch { issue = error.localizedDescription }
  }
}

// Inspect only the leading glyph of an otherwise numeric line. In either
// theme ₹ has two broad horizontal strokes above the diagonal; 7 has one.
private func hasRupeeBars(_ image: CGImage, _ box: CGRect) -> Bool {
  let rect = VNImageRectForNormalizedRect(box, image.width, image.height)
  let crop = CGRect(x: rect.minX, y: CGFloat(image.height) - rect.maxY,
    width: min(rect.width, rect.height), height: rect.height).integral
  guard let glyph = image.cropping(to: crop), glyph.width >= 10, glyph.height >= 14 else { return false }
  let w = glyph.width, h = glyph.height
  var pixels = [UInt8](repeating: 0, count: w * h)
  return pixels.withUnsafeMutableBytes { bytes in
    guard let context = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
      bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return false }
    context.draw(glyph, in: CGRect(x: 0, y: 0, width: w, height: h))
    guard let low = bytes.min(), let high = bytes.max(), Int(high) - Int(low) > 60 else { return false }
    let middle = (Int(low) + Int(high)) / 2
    let darkInk = bytes.filter { Int($0) < middle }.count < bytes.count / 2
    func ink(_ x: Int, _ y: Int) -> Bool { (Int(bytes[y*w+x]) < middle) == darkInk }
    let columns = (0..<w).map { x in (0..<h).contains { ink(x, $0) } }
    guard let start = columns.firstIndex(of: true) else { return false }
    let end = columns[start...].firstIndex(of: false) ?? w
    guard end - start > h / 4 else { return false }
    var bands = 0, inBar = false
    for y in 0..<(h * 3 / 5) {
      let broad = (start..<end).filter { ink($0, y) }.count * 4 >= (end - start) * 3
      if broad && !inBar { bands += 1 }
      inBar = broad
    }
    return bands == 2
  }
}
