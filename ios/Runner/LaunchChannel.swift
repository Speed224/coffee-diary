import Flutter
import UIKit

/// Platform side of `coffee_diary/launch` (ADR-0045): the "New brew" Home
/// Screen quick action (Info.plist `UIApplicationShortcutItems`). Keeps the
/// action until Dart takes it and tells Dart one is waiting. Scene events
/// arrive through Flutter's scene life cycle (`addSceneDelegate`): a cold
/// launch in the connection options, a running app in `performActionFor`.
final class LaunchChannel: NSObject, FlutterSceneLifeCycleDelegate {
  static let shared = LaunchChannel()

  /// The quick action type (Info.plist) to the Dart `LaunchAction` name.
  private static let actions = ["dev.speed224.coffeediary.newBrew": "newBrew"]

  private var channel: FlutterMethodChannel?
  private var pending: String?

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "coffee_diary/launch", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "take":
        result(self?.pending)
        self?.pending = nil
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    if pending != nil { channel.invokeMethod("launched", arguments: nil) }
  }

  /// Stores the action of [item]; false when it is not ours.
  private func read(_ item: UIApplicationShortcutItem) -> Bool {
    guard let action = Self.actions[item.type] else { return false }
    pending = action
    channel?.invokeMethod("launched", arguments: nil)
    return true
  }

  // Cold start: the quick action that launched the app.
  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    guard let item = connectionOptions?.shortcutItem else { return false }
    return read(item)
  }

  // Warm start: the app was running.
  func windowScene(
    _ windowScene: UIWindowScene,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) -> Bool {
    let handled = read(shortcutItem)
    if handled { completionHandler(true) }
    return handled
  }
}
