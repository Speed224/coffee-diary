import Flutter
import UIKit
import UserNotifications

/// Platform side of `coffee_diary/reminders` (ADR-0017): local notifications
/// through `UNUserNotificationCenter`.
final class ReminderNotifications: NSObject, UNUserNotificationCenterDelegate {
  static let shared = ReminderNotifications()

  private var channel: FlutterMethodChannel?
  private var pendingTap: String?

  private func identifier(_ id: String) -> String { "rating-\(id)" }

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "coffee_diary/reminders", binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
    // A tap that launched the app arrived before the channel existed.
    if pendingTap != nil { channel.invokeMethod("tapped", arguments: nil) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let center = UNUserNotificationCenter.current()
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "schedule":
      guard let id = args?["id"] as? String, let atMs = args?["atMs"] as? NSNumber else {
        result(FlutterError(code: "bad_args", message: "id and atMs required", details: nil))
        return
      }
      let content = UNMutableNotificationContent()
      content.title = args?["title"] as? String ?? ""
      content.body = args?["body"] as? String ?? ""
      content.sound = .default
      content.userInfo = ["brewId": id]
      let seconds = max(1, atMs.doubleValue / 1000 - Date().timeIntervalSince1970)
      let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
      // Same identifier replaces the pending request.
      center.add(UNNotificationRequest(identifier: identifier(id), content: content, trigger: trigger)) {
        _ in DispatchQueue.main.async { result(nil) }
      }
    case "cancel":
      if let id = args?["id"] as? String {
        center.removePendingNotificationRequests(withIdentifiers: [identifier(id)])
        center.removeDeliveredNotifications(withIdentifiers: [identifier(id)])
      }
      result(nil)
    case "areEnabled":
      center.getNotificationSettings { settings in
        let on = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        DispatchQueue.main.async { result(on) }
      }
    case "request":
      center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
        DispatchQueue.main.async { result(granted) }
      }
    case "openSettings":
      let url: String
      if #available(iOS 16.0, *) {
        url = UIApplication.openNotificationSettingsURLString
      } else {
        url = UIApplication.openSettingsURLString
      }
      if let target = URL(string: url) { UIApplication.shared.open(target) }
      result(nil)
    case "takeTap":
      result(pendingTap)
      pendingTap = nil
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // The app is open: rating reminders get Dart's in-app prompt (no system
  // banner); maintenance reminders (ADR-0057) show as a banner.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let id = notification.request.content.userInfo["brewId"] as? String ?? ""
    completionHandler(id.hasPrefix("maintenance:") ? [.banner, .list, .sound] : [])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if let id = response.notification.request.content.userInfo["brewId"] as? String {
      pendingTap = id
      channel?.invokeMethod("tapped", arguments: nil)
    }
    completionHandler()
  }
}
