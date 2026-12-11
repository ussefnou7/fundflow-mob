import CoreLocation
import Flutter
import UIKit

/// The site watch from punch-in to punch-out. iOS watches the circles itself (region monitoring)
/// and relaunches the app for a crossing even after it was closed. While the watch runs, a coarse
/// location request (about 3 km, cell towers only) keeps the app alive in the background, so
/// every few minutes it can take one fine reading and report the distance from each site.
/// The phone is inside while inside any of the watch's sites (an employee on a location set may
/// move between them). Reports carry the watch's own token, never the user's session.
final class SiteWatch: NSObject, CLLocationManagerDelegate {
  static let shared = SiteWatch()

  private let manager = CLLocationManager()
  private let defaults = UserDefaults.standard
  private var timer: DispatchSourceTimer?
  private var pendingPermission: FlutterResult?
  /// A fine reading was asked for; the next good fix is the heartbeat's.
  private var wantFix = false
  private var fixDeadline: DispatchWorkItem?
  /// The region of an old single-circle watch; each site's own is `site:<location id>`.
  private let regionId = "site"
  /// iOS monitors at most 20 regions per app; the punch site comes first, so it is always one.
  private let maxRegions = 20
  /// The most distances one report carries; the server takes no more.
  private let maxReported = 50

  /// One circle of the watch at the radius it is watched at. `id` is nil only for a watch from a
  /// server older than location sets, whose single circle is the whole watch.
  struct Site: Codable {
    let id: String?
    let lat: Double
    let lng: Double
    let radiusM: Int
  }

  struct Config: Codable {
    let baseUrl: String
    let watchId: String
    let token: String
    let lat: Double
    let lng: Double
    let radiusM: Int
    let heartbeatMin: Int
    let locationName: String
    /// Every open site of the employee's location set, the punch site first; nil or empty from an
    /// older server (or a watch saved before location sets).
    let sites: [Site]?

    /// The circles to watch; never empty.
    var circles: [Site] {
      if let sites, !sites.isEmpty { return sites }
      return [Site(id: nil, lat: lat, lng: lng, radiusM: radiusM)]
    }
  }

  /// The phone's distance from one circle's centre.
  struct SiteDistance {
    let site: Site
    let distanceM: Int
  }

  private override init() {
    super.init()
    manager.delegate = self
    manager.pausesLocationUpdatesAutomatically = false
    manager.showsBackgroundLocationIndicator = false
  }

  // MARK: - Flutter

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "com.monetizer.app/site_watch", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "permission":
      result(permission())
    case "requestAlways":
      requestAlways(result)
    case "batteryRestricted":
      result(false)
    case "openBatterySettings":
      result(nil)
    case "runningWatchId":
      result(config()?.watchId)
    case "start":
      guard let args = call.arguments as? [String: Any],
        let baseUrl = args["baseUrl"] as? String,
        let watchId = args["watchId"] as? String,
        let token = args["token"] as? String,
        let lat = args["lat"] as? Double,
        let lng = args["lng"] as? Double,
        let radiusM = args["radiusM"] as? Int,
        let heartbeatMin = args["heartbeatMin"] as? Int
      else {
        result(FlutterError(code: "args", message: "missing watch", details: nil))
        return
      }
      let config = Config(
        baseUrl: baseUrl.hasSuffix("/") ? String(baseUrl.dropLast()) : baseUrl,
        watchId: watchId, token: token, lat: lat, lng: lng, radiusM: radiusM,
        heartbeatMin: max(heartbeatMin, 5), locationName: args["locationName"] as? String ?? "",
        sites: sites(args["sites"]))
      save(config)
      start(config)
      result(nil)
    case "stop":
      stop()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Called from AppDelegate on every launch, including the background relaunch for a crossing.
  func resumeIfNeeded() {
    guard let config = config() else { return }
    start(config)
  }

  // MARK: - Permission

  private func permission() -> String {
    guard CLLocationManager.locationServicesEnabled() else { return "servicesOff" }
    switch manager.authorizationStatus {
    case .authorizedAlways: return "always"
    case .authorizedWhenInUse: return "whileInUse"
    default: return "denied"
    }
  }

  /// When-in-use first, then always: iOS shows the second question only after the first.
  /// Once refused, only Settings can change it.
  private func requestAlways(_ result: @escaping FlutterResult) {
    switch manager.authorizationStatus {
    case .notDetermined:
      pendingPermission = result
      manager.requestWhenInUseAuthorization()
    case .authorizedWhenInUse:
      pendingPermission = result
      manager.requestAlwaysAuthorization()
      // iOS may answer nothing when it already asked once; Settings is the way then.
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
        guard let self, let waiting = self.pendingPermission else { return }
        self.pendingPermission = nil
        if self.manager.authorizationStatus != .authorizedAlways { self.openSettings() }
        waiting(self.permission())
      }
    case .authorizedAlways:
      result("always")
    default:
      openSettings()
      result(permission())
    }
  }

  private func openSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) {
      UIApplication.shared.open(url)
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if let waiting = pendingPermission {
      if manager.authorizationStatus == .authorizedWhenInUse {
        manager.requestAlwaysAuthorization()
        return
      }
      pendingPermission = nil
      waiting(permission())
    }
    // Taken away, or location turned off, while the watch runs: say so at once.
    if let config = config(), permission() != "always" {
      enqueue(event("LOCATION_OFF", distances: [], accuracy: nil, mock: false))
      defaults.set(false, forKey: "siteWatch.lastLocationOn")
      flush(config)
    }
  }

  // MARK: - Running

  private func start(_ config: Config) {
    let circles = Array(config.circles.prefix(maxRegions))
    let wanted = Set(circles.map(identifier))
    // A region left from an earlier watch whose site is not in this one.
    for region in manager.monitoredRegions where isOurs(region) && !wanted.contains(region.identifier) {
      manager.stopMonitoring(for: region)
    }
    for site in circles {
      let region = CLCircularRegion(
        center: CLLocationCoordinate2D(latitude: site.lat, longitude: site.lng),
        radius: min(CLLocationDistance(site.radiusM), manager.maximumRegionMonitoringDistance),
        identifier: identifier(site))
      region.notifyOnExit = true
      region.notifyOnEntry = true
      manager.startMonitoring(for: region)
    }
    manager.allowsBackgroundLocationUpdates = true
    manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
    manager.startUpdatingLocation()
    scheduleTimer(config)
  }

  private func stop() {
    timer?.cancel()
    timer = nil
    for region in manager.monitoredRegions where isOurs(region) {
      manager.stopMonitoring(for: region)
    }
    manager.stopUpdatingLocation()
    manager.allowsBackgroundLocationUpdates = false
    for key in ["config", "queue", "lastInside", "lastLocationOn"] {
      defaults.removeObject(forKey: "siteWatch.\(key)")
    }
  }

  private func scheduleTimer(_ config: Config) {
    timer?.cancel()
    let source = DispatchSource.makeTimerSource(queue: .main)
    source.schedule(deadline: .now() + 5, repeating: .seconds(config.heartbeatMin * 60), leeway: .seconds(30))
    source.setEventHandler { [weak self] in self?.askForFix() }
    source.resume()
    timer = source
  }

  /// Sharpens the running request to about 100 m for one reading, then back to cell towers.
  private func askForFix() {
    guard let config = config() else { return }
    guard permission() == "always" || permission() == "whileInUse" else {
      heartbeat(config, location: nil, locationOn: false)
      return
    }
    wantFix = true
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    let deadline = DispatchWorkItem { [weak self] in
      guard let self, self.wantFix else { return }
      self.wantFix = false
      self.manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
      self.heartbeat(config, location: self.manager.location, locationOn: true)
    }
    fixDeadline = deadline
    DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: deadline)
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard wantFix, let fix = locations.last, fix.horizontalAccuracy >= 0, fix.horizontalAccuracy <= 100,
      let config = config()
    else { return }
    wantFix = false
    fixDeadline?.cancel()
    manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
    heartbeat(config, location: fix, locationOn: true)
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

  func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
    crossed(region, type: "EXIT", inside: false)
  }

  func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
    crossed(region, type: "ENTER", inside: true)
  }

  private func crossed(_ region: CLRegion, type: String, inside: Bool) {
    guard isOurs(region), let config = config() else { return }
    let fix = manager.location
    let found = fix.map { distances(config, $0) } ?? []
    let accuracy = fix.map { Int($0.horizontalAccuracy) }
    let mock = fix.map(isMock) ?? false
    // Out of one site but still inside another of the set: no exit.
    if !inside, decisive(found, accuracy, mock) == true {
      defaults.set(true, forKey: "siteWatch.lastInside")
      return
    }
    defaults.set(inside, forKey: "siteWatch.lastInside")
    enqueue(event(type, distances: found, accuracy: accuracy, mock: mock))
    flush(config)
  }

  // MARK: - Reports

  private func heartbeat(_ config: Config, location: CLLocation?, locationOn: Bool) {
    let found = location.map { distances(config, $0) } ?? []
    let distanceM = nearest(found)
    let accuracyM = location.map { Int($0.horizontalAccuracy) }
    let mock = location.map(isMock) ?? false
    var body: [String: Any] = [
      "deviceTime": now(), "locationOn": locationOn,
      "distanceM": distanceM as Any? ?? NSNull(), "accuracyM": accuracyM as Any? ?? NSNull(),
      "mockLocation": mock,
    ]
    if let sites = reported(found) { body["sites"] = sites }
    let inside = decisive(found, accuracyM, mock)
    let lastOn = defaults.object(forKey: "siteWatch.lastLocationOn") as? Bool ?? true
    let lastInside = defaults.object(forKey: "siteWatch.lastInside") as? Bool
    post(config, "heartbeat", body) { [weak self] outcome in
      guard let self else { return }
      if case .offline = outcome {
        if !locationOn && lastOn { self.enqueue(self.event("LOCATION_OFF", distances: [], accuracy: nil, mock: false)) }
        if let inside, inside != lastInside {
          self.enqueue(self.event(inside ? "ENTER" : "EXIT", distances: found, accuracy: accuracyM, mock: mock))
        }
      }
      self.defaults.set(locationOn, forKey: "siteWatch.lastLocationOn")
      if let inside { self.defaults.set(inside, forKey: "siteWatch.lastInside") }
      self.settle(config, outcome)
    }
  }

  private enum Outcome { case answered(open: Bool), rejected, offline }

  private func settle(_ config: Config, _ outcome: Outcome) {
    switch outcome {
    case .rejected: stop()
    case .answered(let open): open ? flush(config) : stop()
    case .offline: break
    }
  }

  private func flush(_ config: Config) {
    let queued = queue()
    guard !queued.isEmpty else { return }
    post(config, "events", ["events": queued]) { [weak self] outcome in
      guard let self else { return }
      switch outcome {
      case .answered(let open):
        self.drop(queued.count)
        if !open { self.stop() }
      case .rejected: self.stop()
      case .offline: break
      }
    }
  }

  private func post(_ config: Config, _ what: String, _ body: [String: Any], done: @escaping (Outcome) -> Void) {
    guard let url = URL(string: "\(config.baseUrl)/api/hr/site-watch/device/\(config.watchId)/\(what)"),
      let data = try? JSONSerialization.data(withJSONObject: body)
    else { return }
    var request = URLRequest(url: url, timeoutInterval: 20)
    request.httpMethod = "POST"
    request.httpBody = data
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue(config.token, forHTTPHeaderField: "X-Site-Watch-Token")
    // The system may suspend the app mid-request; this asks for the time to finish it.
    var task = UIBackgroundTaskIdentifier.invalid
    task = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(task) }
    URLSession.shared.dataTask(with: request) { data, response, error in
      let outcome: Outcome
      if error != nil {
        outcome = .offline
      } else if let http = response as? HTTPURLResponse {
        switch http.statusCode {
        case 200..<300:
          let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
          outcome = .answered(open: json?["open"] as? Bool ?? true)
        case 401, 403, 404: outcome = .rejected
        // Too many requests: kept like an outage, so the reading waits in the queue.
        case 429, 500...: outcome = .offline
        default: outcome = .answered(open: true)
        }
      } else {
        outcome = .offline
      }
      DispatchQueue.main.async {
        done(outcome)
        UIApplication.shared.endBackgroundTask(task)
      }
    }.resume()
  }

  // MARK: - Helpers

  /// Kept in UserDefaults, which takes no null: a missing reading is left out.
  private func event(_ type: String, distances: [SiteDistance], accuracy: Int?, mock: Bool) -> [String: Any] {
    var event: [String: Any] = ["eventType": type, "deviceTime": now(), "mockLocation": mock]
    if let distance = nearest(distances) { event["distanceM"] = distance }
    if let accuracy { event["accuracyM"] = accuracy }
    if let sites = reported(distances) { event["sites"] = sites }
    return event
  }

  /// The fix's distance from each of the watch's circles.
  private func distances(_ config: Config, _ fix: CLLocation) -> [SiteDistance] {
    config.circles.map { site in
      SiteDistance(
        site: site, distanceM: Int(fix.distance(from: CLLocation(latitude: site.lat, longitude: site.lng))))
    }
  }

  /// The nearest circle's distance: the single distance every report still carries.
  private func nearest(_ distances: [SiteDistance]) -> Int? {
    distances.map(\.distanceM).min()
  }

  /// `[{locationId, distanceM}]`, nearest first; nil for an old single-circle watch.
  private func reported(_ distances: [SiteDistance]) -> [[String: Any]]? {
    let sites = distances.filter { $0.site.id != nil }.sorted { $0.distanceM < $1.distanceM }.prefix(maxReported)
    guard !sites.isEmpty else { return nil }
    return sites.map { ["locationId": $0.site.id!, "distanceM": $0.distanceM] as [String: Any] }
  }

  /// The circles the Dart side sent: `[{id, lat, lng, radiusM}]`; empty from an older server.
  private func sites(_ raw: Any?) -> [Site] {
    (raw as? [Any] ?? []).compactMap { item in
      guard let site = item as? [String: Any],
        let id = site["id"] as? String, !id.isEmpty,
        let lat = (site["lat"] as? NSNumber)?.doubleValue,
        let lng = (site["lng"] as? NSNumber)?.doubleValue,
        let radiusM = (site["radiusM"] as? NSNumber)?.intValue, radiusM > 0
      else { return nil }
      return Site(id: id, lat: lat, lng: lng, radiusM: radiusM)
    }
  }

  private func identifier(_ site: Site) -> String {
    site.id.map { "\(regionId):\($0)" } ?? regionId
  }

  private func isOurs(_ region: CLRegion) -> Bool {
    region.identifier == regionId || region.identifier.hasPrefix("\(regionId):")
  }

  private func isMock(_ fix: CLLocation) -> Bool {
    if #available(iOS 15.0, *) { return fix.sourceInformation?.isSimulatedBySoftware ?? false }
    return false
  }

  /// Inside or outside when the reading can say; the server applies the same rule: inside while
  /// inside any circle, and no answer from a reading too blurred for the widest one.
  private func decisive(_ distances: [SiteDistance], _ accuracyM: Int?, _ mock: Bool) -> Bool? {
    guard !mock, let widest = distances.map(\.site.radiusM).max() else { return nil }
    if let accuracyM, accuracyM > widest { return nil }
    return distances.contains { $0.distanceM <= $0.site.radiusM }
  }

  private func now() -> String {
    let format = ISO8601DateFormatter()
    format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return format.string(from: Date())
  }

  private func save(_ config: Config) {
    defaults.set(try? JSONEncoder().encode(config), forKey: "siteWatch.config")
    for key in ["queue", "lastInside", "lastLocationOn"] { defaults.removeObject(forKey: "siteWatch.\(key)") }
  }

  private func config() -> Config? {
    guard let data = defaults.data(forKey: "siteWatch.config") else { return nil }
    return try? JSONDecoder().decode(Config.self, from: data)
  }

  private func queue() -> [[String: Any]] {
    defaults.array(forKey: "siteWatch.queue") as? [[String: Any]] ?? []
  }

  private func enqueue(_ event: [String: Any]) {
    var all = queue()
    if all.count >= 200 { all.removeFirst() }
    all.append(event)
    defaults.set(all, forKey: "siteWatch.queue")
  }

  private func drop(_ count: Int) {
    defaults.set(Array(queue().dropFirst(count)), forKey: "siteWatch.queue")
  }
}
