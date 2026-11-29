import Flutter
import UIKit
import UserNotifications
import GoogleSignIn

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    }
    application.registerForRemoteNotifications()

    if let controller = window?.rootViewController as? FlutterViewController {
      let instagramChannel = FlutterMethodChannel(
        name: "com.watchhive/instagram_share",
        binaryMessenger: controller.binaryMessenger
      )
      instagramChannel.setMethodCallHandler { (call: FlutterMethodCall, result: @escaping FlutterResult) in
        if call.method == "isInstagramInstalled" {
          if let url = URL(string: "instagram-stories://share"), UIApplication.shared.canOpenURL(url) {
            result(true)
          } else {
            result(false)
          }
        } else if call.method == "shareToInstagramStories" {
          guard let args = call.arguments as? [String: Any],
                let imageData = (args["imageData"] as? FlutterStandardTypedData)?.data else {
            result(FlutterError(code: "INVALID_ARGS", message: "Image data is required", details: nil))
            return
          }

          guard let url = URL(string: "instagram-stories://share?source_application=com.watchhive.watchhive_mobile"),
                UIApplication.shared.canOpenURL(url) else {
            result(false)
            return
          }

          var pasteboardItems: [String: Any] = [
            "com.instagram.sharedSticker.backgroundImage": imageData
          ]

          if let contentUrl = args["contentUrl"] as? String, !contentUrl.isEmpty {
            pasteboardItems["com.instagram.sharedSticker.contentURL"] = contentUrl
          }

          let pasteboardOptions: [UIPasteboard.OptionsKey: Any] = [
            .expirationDate: Date().addingTimeInterval(300)
          ]

          UIPasteboard.general.setItems([pasteboardItems], options: pasteboardOptions)
          UIApplication.shared.open(url, options: [:]) { success in
            result(success)
          }
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    return GIDSignIn.sharedInstance.handle(url) || super.application(app, open: url, options: options)
  }

  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    print("[AppDelegate] Failed to register for remote notifications: \(error.localizedDescription)")
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }
}
