import Flutter
import Testing
import UIKit

@testable import Runner

/// Keeps the handler a channel registers, so a test can call it as Dart does.
private final class Messenger: NSObject, FlutterBinaryMessenger {
  var handler: FlutterBinaryMessageHandler?

  func send(onChannel channel: String, message: Data?) {}

  func send(onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply?) {}

  func setMessageHandlerOnChannel(
    _ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler?
  ) -> FlutterBinaryMessengerConnection {
    self.handler = handler
    return 0
  }

  func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}

/// The backup folder of `coffee_diary/files` (ADR-0036, ADR-0053), called as Dart does.
/// Android has its own in `FilesChannelTest.kt`.
@MainActor
@Suite(.serialized)
final class BackupFolderTests {
  private let fm = FileManager.default
  private let messenger = Messenger()
  private let channel = FilesChannel()
  private let codec = FlutterStandardMethodCodec.sharedInstance()
  private let home: URL
  /// The folder the person picked and the new backup Dart prepared.
  private let picked: URL
  private let fresh: URL
  private var backup: URL { picked.appendingPathComponent("Coffee Diary/backup.zip") }

  init() throws {
    home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    picked = home.appendingPathComponent("picked")
    fresh = home.appendingPathComponent("backup.zip")
    try fm.createDirectory(at: picked, withIntermediateDirectories: true)
    try Data("new backup".utf8).write(to: fresh)
    channel.register(messenger: messenger)
  }

  deinit {
    try? FileManager.default.removeItem(at: home)
  }

  /// The answer of a call: its value, or the error (nil when the answer is nil).
  private func call(
    _ method: String, _ arguments: [String: Any], then: (() async throws -> Void)? = nil
  ) async rethrows -> Any? {
    let message = codec.encode(FlutterMethodCall(methodName: method, arguments: arguments))
    var reply: Data?
    messenger.handler?(message) { reply = $0 }
    try await then?()
    // A busy simulator can take many seconds for its first coordinated write.
    for _ in 0..<6000 where reply == nil {
      try? await Task.sleep(nanoseconds: 10_000_000)
    }
    guard let reply else { return "no answer" }
    return codec.decodeEnvelope(reply)
  }

  private func ref(_ folder: URL) throws -> String {
    try folder.bookmarkData(options: .minimalBookmark).base64EncodedString()
  }

  private func write(_ ref: String) async -> String? {
    let reply = await call(
      "writeBackup",
      ["path": fresh.path, "ref": ref])
    return (reply as? [String: Any])?["status"] as? String
  }

  private func read(_ ref: String, to target: URL) async -> Any? {
    await call(
      "readBackup",
      ["path": target.path, "ref": ref, "fileName": "backup.zip", "folderName": "Coffee Diary"])
  }

  private func choose() async throws -> [String: Any]? {
    let reply = try await call(
      "chooseBackupLocation", ["fileName": "backup.zip", "folderName": "Coffee Diary"]
    ) {
      let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
      self.channel.documentPicker(picker, didPickDocumentsAt: [self.picked])
    }
    // The real picker the call opened: the next call needs the screen free.
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    for window in scenes.flatMap(\.windows) {
      window.rootViewController?.dismiss(animated: false)
    }
    return reply as? [String: Any]
  }

  private func oldBackup(_ text: String) throws {
    try fm.createDirectory(
      at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: backup)
  }

  private func text(_ url: URL) -> String? {
    (try? Data(contentsOf: url)).map { String(decoding: $0, as: UTF8.self) }
  }

  @Test func aBackupCreatesTheFolderAndTheFile() async throws {
    #expect(await write(try ref(picked)) == "ok")
    #expect(text(backup) == "new backup")
  }

  @Test func aShorterBackupReplacesTheOldOneWhole() async throws {
    try oldBackup("a longer old backup")
    #expect(await write(try ref(picked)) == "ok")
    #expect(text(backup) == "new backup")
    let files = try fm.contentsOfDirectory(atPath: backup.deletingLastPathComponent().path)
    #expect(files == ["backup.zip"])
  }

  @Test func aPickedFolderNamedCoffeeDiaryIsUsedAsItIs() async throws {
    let own = home.appendingPathComponent("Coffee Diary")
    try fm.createDirectory(at: own, withIntermediateDirectories: true)
    #expect(await write(try ref(own)) == "ok")
    #expect(try fm.contentsOfDirectory(atPath: own.path) == ["backup.zip"])
  }

  @Test func aLocationThatIsGoneIsUnavailable() async throws {
    let gone = try ref(picked)
    try fm.removeItem(at: picked)
    #expect(await write(gone) == "unavailable")
    #expect(await write("not a bookmark") == "unavailable")
  }

  @Test func aBackupThatCannotBeReadLeavesTheOldOne() async throws {
    try oldBackup("old")
    try fm.removeItem(at: fresh)
    let status = await write(try ref(picked))
    #expect(status == "failed" || status == "unavailable")
    #expect(text(backup) == "old")
  }

  @Test func aRestoreCopiesTheBackupAndLeavesItInPlace() async throws {
    try oldBackup("old")
    let target = home.appendingPathComponent("restore.zip")
    #expect(await read(try ref(picked), to: target) == nil)
    #expect(text(target) == "old")
    #expect(text(backup) == "old")
  }

  @Test func aRestoreNeverCreatesAFolderNorLeavesTheApp() async throws {
    let folder = try ref(picked)
    let missing = await read(folder, to: home.appendingPathComponent("r.zip")) as? FlutterError
    #expect(missing?.code == "io")
    #expect(try fm.contentsOfDirectory(atPath: picked.path).isEmpty)
    let refused = await read(folder, to: URL(fileURLWithPath: "/tmp/r.zip")) as? FlutterError
    #expect(refused?.code == "bad_args")
  }

  @Test func anEmptyFolderIsPreparedWithNothingToReport() async throws {
    let reply = try #require(try await choose())
    #expect(reply["existing"] == nil)
    #expect(reply["label"] as? String == "picked \u{203A} Coffee Diary")
    #expect(await write(try #require(reply["ref"] as? String)) == "ok")
    #expect(text(backup) == "new backup")
  }

  @Test func aBackupAlreadyThereIsReportedAndLeftUntouched() async throws {
    try oldBackup("old")
    let found = try #require(try await choose()?["existing"] as? [String: Any])
    #expect(found["size"] as? Int == 3)
    #expect(found["modified"] is Int)
    #expect(text(backup) == "old")
  }

  @Test func anICloudFileNotDownloadedCountsAsABackup() async throws {
    try oldBackup("")
    let empty = try #require(try await choose())
    #expect(empty["existing"] == nil)
    try fm.removeItem(at: backup)
    let placeholder = backup.deletingLastPathComponent()
      .appendingPathComponent(".backup.zip.icloud")
    try Data("placeholder".utf8).write(to: placeholder)
    let found = try #require(try await choose()?["existing"] as? [String: Any])
    #expect(found["size"] == nil)
  }
}
