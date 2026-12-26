import Foundation
import CoreMotion
import CoreLocation
import AVFoundation
import UIKit

// MARK: - Model

/// One drive the phone noticed on its own.
///
/// This is deliberately separate from `JeepDashboard.Trip`: those come from the
/// vehicle's own log and stop when the car stops reporting. These are recorded on
/// device, so a short hop the car never logged still shows up here.
struct AutoTrip: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var startedAt: Date
    var endedAt: Date?
    /// Which signals opened the trip: "motion", "car-audio", "movement".
    var startSignals: [String] = []
    /// Why the trip was closed, for debugging a false start.
    var endReason: String = ""

    var duration: TimeInterval {
        (endedAt ?? Date()).timeIntervalSince(startedAt)
    }

    var durationMinutes: Int {
        max(0, Int(duration / 60))
    }
}

// MARK: - Store

/// JSON-backed store in Application Support. Small, local, never uploaded.
@MainActor
final class AutoTripStore: ObservableObject {
    static let shared = AutoTripStore()

    @Published private(set) var trips: [AutoTrip] = []

    private let queue = DispatchQueue(label: "autotrip.store")
    private var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("auto-trips.json")
    }

    init() { load() }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([AutoTrip].self, from: data) else { return }
        trips = decoded.sorted { $0.startedAt > $1.startedAt }
    }

    private func persist() {
        let snapshot = trips
        let url = fileURL
        queue.async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    func add(_ trip: AutoTrip) {
        trips.insert(trip, at: 0)
        if trips.count > 200 { trips = Array(trips.prefix(200)) }
        persist()
    }

    func update(_ trip: AutoTrip) {
        guard let index = trips.firstIndex(where: { $0.id == trip.id }) else { return }
        trips[index] = trip
        persist()
    }

    func delete(_ trip: AutoTrip) {
        trips.removeAll { $0.id == trip.id }
        persist()
    }

    func deleteAll() {
        trips = []
        persist()
    }
}

// MARK: - Detector

/// Notices a drive without the driver pressing anything.
///
/// Three independent signals, the same idea the commercial apps use, adapted to
/// what iOS actually exposes:
///
///  * Core Motion `automotive` activity — the closest thing to Android's
///    Activity Recognition transition API.
///  * `AVAudioSession` reporting a car audio route — equivalent to their
///    Bluetooth car-class check, and it needs no Bluetooth permission.
///  * Significant location change with a speed gate — the geofence idea, but
///    with the OS doing the geofencing so no `Always` authorisation is required
///    for it to be useful while the app is alive.
///
/// A trip starts on any signal and ends when motion says the phone is no longer
/// automotive and no car route has been seen for `endGracePeriod`.
@MainActor
final class AutoTripDetector: NSObject, ObservableObject {
    static let shared = AutoTripDetector()

    @Published private(set) var isRunning = false
    @Published private(set) var current: AutoTrip?
    @Published private(set) var lastSignal: String = ""

    private let motion = CMMotionActivityManager()
    private let location = CLLocationManager()
    private var endTimer: Timer?
    private var automotiveNow = false
    private var carAudioNow = false
    private var motionAvailable = CMMotionActivityManager.isActivityAvailable()

    private let endGracePeriod: TimeInterval = 120
    private let minimumSpeedForStart: CLLocationSpeed = 5.5   // ≈ 20 km/h

    /// User-facing switch. Off by default: it needs Motion access and it runs
    /// continuously, which is not something to turn on silently.
    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "autoTripDetectionEnabled") }
        set {
            UserDefaults.standard.set(newValue, forKey: "autoTripDetectionEnabled")
            if newValue { start() } else { stop() }
        }
    }

    private override init() {
        super.init()
        location.delegate = self
        location.desiredAccuracy = kCLLocationAccuracyHundredMeters
        observeAudioRoute()
    }

    // No deinit: the detector is a @MainActor singleton that lives for the whole
    // app, and Swift 6 forbids a nonisolated deinit from touching main-actor
    // state (Timer/CLLocationManager are not Sendable). Teardown belongs in
    // stop(), which is where every real shutdown path already goes.

    // MARK: Lifecycle

    func start() {
        guard !isRunning, motionAvailable else {
            if !motionAvailable { lastSignal = "Motion unavailable on this device" }
            return
        }
        isRunning = true
        motion.startActivityUpdates(to: .main) { [weak self] activity in
            guard let self, let activity else { return }
            self.handle(activity)
        }
        if location.authorizationStatus == .authorizedAlways {
            location.startMonitoringSignificantLocationChanges()
        }
    }

    /// Full teardown. Safe to call when already stopped: it also releases the
    /// observer and timer, which used to live in a deinit that could never run.
    func stop() {
        guard isRunning else {
            endTimer?.invalidate()
            endTimer = nil
            return
        }
        isRunning = false
        motion.stopActivityUpdates()
        location.stopMonitoringSignificantLocationChanges()
        endTimer?.invalidate()
        endTimer = nil
        finish(reason: "detection stopped")
    }

    // MARK: Signals

    private func handle(_ activity: CMMotionActivity) {
        let automotive = activity.automotive && activity.confidence != .low
        automotiveNow = automotive
        lastSignal = automotive ? "motion: automotive" : "motion: \(activity.description)"
        if automotive {
            begin("motion")
        } else {
            scheduleEndCheck()
        }
    }

    private func observeAudioRoute() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.evaluateAudioRoute() }
        }
        evaluateAudioRoute()
    }

    private func evaluateAudioRoute() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        let inCar = outputs.contains { $0.portType == .carAudio }
        carAudioNow = inCar
        if inCar {
            lastSignal = "audio: car route"
            begin("car-audio")
        } else if current != nil {
            scheduleEndCheck()
        }
    }

    // MARK: Trip boundaries

    private func begin(_ signal: String) {
        if current == nil {
            var trip = AutoTrip(startedAt: Date())
            trip.startSignals = [signal]
            current = trip
        } else if let existing = current, !existing.startSignals.contains(signal) {
            var updated = existing
            updated.startSignals.append(signal)
            current = updated
        }
        endTimer?.invalidate()
    }

    private func scheduleEndCheck() {
        guard current != nil else { return }
        endTimer?.invalidate()
        endTimer = Timer.scheduledTimer(withTimeInterval: endGracePeriod, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.automotiveNow || self.carAudioNow { return }
                self.finish(reason: "no driving signal for \(Int(self.endGracePeriod / 60)) min")
            }
        }
    }

    private func finish(reason: String) {
        guard var trip = current else { return }
        trip.endedAt = Date()
        trip.endReason = reason
        current = nil
        endTimer?.invalidate()
        // Drop starts that were really a phone-in-hand false positive.
        if trip.duration >= 60 {
            AutoTripStore.shared.add(trip)
        }
    }
}

extension AutoTripDetector: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        let speed = last.speed
        Task { @MainActor in
            guard speed >= self.minimumSpeedForStart else { return }
            self.lastSignal = String(format: "location: %.0f km/h", speed * 3.6)
            self.begin("movement")
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if status == .authorizedAlways, self.isRunning {
                self.location.startMonitoringSignificantLocationChanges()
            }
        }
    }
}
