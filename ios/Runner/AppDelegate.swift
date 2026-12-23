import Flutter
import Network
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
    FlutterMethodChannel(
      name: "navi/road_data", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { call, result in
      switch call.method {
      case "unmetered":
        // Road data is loaded without asking only if the connection costs nothing.
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { path in
          monitor.pathUpdateHandler = nil
          monitor.cancel()
          let free = path.status == .satisfied && !path.isExpensive && !path.isConstrained
          DispatchQueue.main.async { result(free) }
        }
        monitor.start(queue: DispatchQueue(label: "navi.road_data"))
      case "noBackup":
        if let folder = call.arguments as? String {
          var url = URL(fileURLWithPath: folder, isDirectory: true)
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try? url.setResourceValues(values)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
