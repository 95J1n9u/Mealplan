import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    keepPhotosOutOfBackup()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// 먹은 음식 사진은 이 휴대폰에만 있어요. iCloud 백업에서 빼요.
  private func keepPhotosOutOfBackup() {
    let files = FileManager.default
    guard let docs = files.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
    var dir = docs.appendingPathComponent("meal_photos", isDirectory: true)
    try? files.createDirectory(at: dir, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? dir.setResourceValues(values)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
