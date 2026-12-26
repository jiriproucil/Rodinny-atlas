import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AtlasBackupExporter") {
      BackupExporter.register(with: registrar)
    }
  }
}

private final class BackupExporter: NSObject, FlutterPlugin, UIDocumentPickerDelegate {
  private let registrar: FlutterPluginRegistrar
  private var pending: FlutterResult?

  private init(registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "cz.rodinnyatlas/backup", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(BackupExporter(registrar: registrar), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "saveBackup" else {
      result(FlutterMethodNotImplemented)
      return
    }
    let files = FileManager.default
    guard let arguments = call.arguments as? [String: Any],
      let path = arguments["path"] as? String, path.hasPrefix("/"),
      let name = arguments["name"] as? String, name.hasSuffix(".atlas"),
      URL(fileURLWithPath: path).lastPathComponent == name,
      let attributes = try? files.attributesOfItem(atPath: path),
      attributes[.type] as? FileAttributeType == .typeRegular, files.isReadableFile(atPath: path)
    else {
      result(FlutterError(code: "invalid_backup", message: "Invalid backup file.", details: nil))
      return
    }
    guard pending == nil, let presenter = registrar.viewController,
      presenter.viewIfLoaded?.window != nil, presenter.presentedViewController == nil
    else {
      result(FlutterError(code: "unavailable", message: "Cannot show the file picker.", details: nil))
      return
    }

    // Files copies the staged archive directly. Dart keeps it until the callback.
    let picker = UIDocumentPickerViewController(
      forExporting: [URL(fileURLWithPath: path)], asCopy: true)
    picker.delegate = self
    pending = result
    presenter.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    finish(!urls.isEmpty)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finish(false)
  }

  private func finish(_ saved: Bool) {
    let result = pending
    pending = nil
    result?(saved)
  }
}
