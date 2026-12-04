import Flutter
import Photos
import UIKit
import UniformTypeIdentifiers

/// Platform side of `coffee_diary/files` (ADR-0019): share, save, open and the
/// backup folder (security-scoped bookmark), all with UIKit and Foundation.
final class FilesChannel: NSObject, UIDocumentPickerDelegate {
  static let shared = FilesChannel()

  private enum Kind { case save, open, choose }

  private var pendingResult: FlutterResult?
  private var pendingKind: Kind?
  /// The brand folder created inside the picked one (ADR-0036), passed with the choose call.
  private var pendingFolderName = "Coffee Diary"
  private var backgroundTasks: [Int: UIBackgroundTaskIdentifier] = [:]
  private let queue = DispatchQueue(label: "coffee_diary.files", qos: .utility)

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "coffee_diary/files", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "share":
      guard let path = args?["path"] as? String else { return bad(result) }
      share(URL(fileURLWithPath: path), text: args?["text"] as? String, result)
    case "saveAs":
      guard let path = args?["path"] as? String else { return bad(result) }
      saveAs(URL(fileURLWithPath: path), fileName: args?["fileName"] as? String, result)
    case "saveImageToGallery":
      guard let data = args?["bytes"] as? FlutterStandardTypedData else { return bad(result) }
      saveImageToGallery(data.data, result)
    case "openFile":
      present(
        UIDocumentPickerViewController(forOpeningContentTypes: [.zip, .json], asCopy: true),
        kind: .open, result)
    case "chooseBackupLocation":
      pendingFolderName = (args?["folderName"] as? String) ?? "Coffee Diary"
      present(
        UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false),
        kind: .choose, result)
    case "writeBackup":
      guard let path = args?["path"] as? String, let ref = args?["ref"] as? String else {
        return bad(result)
      }
      queue.async {
        let reply = self.writeBackup(URL(fileURLWithPath: path), ref: ref)
        DispatchQueue.main.async { result(reply) }
      }
    case "releaseBackupLocation":
      // A bookmark holds no system-side grant: dropping it from the state is enough.
      result(nil)
    case "beginBackgroundWork":
      var id = UIBackgroundTaskIdentifier.invalid
      id = UIApplication.shared.beginBackgroundTask(withName: "coffee-diary-backup") { [weak self] in
        // Out of time: give the task back so the app is not killed.
        self?.backgroundTasks.removeValue(forKey: id.rawValue)
        UIApplication.shared.endBackgroundTask(id)
      }
      if id == .invalid {
        result(nil)
      } else {
        backgroundTasks[id.rawValue] = id
        result(id.rawValue)
      }
    case "openUrl":
      // Hands an https link to the browser; the app itself loads nothing.
      guard let raw = args?["url"] as? String, let url = URL(string: raw), url.scheme == "https"
      else { return bad(result) }
      UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
    case "endBackgroundWork":
      if let raw = args?["id"] as? Int, let id = backgroundTasks.removeValue(forKey: raw) {
        UIApplication.shared.endBackgroundTask(id)
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Adds a PNG to the photo library with add-only access
  /// (NSPhotoLibraryAddUsageDescription); "denied" when the user refused it.
  private func saveImageToGallery(_ data: Data, _ result: @escaping FlutterResult) {
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
      guard status == .authorized || status == .limited else {
        return DispatchQueue.main.async { result("denied") }
      }
      PHPhotoLibrary.shared().performChanges({
        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
      }) { ok, error in
        DispatchQueue.main.async {
          if ok {
            result("saved")
          } else {
            result(FlutterError(code: "io", message: error?.localizedDescription, details: nil))
          }
        }
      }
    }
  }

  private func bad(_ result: FlutterResult) {
    result(FlutterError(code: "bad_args", message: "missing argument", details: nil))
  }

  // MARK: Presenting

  private func topViewController() -> UIViewController? {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    var top = window?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }

  private func present(
    _ picker: UIDocumentPickerViewController, kind: Kind, _ result: @escaping FlutterResult
  ) {
    guard pendingResult == nil else {
      return result(FlutterError(code: "busy", message: "A picker is already open", details: nil))
    }
    guard let top = topViewController() else {
      return result(FlutterError(code: "no_ui", message: "No view controller", details: nil))
    }
    pendingResult = result
    pendingKind = kind
    picker.delegate = self
    top.present(picker, animated: true)
  }

  private func share(_ url: URL, text: String?, _ result: @escaping FlutterResult) {
    guard pendingResult == nil else {
      return result(FlutterError(code: "busy", message: "A picker is already open", details: nil))
    }
    guard let top = topViewController() else {
      return result(FlutterError(code: "no_ui", message: "No view controller", details: nil))
    }
    let sheet = UIActivityViewController(
      activityItems: text.map { [url, $0] } ?? [url], applicationActivities: nil)
    if let popover = sheet.popoverPresentationController {
      popover.sourceView = top.view
      popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
      popover.permittedArrowDirections = []
    }
    // Replies when the sheet closes, so the caller knows the export file may be released.
    pendingResult = result
    sheet.completionWithItemsHandler = { [weak self] _, _, _, _ in
      self?.finish(nil)
    }
    top.present(sheet, animated: true)
  }

  private func saveAs(_ url: URL, fileName: String?, _ result: @escaping FlutterResult) {
    var source = url
    // The picker keeps the file's own name: stage a copy when the wanted one differs.
    if let name = fileName, name != url.lastPathComponent {
      let dir = FileManager.default.temporaryDirectory.appendingPathComponent("save-as")
      let staged = dir.appendingPathComponent(name)
      do {
        try? FileManager.default.removeItem(at: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: url, to: staged)
        source = staged
        stagedDirectory = dir
      } catch {
        return result(FlutterError(code: "io", message: error.localizedDescription, details: nil))
      }
    }
    present(UIDocumentPickerViewController(forExporting: [source], asCopy: true), kind: .save, result)
  }

  /// The "save as" staging copy, removed when the picker closes.
  private var stagedDirectory: URL?

  private func finish(_ value: Any?) {
    if let staged = stagedDirectory {
      try? FileManager.default.removeItem(at: staged)
      stagedDirectory = nil
    }
    let result = pendingResult
    pendingResult = nil
    pendingKind = nil
    result?(value)
  }

  // MARK: UIDocumentPickerDelegate

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let url = urls.first, let kind = pendingKind else { return finish(nil) }
    switch kind {
    case .save:
      finish(true)
    case .open:
      // The picker's own copy (tmp/…-Inbox) is not needed once ours is made.
      defer { try? FileManager.default.removeItem(at: url) }
      do {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("imports")
        let target = dir.appendingPathComponent("import.bin")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.copyItem(at: url, to: target)
        finish(target.path)
      } catch {
        finish(FlutterError(code: "io", message: error.localizedDescription, details: nil))
      }
    case .choose:
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      do {
        let name = pendingFolderName
        // Create (or reuse) the Coffee Diary folder now so a refused location is reported at once.
        guard backupFolder(in: url, named: name) != nil else {
          return finish(
            FlutterError(code: "notPersistable", message: "cannot create \(name)", details: nil))
        }
        let bookmark = try url.bookmarkData(options: .minimalBookmark)
        let label =
          url.lastPathComponent == name ? name : "\(url.lastPathComponent) \u{203A} \(name)"
        finish(["ref": bookmark.base64EncodedString(), "label": label])
      } catch {
        finish(FlutterError(code: "notPersistable", message: error.localizedDescription, details: nil))
      }
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(pendingKind == .save ? false : nil)
  }

  // MARK: Backup folder

  /// The folder the backup lives in: [picked] itself when it is named [name], else its [name] subfolder,
  /// created if missing (coordinated). Call inside the security scope of [picked]; nil on failure.
  private func backupFolder(in picked: URL, named name: String) -> URL? {
    if picked.lastPathComponent == name { return picked }
    let sub = picked.appendingPathComponent(name, isDirectory: true)
    var isDirectory: ObjCBool = false
    if FileManager.default.fileExists(atPath: sub.path, isDirectory: &isDirectory) {
      return isDirectory.boolValue ? sub : nil
    }
    var created = false
    var coordinationError: NSError?
    NSFileCoordinator().coordinate(
      writingItemAt: sub, options: [], error: &coordinationError
    ) { destination in
      created =
        (try? FileManager.default.createDirectory(
          at: destination, withIntermediateDirectories: true)) != nil
    }
    return created && coordinationError == nil ? sub : nil
  }

  /// Writes [file] into the bookmarked folder under its own name, replacing the previous one.
  private func writeBackup(_ file: URL, ref: String) -> [String: Any] {
    guard let data = Data(base64Encoded: ref) else { return ["status": "unavailable"] }
    var stale = false
    guard
      let folder = try? URL(
        resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
    else { return ["status": "unavailable"] }
    guard folder.startAccessingSecurityScopedResource() else { return ["status": "unavailable"] }
    defer { folder.stopAccessingSecurityScopedResource() }

    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory),
      isDirectory.boolValue
    else { return ["status": "unavailable"] }
    // Re-created when the user deleted it.
    guard let dest = backupFolder(in: folder, named: pendingFolderName) else {
      return ["status": "failed"]
    }

    var reply: [String: Any] = ["status": "ok"]
    if stale, let fresh = try? folder.bookmarkData(options: .minimalBookmark) {
      reply["ref"] = fresh.base64EncodedString()
    }

    let target = dest.appendingPathComponent(file.lastPathComponent)
    let temp = dest.appendingPathComponent(".coffee-diary-backup.tmp")
    var failure: Error?
    var coordinationError: NSError?
    NSFileCoordinator().coordinate(
      writingItemAt: target, options: .forReplacing, error: &coordinationError
    ) { destination in
      do {
        let fm = FileManager.default
        try? fm.removeItem(at: temp)
        try fm.copyItem(at: file, to: temp)
        if fm.fileExists(atPath: destination.path) {
          _ = try fm.replaceItemAt(destination, withItemAt: temp)
        } else {
          try fm.moveItem(at: temp, to: destination)
        }
      } catch {
        try? FileManager.default.removeItem(at: temp)
        failure = error
      }
    }
    if let error = failure ?? coordinationError {
      let code = (error as NSError)
      let gone = code.domain == NSCocoaErrorDomain && code.code == NSFileNoSuchFileError
      return ["status": gone ? "unavailable" : "failed"]
    }
    return reply
  }
}
