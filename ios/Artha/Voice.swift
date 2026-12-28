import AVFAudio
import Speech
import SwiftUI

// Audio stays on the phone. Keyboard dictation is available when a local model isn't installed.
@MainActor final class Voice: ObservableObject {
  @Published var active = false
  @Published var phrase = ""
  @Published var issue = ""
  private let engine = AVAudioEngine()
  private var task: SFSpeechRecognitionTask?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var timeout: Task<Void, Never>?
  private var generation = UUID()
  func start(_ currency: String) async {
    guard !active else { return }
    let id = UUID()
    generation = id
    active = true
    phrase = ""
    issue = ""
    let locale = Locale(identifier: currency == "INR" ? "en-IN" : "en-US")
    guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable,
      recognizer.supportsOnDeviceRecognition
    else {
      fail()
      return
    }
    let auth = await withCheckedContinuation { c in
      SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
    }
    guard generation == id else { return }
    guard auth == .authorized, await AVAudioApplication.requestRecordPermission() else {
      fail()
      return
    }
    guard generation == id else { return }
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.record, mode: .measurement)
      try session.setActive(true)
      let input = engine.inputNode
      let format = input.outputFormat(forBus: 0)
      guard format.sampleRate > 0, format.channelCount > 0 else {
        fail()
        return
      }
      let audio = SFSpeechAudioBufferRecognitionRequest()
      audio.requiresOnDeviceRecognition = true
      audio.shouldReportPartialResults = true
      input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
        audio.append(buffer)
      }
      request = audio
      try engine.start()
      task = recognizer.recognitionTask(with: audio) { [weak self] result, error in
        let text = result?.bestTranscription.formattedString
        let done = result?.isFinal == true || error != nil
        Task { @MainActor in
          guard let self, self.generation == id else { return }
          if let text { self.phrase = text }
          if done { self.stop() }
        }
      }
      timeout = Task {
        try? await Task.sleep(for: .seconds(10))
        if generation == id { stop() }
      }
    } catch { fail() }
  }
  func fail() {
    issue = "Voice unavailable. Use keyboard dictation or type a description and amount."
    stop()
  }
  func stop() {
    guard active else { return }
    generation = UUID()
    timeout?.cancel()
    timeout = nil
    if request != nil {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
      request?.endAudio()
      request = nil
    }
    task?.cancel()
    task = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    active = false
  }
}
