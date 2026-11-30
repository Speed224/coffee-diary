import Flutter
import Vision

/// Platform side of `coffee_diary/ocr` (ADR-0023): Apple Vision, on device.
final class OcrChannel {
  static let shared = OcrChannel()

  private let queue = DispatchQueue(label: "coffee_diary.ocr", qos: .userInitiated)

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "coffee_diary/ocr", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "recognize":
        let args = call.arguments as? [String: Any]
        guard let path = args?["path"] as? String else {
          return result(FlutterError(code: "bad_args", message: "missing path", details: nil))
        }
        self?.recognize(path, maxEdge: args?["maxEdge"] as? Int ?? 2560, result)
      case "release":
        result(nil)  // Vision keeps no engine between calls.
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func recognize(_ path: String, maxEdge: Int, _ result: @escaping FlutterResult) {
    queue.async {
      let reply: Any
      do {
        let image = try ImageLoader.upright(URL(fileURLWithPath: path), maxEdge: maxEdge)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = Self.languages(for: request)
        if #available(iOS 16.0, *) { request.automaticallyDetectsLanguage = true }
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let lines: [[String: Any]] = (request.results ?? []).compactMap { observation in
          guard let top = observation.topCandidates(1).first else { return nil }
          let box = observation.boundingBox  // Normalized, origin bottom-left.
          return [
            "text": top.string,
            "left": Double(box.minX),
            "top": Double(1 - box.maxY),
            "width": Double(box.width),
            "height": Double(box.height),
            "confidence": Double(top.confidence),
          ]
        }
        reply = ["lines": lines]
      } catch is UnreadableImage {
        reply = FlutterError(code: "unreadable", message: nil, details: nil)
      } catch {
        reply = FlutterError(code: "failed", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { result(reply) }
    }
  }

  /// The device language first, then the label languages of the spec, as far as Vision supports them.
  private static func languages(for request: VNRecognizeTextRequest) -> [String] {
    let supported = (try? request.supportedRecognitionLanguages()) ?? []
    var wanted: [String] = []
    if let preferred = Locale.preferredLanguages.first {
      let code = String(preferred.prefix(2))
      if let match = supported.first(where: { $0.hasPrefix(code) }) { wanted.append(match) }
    }
    wanted += ["en-US", "it-IT", "es-ES", "pt-BR", "fr-FR", "de-DE"]
    var seen = Set<String>()
    return wanted.filter { supported.contains($0) && seen.insert($0).inserted }
  }
}
