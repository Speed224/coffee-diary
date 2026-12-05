import AVFoundation
import Flutter

/// Platform side of `coffee_diary/speech` (ADR-0056): the voice coach over `AVSpeechSynthesizer`
/// with the voices installed on the device. Plays as `.playback` / `.voicePrompt`, ducking other
/// audio while it speaks, and gives the audio session back when it is done.
final class SpeechChannel: NSObject, AVSpeechSynthesizerDelegate {
  static let shared = SpeechChannel()

  private var synthesizer: AVSpeechSynthesizer?
  private var voice: AVSpeechSynthesisVoice?

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "coffee_diary/speech", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "prepare":
        result(self?.prepare(language: args?["language"] as? String ?? "en") ?? "unavailable")
      case "speak":
        self?.speak(args?["text"] as? String ?? "")
        result(nil)
      case "stop":
        self?.stop()
        result(nil)
      case "release":
        self?.release()
        result(nil)
      case "openSettings":
        // No public deep link to the speech settings on iOS.
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Picks a voice of [language], enhanced quality first; none means "noVoice".
  private func prepare(language: String) -> String {
    if synthesizer == nil {
      let created = AVSpeechSynthesizer()
      created.delegate = self
      synthesizer = created
    }
    let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
      $0.language.lowercased().hasPrefix(language.lowercased())
    }
    voice = candidates.max { $0.quality.rawValue < $1.quality.rawValue }
    return voice == nil ? "noVoice" : "ready"
  }

  private func speak(_ text: String) {
    guard let synthesizer = synthesizer, let voice = voice, !text.isEmpty else { return }
    synthesizer.stopSpeaking(at: .immediate)
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(
      .playback, mode: .voicePrompt,
      options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
    try? session.setActive(true)
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = voice
    synthesizer.speak(utterance)
  }

  private func stop() {
    synthesizer?.stopSpeaking(at: .immediate)
  }

  private func release() {
    synthesizer?.stopSpeaking(at: .immediate)
    synthesizer = nil
    voice = nil
    deactivate()
  }

  private func deactivate() {
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {
    // A flushed utterance reports didCancel; only an idle synthesizer gives the session back.
    // A late callback of a released synthesizer must not end the new one's session.
    if synthesizer === self.synthesizer && !synthesizer.isSpeaking { deactivate() }
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance
  ) {
    // A late callback of a released synthesizer must not end the new one's session.
    if synthesizer === self.synthesizer && !synthesizer.isSpeaking { deactivate() }
  }
}
