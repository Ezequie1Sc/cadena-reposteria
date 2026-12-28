import CoreLocation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, CLLocationManagerDelegate {
  private lazy var location = CLLocationManager()
  private var pendingLocation: FlutterResult?
  private var locationTimeout: Timer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = registrar(forPlugin: "DeliveryLocation") {
      let checkout = FlutterMethodChannel(name: "dulcegestion/checkout", binaryMessenger: registrar.messenger())
      checkout.setMethodCallHandler { call, result in
        guard call.method == "open", let raw = call.arguments as? String, let url = URL(string: raw),
              url.scheme == "https", ["www.mercadopago.com", "www.mercadopago.com.mx"].contains(url.host ?? ""),
              url.user == nil, url.password == nil, url.port == nil else {
          result(FlutterError(code: "invalid", message: nil, details: nil)); return
        }
        UIApplication.shared.open(url) { ok in
          if ok { result(nil) } else { result(FlutterError(code: "unavailable", message: nil, details: nil)) }
        }
      }
      let channel = FlutterMethodChannel(
        name: "dulcegestion/delivery_location",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self else {
          result(FlutterError(code: "unavailable", message: nil, details: nil))
          return
        }
        switch call.method {
        case "reverse":
          guard let data = call.arguments as? [String: Double], let lat = data["lat"], let lon = data["lon"] else { result([]); return }
          CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lon)) { places, _ in
            result((places ?? []).map { place in AppDelegate.components(place) })
          }
        case "search":
          guard let query = call.arguments as? String else { result([]); return }
          let geocoder = CLGeocoder()
          geocoder.geocodeAddressString(String(query.prefix(250))) { places, error in
            if error != nil { result(FlutterError(code: "unavailable", message: nil, details: nil)); return }
            result((places ?? []).compactMap { place -> [String: Any]? in
              guard place.location != nil else { return nil }
              return AppDelegate.components(place)
            })
          }
        case "getLocation":
          guard self.pendingLocation == nil else {
            result(FlutterError(code: "busy", message: nil, details: nil))
            return
          }
          self.pendingLocation = result
          self.location.delegate = self
          self.checkLocationAuthorization()
        case "cancel":
          self.locationError("cancelled")
          result(nil)
        case "openSettings":
          guard let url = URL(string: UIApplication.openSettingsURLString) else {
            result(FlutterError(code: "unavailable", message: nil, details: nil))
            return
          }
          UIApplication.shared.open(url) { opened in
            result(opened ? nil : FlutterError(code: "unavailable", message: nil, details: nil))
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func checkLocationAuthorization() {
    guard pendingLocation != nil else { return }
    let status: CLAuthorizationStatus
    if #available(iOS 14.0, *) {
      status = location.authorizationStatus
    } else {
      status = CLLocationManager.authorizationStatus()
    }
    switch status {
    case .notDetermined:
      location.requestWhenInUseAuthorization()
    case .restricted, .denied:
      locationError("permanent")
    case .authorizedAlways, .authorizedWhenInUse:
      guard locationTimeout == nil else { return }
      location.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
      locationTimeout = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
        self?.locationError("timeout")
      }
      location.requestLocation()
    @unknown default:
      locationError("unavailable")
    }
  }

  func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
    if status != .notDetermined { checkLocationAuthorization() }
  }

  /// Componentes postales estructurados; los ausentes se envían como nulos.
  static func components(_ place: CLPlacemark) -> [String: Any] {
    func value(_ text: String?) -> Any { text ?? NSNull() }
    var row: [String: Any] = [
      "label": [place.name, place.locality, place.administrativeArea].compactMap { $0 }.joined(separator: ", "),
      "street": value(place.thoroughfare),
      "number": value(place.subThoroughfare),
      "neighborhood": value(place.subLocality),
      "locality": value(place.locality),
      "municipality": value(place.subAdministrativeArea),
      "state": value(place.administrativeArea),
      "postalCode": value(place.postalCode),
      "countryCode": value(place.isoCountryCode)
    ]
    if let point = place.location?.coordinate {
      row["lat"] = point.latitude
      row["lon"] = point.longitude
    }
    return row
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations updates: [CLLocation]) {
    guard let position = updates.last, position.horizontalAccuracy >= 0 else {
      locationError("unavailable")
      return
    }
    var approximate = position.horizontalAccuracy > 100
    if #available(iOS 14.0, *) {
      approximate = approximate || manager.accuracyAuthorization == .reducedAccuracy
    }
    completeLocation([
      "latitude": position.coordinate.latitude,
      "longitude": position.coordinate.longitude,
      "approximate": approximate,
      "accuracy": position.horizontalAccuracy
    ])
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    locationError((error as? CLError)?.code == .denied ? "permanent" : "unavailable")
  }

  private func locationError(_ code: String) {
    completeLocation(FlutterError(code: code, message: nil, details: nil))
  }

  override func applicationDidEnterBackground(_ application: UIApplication) {
    if locationTimeout != nil { locationError("cancelled") }
    super.applicationDidEnterBackground(application)
  }

  private func completeLocation(_ value: Any) {
    let result = pendingLocation
    pendingLocation = nil
    locationTimeout?.invalidate()
    locationTimeout = nil
    location.stopUpdatingLocation()
    result?(value)
  }
}
