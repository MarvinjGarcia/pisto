import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var recents: RecentsCover?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    recents = RecentsCover(messenger: engineBridge.applicationRegistrar.messenger())
  }
}

/// Tapa Pisto en las apps recientes (lib/core/auth/recents_cover.dart): al perder
/// el foco pone una vista opaca con el icono sobre cada ventana y la quita al volver.
/// Desde aquí y no desde Flutter, que al pasar atrás ya no pinta.
final class RecentsCover: NSObject {
  private var enabled = false
  private var covers: [UIView] = []

  init(messenger: FlutterBinaryMessenger) {
    super.init()
    let channel = FlutterMethodChannel(name: "pisto/recents", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "cover" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.enabled = (call.arguments as? Bool) ?? false
      if self?.enabled != true { self?.uncover() }
      // Las capturas de pantalla se siguen pudiendo hacer.
      result(false)
    }
    let center = NotificationCenter.default
    center.addObserver(
      self, selector: #selector(cover),
      name: UIApplication.willResignActiveNotification, object: nil)
    center.addObserver(
      self, selector: #selector(uncover),
      name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  @objc private func cover() {
    guard enabled, covers.isEmpty else { return }
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
      for window in scene.windows where !window.isHidden {
        let view = UIView(frame: window.bounds)
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.backgroundColor = .systemBackground
        if let icon = Self.icon {
          let image = UIImageView(image: icon)
          image.frame = CGRect(x: 0, y: 0, width: 72, height: 72)
          image.layer.cornerRadius = 16
          image.clipsToBounds = true
          image.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
          image.autoresizingMask = [
            .flexibleTopMargin, .flexibleBottomMargin, .flexibleLeftMargin, .flexibleRightMargin,
          ]
          view.addSubview(image)
        }
        window.addSubview(view)
        covers.append(view)
      }
    }
  }

  @objc private func uncover() {
    covers.forEach { $0.removeFromSuperview() }
    covers = []
  }

  private static var icon: UIImage? {
    let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
    let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
    let files = primary?["CFBundleIconFiles"] as? [String]
    return files?.last.flatMap { UIImage(named: $0) }
  }
}
