import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let manager = FileManager.default
    if var saves = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        .first?.appendingPathComponent("Flitfold", isDirectory: true) {
      do {
        try manager.createDirectory(at: saves, withIntermediateDirectories: true)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try saves.setResourceValues(flags)
      } catch {
        // The Dart save service handles unavailable storage without losing the session.
        NSLog("Flitfold could not configure its local save directory.")
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
