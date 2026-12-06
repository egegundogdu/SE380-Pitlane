import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "GarajStorage")!
    let channel = FlutterMethodChannel(name: "garaj/device_storage", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      do {
        let manager = FileManager.default
        var root = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        root.appendPathComponent("GarajPrivate", isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        var resources = URLResourceValues()
        resources.isExcludedFromBackup = true
        try root.setResourceValues(resources)
        switch call.method {
        case "privateDirectory": result(root.path)
        case "excludeFromBackup":
          if let args = call.arguments as? [String: Any], let path = args["path"] as? String {
            var url = URL(fileURLWithPath: path)
            guard url.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path + "/") else { throw NSError(domain: "GarajStorage", code: 1) }
            try url.setResourceValues(resources)
          }
          result(nil)
        default: result(FlutterMethodNotImplemented)
        }
      } catch { result(FlutterError(code: "STORAGE_ERROR", message: error.localizedDescription, details: nil)) }
    }
  }
}
