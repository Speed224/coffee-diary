import AudioToolbox
import Flutter
import UIKit

/// Platform side of `coffee_diary/timer_cues` (ADR-0034): prepared haptic generators and
/// system sounds created from the bundled assets.
final class TimerCuesChannel {
  static let shared = TimerCuesChannel()

  private var heavy: UIImpactFeedbackGenerator?
  private var medium: UIImpactFeedbackGenerator?
  private var sounds: [String: SystemSoundID] = [:]

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "coffee_diary/timer_cues", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "prepare":
        self?.prepare()
        result(nil)
      case "play":
        let args = call.arguments as? [String: Any]
        self?.play(
          cue: args?["cue"] as? String ?? "edge",
          vibrate: args?["vibrate"] as? Bool ?? false,
          sound: args?["sound"] as? Bool ?? false)
        result(nil)
      case "release":
        self?.release()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func prepare() {
    if heavy == nil { heavy = UIImpactFeedbackGenerator(style: .heavy) }
    if medium == nil { medium = UIImpactFeedbackGenerator(style: .medium) }
    heavy?.prepare()
    medium?.prepare()
    for cue in ["edge", "mark"] where sounds[cue] == nil {
      let key = FlutterDartProject.lookupKey(forAsset: "assets/sounds/timer_\(cue).wav")
      guard let url = Bundle.main.url(forResource: key, withExtension: nil) else { continue }
      var id: SystemSoundID = 0
      if AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError {
        sounds[cue] = id
      }
    }
  }

  private func play(cue: String, vibrate: Bool, sound: Bool) {
    prepare()  // Lazy after release; cheap when already prepared.
    if vibrate {
      let generator = cue == "edge" ? heavy : medium
      generator?.impactOccurred(intensity: 1.0)
      generator?.prepare()
    }
    if sound, let id = sounds[cue] { AudioServicesPlaySystemSound(id) }
  }

  private func release() {
    for id in sounds.values { AudioServicesDisposeSystemSoundID(id) }
    sounds.removeAll()
    heavy = nil
    medium = nil
  }
}
