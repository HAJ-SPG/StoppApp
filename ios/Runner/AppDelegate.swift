import Flutter
import UIKit
import home_widget

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Hintergrund-Engine von home_widget: dieselben Plugins und der Kanal für die Live Activity.
    if #available(iOS 17, *) {
      HomeWidgetBackgroundWorker.setPluginRegistrantCallback { registry in
        GeneratedPluginRegistrant.register(with: registry)
        if let registrar = registry.registrar(forPlugin: "StoppAussen") {
          LiveAktivitaet.registrieren(registrar.messenger())
        }
      }
    }
    datenbankNichtSichern()
    // Beim ersten Start gibt es die Datei hier noch nicht.
    NotificationCenter.default.addObserver(
      forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
    ) { [weak self] _ in self?.datenbankNichtSichern() }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Die Daten bleiben nur auf dem Gerät (Spec Abschnitt 1 und 7), auch nicht im
  /// iCloud-Backup. Die Datei gibt es erst nach dem ersten Start,
  /// deshalb noch einmal, wenn die App in den Hintergrund geht.
  private func datenbankNichtSichern() {
    guard var datei = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
      .appendingPathComponent("stoppapp.sqlite"),
      FileManager.default.fileExists(atPath: datei.path)
    else { return }
    var werte = URLResourceValues()
    werte.isExcludedFromBackup = true
    try? datei.setResourceValues(werte)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "StoppAussen") {
      LiveAktivitaet.registrieren(registrar.messenger())
    }
  }
}
