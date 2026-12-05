import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Before returning, so a tap that launched the app is delivered.
    UNUserNotificationCenter.current().delegate = ReminderNotifications.shared
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "coffee_diary/screen",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "keepAwake":
        let on = call.arguments as? Bool ?? false
        UIApplication.shared.isIdleTimerDisabled = on
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    ReminderNotifications.shared.register(
      messenger: engineBridge.applicationRegistrar.messenger())
    FilesChannel.shared.register(messenger: engineBridge.applicationRegistrar.messenger())
    PhotosChannel.shared.register(messenger: engineBridge.applicationRegistrar.messenger())
    OcrChannel.shared.register(messenger: engineBridge.applicationRegistrar.messenger())
    TimerCuesChannel.shared.register(messenger: engineBridge.applicationRegistrar.messenger())
    SpeechChannel.shared.register(messenger: engineBridge.applicationRegistrar.messenger())
    LaunchChannel.shared.register(messenger: engineBridge.applicationRegistrar.messenger())
    // Quick actions arrive as scene events (cold launch options, running app).
    engineBridge.pluginRegistry.registrar(forPlugin: "CoffeeDiaryLaunch")?
      .addSceneDelegate(LaunchChannel.shared)
  }
}
