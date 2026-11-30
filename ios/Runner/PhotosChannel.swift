import AVFoundation
import Flutter
import ImageIO
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Platform side of `coffee_diary/photos` (ADR-0022): camera (UIImagePickerController), gallery
/// (PHPicker, no permission) and normalization (ImageIO, no metadata written).
final class PhotosChannel: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate,
  PHPickerViewControllerDelegate
{
  static let shared = PhotosChannel()

  private var pendingResult: FlutterResult?
  private var pendingDir: URL?
  private let queue = DispatchQueue(label: "coffee_diary.photos", qos: .userInitiated)

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "coffee_diary/photos", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "capture":
      guard let source = args?["source"] as? String, let dir = args?["dir"] as? String else {
        return fail(result, "bad_args")
      }
      capture(source, dir: URL(fileURLWithPath: dir, isDirectory: true), result)
    case "normalize":
      guard let src = args?["src"] as? String, let dest = args?["dest"] as? String else {
        return fail(result, "bad_args")
      }
      normalize(
        URL(fileURLWithPath: src), URL(fileURLWithPath: dest),
        maxEdge: args?["maxEdge"] as? Int ?? 1600,
        quality: (args?["quality"] as? NSNumber)?.doubleValue ?? 85, result)
    case "openAppSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func fail(_ result: FlutterResult, _ code: String, _ message: String? = nil) {
    result(FlutterError(code: code, message: message, details: nil))
  }

  private func topViewController() -> UIViewController? {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    var top = window?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }

  // MARK: Capture

  private func capture(_ source: String, dir: URL, _ result: @escaping FlutterResult) {
    // Only the folder the janitor sweeps is accepted (same rule as Android).
    let captures = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("captures", isDirectory: true)
    guard dir.standardizedFileURL.resolvingSymlinksInPath().path
      == captures.standardizedFileURL.resolvingSymlinksInPath().path
    else { return fail(result, "bad_args", "dir must be Caches/captures/") }
    guard pendingResult == nil else { return fail(result, "busy") }
    guard let top = topViewController() else { return fail(result, "failed", "No view controller") }
    do {
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    } catch {
      return fail(result, "failed", error.localizedDescription)
    }
    switch source {
    case "camera":
      guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
        return fail(result, "noCamera")
      }
      let status = AVCaptureDevice.authorizationStatus(for: .video)
      if status == .denied || status == .restricted { return fail(result, "cameraDenied") }
      let picker = UIImagePickerController()
      picker.sourceType = .camera
      picker.modalPresentationStyle = .fullScreen
      picker.delegate = self
      begin(result, dir)
      top.present(picker, animated: true)
    case "gallery":
      var configuration = PHPickerConfiguration()
      configuration.filter = .images
      configuration.selectionLimit = 1
      let picker = PHPickerViewController(configuration: configuration)
      picker.delegate = self
      begin(result, dir)
      top.present(picker, animated: true)
    default:
      fail(result, "bad_args")
    }
  }

  private func begin(_ result: @escaping FlutterResult, _ dir: URL) {
    pendingResult = result
    pendingDir = dir
  }

  private func finish(_ value: Any?) {
    let result = pendingResult
    pendingResult = nil
    pendingDir = nil
    result?(value)
  }

  // MARK: UIImagePickerControllerDelegate (camera)

  func imagePickerController(
    _ picker: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    let dir = pendingDir
    picker.dismiss(animated: true)
    guard let image = info[.originalImage] as? UIImage, let dir = dir
    else { return finish(FlutterError(code: "failed", message: nil, details: nil)) }
    queue.async {
      let target = dir.appendingPathComponent("\(UUID().uuidString).jpg")
      let reply: Any
      do {
        // Encoding is slow for a full-size photo: keep it off the main thread.
        guard let data = image.jpegData(compressionQuality: 0.95) else {
          throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: target, options: .atomic)
        reply = target.path
      } catch {
        reply = FlutterError(code: "failed", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { self.finish(reply) }
    }
  }

  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true)
    finish(nil)
  }

  // MARK: PHPickerViewControllerDelegate (gallery)

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    let dir = pendingDir
    picker.dismiss(animated: true)
    guard let provider = results.first?.itemProvider, let dir = dir else { return finish(nil) }
    provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, error in
      // The provided file is deleted when this block returns: copy it now.
      let reply: Any
      if let url = url {
        let ext = url.pathExtension.isEmpty ? "img" : url.pathExtension
        let target = dir.appendingPathComponent("\(UUID().uuidString).\(ext)")
        do {
          try FileManager.default.copyItem(at: url, to: target)
          reply = target.path
        } catch {
          reply = FlutterError(code: "failed", message: error.localizedDescription, details: nil)
        }
      } else {
        reply = FlutterError(code: "unreadable", message: error?.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { self.finish(reply) }
    }
  }

  // MARK: Normalize

  private func normalize(
    _ src: URL, _ dest: URL, maxEdge: Int, quality: Double, _ result: @escaping FlutterResult
  ) {
    queue.async {
      let reply: Any?
      let tmp = URL(fileURLWithPath: dest.path + ".tmp")
      do {
        if FileManager.default.fileExists(atPath: dest.path) { throw CocoaError(.fileWriteFileExists) }
        let image = try ImageLoader.upright(src, maxEdge: maxEdge)
        try FileManager.default.createDirectory(
          at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: tmp)
        guard let out = CGImageDestinationCreateWithURL(tmp as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        // Only the quality: no metadata dictionary, so no GPS, camera model or date.
        CGImageDestinationAddImage(
          out, image,
          [kCGImageDestinationLossyCompressionQuality: min(max(quality / 100, 0), 1)] as CFDictionary)
        guard CGImageDestinationFinalize(out) else { throw CocoaError(.fileWriteUnknown) }
        // Never overwrite: moveItem fails when [dest] exists.
        try FileManager.default.moveItem(at: tmp, to: dest)
        reply = nil
      } catch is UnreadableImage {
        reply = FlutterError(code: "unreadable", message: nil, details: nil)
      } catch {
        try? FileManager.default.removeItem(at: tmp)
        reply = FlutterError(code: "failed", message: error.localizedDescription, details: nil)
      }
      DispatchQueue.main.async { result(reply) }
    }
  }
}
