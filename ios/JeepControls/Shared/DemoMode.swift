import Foundation

// The embedded sample payload is data, not code.
// swiftlint:disable type_body_length

/// Sample vehicle data for App Review and for people who want to look before
/// signing in. Clearly fabricated — never mixed with live data.
enum DemoMode {
    private static let key = "jeep.demoActive"

    static var isActive: Bool {
        get {
            // Screenshot/UI-test runs force demo mode via a launch argument.
            if ProcessInfo.processInfo.arguments.contains("-uitest-demo") { return true }
            return UserDefaults.standard.bool(forKey: key)
        }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// Decoded sample dashboard, or nil if the payload ever drifts from the model.
    static func dashboard() -> JeepDashboard? {
        // Stamp the sample data "now" so a reviewer never sees a stale badge.
        let now = Int(Date().timeIntervalSince1970 * 1000)
        let fresh = demoJSON.replacingOccurrences(of: "1797550000000", with: String(now))
        guard let data = fresh.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(JeepDashboard.self, from: data)
    }

    static let demoJSON = #"""
{
 "vin": "DEMO0000000000000",
 "timestamp": 1797550000000,
 "lock": {
  "locked": "LOCKED"
 },
 "engine": {
  "status": "OFF",
  "ignition": "OFF",
  "running": false
 },
 "odometer": {
  "km": 20083.0,
  "miles": 12480.0,
  "unit": "mi"
 },
 "range": {
  "total_km": 515.0,
  "total_miles": 320.0,
  "ev_km": 35.0,
  "ev_miles": 22.0
 },
 "fuel": {
  "percent": 74.0,
  "liters": 51.0,
  "type": "gas"
 },
 "battery": {
  "soc": 88.0,
  "charging": "NOT_CHARGING",
  "voltage": 14.4,
  "aux_soc": 90.0,
  "time_to_full_l1": 0,
  "time_to_full_l2": 0
 },
 "tires": {
  "fl": 36.0,
  "fr": 36.5,
  "rl": 38.0,
  "rr": 38.5,
  "unit": "psi"
 },
 "temps": {
  "coolant": 91.0,
  "oil": 85.0,
  "transmission": 71.0
 },
 "service": {
  "oil_level": 55.0,
  "distance_to_service_km": null
 },
 "trips": [
  {
   "name": "TripA",
   "distance_km": 523.0,
   "electric_km": 211.1,
   "hybrid_km": 312.1
  },
  {
   "name": "TripB",
   "distance_km": null,
   "electric_km": 0.2,
   "hybrid_km": 0.6
  }
 ],
 "location": {
  "lat": 38.8895,
  "lon": -77.0353,
  "address": "National Mall, Washington, DC (sample)",
  "stale": false
 },
 "insights": {
  "electric_score": {
   "percent_electric": 41.0,
   "electric_km": 1240.0,
   "hybrid_km": 1790.0,
   "total_km": 3030.0,
   "trend_km": 45.0
  },
  "savings": {
   "electric_miles": 770.0,
   "gas_cost_avoided": 96.0,
   "electric_cost": 31.0,
   "net_saved": 65.0
  },
  "idle": {
   "minutes": 0,
   "active": false,
   "ev_soc": 0,
   "flag": false
  },
  "history": {
   "days": 7,
   "samples": 590,
   "driven_km": 396.0,
   "ev_soc_range": [
    0.0,
    100.0
   ],
   "range_km_range": [
    283.0,
    607.0
   ],
   "avg_coolant_c": 83.4
  },
  "series": [
   {
    "ts": 1797474998.4995692,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797474998.54192,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797477512.368674,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797484741.7360623,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797508825.2753046,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797508825.6069787,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797510232.3914323,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797512016.312853,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797512016.715209,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797512023.5121837,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797512023.8445122,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797512042.350288,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797512046.4241717,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797514186.6120028,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797515102.8972442,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797515517.9441152,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797516421.5623782,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797517230.6521084,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797518783.031118,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797518802.2788043,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797519761.6587172,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797520786.8654032,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797522478.9045565,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523268.6570034,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523817.833375,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523818.4888897,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523828.207777,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523832.972699,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523841.135462,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523841.2471833,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523844.2716231,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523844.383712,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523844.4745626,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523874.7498434,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523875.41845,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523911.7522311,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797523916.552431,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797524343.9694352,
    "ev_soc": 0.0,
    "total_range_km": 521.0,
    "odometer_km": 37637.0
   },
   {
    "ts": 1797526838.3745341,
    "ev_soc": 1.0,
    "total_range_km": 483.0,
    "odometer_km": 37673.0
   },
   {
    "ts": 1797526838.4352598,
    "ev_soc": 1.0,
    "total_range_km": 483.0,
    "odometer_km": 37673.0
   },
   {
    "ts": 1797528775.2023356,
    "ev_soc": 1.0,
    "total_range_km": 483.0,
    "odometer_km": 37673.0
   },
   {
    "ts": 1797530126.0690284,
    "ev_soc": 1.0,
    "total_range_km": 483.0,
    "odometer_km": 37673.0
   },
   {
    "ts": 1797532736.6499438,
    "ev_soc": 1.0,
    "total_range_km": 483.0,
    "odometer_km": 37673.0
   },
   {
    "ts": 1797534126.7170434,
    "ev_soc": 0.0,
    "total_range_km": 440.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797534126.7923007,
    "ev_soc": 0.0,
    "total_range_km": 440.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797535917.9877114,
    "ev_soc": 0.0,
    "total_range_km": 440.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797536883.5055475,
    "ev_soc": 0.0,
    "total_range_km": 440.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797539162.539399,
    "ev_soc": 1.0,
    "total_range_km": 452.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797539520.811632,
    "ev_soc": 1.0,
    "total_range_km": 452.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797539520.9794233,
    "ev_soc": 1.0,
    "total_range_km": 452.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797541033.8183532,
    "ev_soc": 1.0,
    "total_range_km": 452.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797541033.910103,
    "ev_soc": 1.0,
    "total_range_km": 452.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797541766.7675087,
    "ev_soc": 1.0,
    "total_range_km": 452.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797542496.9794157,
    "ev_soc": 1.0,
    "total_range_km": 452.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797542503.112081,
    "ev_soc": 1.0,
    "total_range_km": 452.0,
    "odometer_km": 37697.0
   },
   {
    "ts": 1797546612.431748,
    "ev_soc": 0.0,
    "total_range_km": 462.0,
    "odometer_km": 37703.0
   },
   {
    "ts": 1797547194.1452055,
    "ev_soc": 0.0,
    "total_range_km": 462.0,
    "odometer_km": 37703.0
   },
   {
    "ts": 1797547195.1778276,
    "ev_soc": 0.0,
    "total_range_km": 462.0,
    "odometer_km": 37703.0
   },
   {
    "ts": 1797547195.2775,
    "ev_soc": 0.0,
    "total_range_km": 462.0,
    "odometer_km": 37703.0
   },
   {
    "ts": 1797547198.6034875,
    "ev_soc": 0.0,
    "total_range_km": 462.0,
    "odometer_km": 37703.0
   },
   {
    "ts": 1797547201.9502442,
    "ev_soc": 0.0,
    "total_range_km": 462.0,
    "odometer_km": 37703.0
   },
   {
    "ts": 1797547844.9207857,
    "ev_soc": 1.0,
    "total_range_km": 462.0,
    "odometer_km": 37703.0
   },
   {
    "ts": 1797547845.5085957,
    "ev_soc": 1.0,
    "total_range_km": 462.0,
    "odometer_km": 37703.0
   },
   {
    "ts": 1797548878.8897905,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797550099.0285,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797550099.0978944,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797550099.1802568,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797552059.6510139,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797553814.1912982,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797553887.1977818,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797553887.2483156,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555048.835401,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555048.97336,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555049.106253,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555081.593171,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555100.176864,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555101.042786,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555103.4742832,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555106.3474996,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555107.7305946,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555111.1311028,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555111.239629,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555111.8319764,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555819.2154999,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555844.6107557,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555844.6721196,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555864.0076454,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555864.5920594,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555895.5445368,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797555895.5921152,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556109.0027225,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556138.1765177,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556138.8815153,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556138.9758894,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556139.7745028,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556284.6626773,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556355.0011084,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556355.097904,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556371.6192615,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556371.691505,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556372.698718,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556374.9072826,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556384.9510655,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556385.6479442,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556386.0743608,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556392.0567672,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556392.140306,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556392.2463083,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556392.377876,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556490.4343379,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556507.639322,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556508.1788425,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797556521.097385,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797557141.3942935,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797557602.4175215,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797558133.1220126,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797558133.7984638,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797558415.9032855,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797558418.6434655,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   },
   {
    "ts": 1797560203.1160655,
    "ev_soc": 0.0,
    "total_range_km": 420.0,
    "odometer_km": 37706.0
   }
  ],
  "charge": {
   "soc": 0.0,
   "kwh_to_full": 17.3,
   "cost_to_full": 4.48,
   "minutes_l1": 782,
   "minutes_l2": 147,
   "charging": "NOT_CHARGING"
  },
  "gas_trip": {
   "flagged": false,
   "message": null,
   "percent_electric": 40.4,
   "ev_range_mi": 1
  },
  "precondition": {
   "recommend": false,
   "coolant_c": 91.0,
   "message": null
  },
  "range_degradation": {
   "available": true,
   "samples": 3451,
   "min_km": 77.0,
   "max_km": 2047.0,
   "current_km": 420.0,
   "delta_km": 51.0
  },
  "tire_trends": {
   "available": true,
   "samples": 3400,
   "corners": {
    "fl": {
     "label": "Front L",
     "current": 34.8,
     "delta": -1.5,
     "leak": false
    },
    "fr": {
     "label": "Front R",
     "current": 35.3,
     "delta": -1.0,
     "leak": false
    },
    "rl": {
     "label": "Rear L",
     "current": 38.4,
     "delta": -1.0,
     "leak": false
    },
    "rr": {
     "label": "Rear R",
     "current": 38.9,
     "delta": -0.5,
     "leak": false
    }
   },
   "leak_detected": false,
   "worst_corner": null
  },
  "maintenance": {
   "distance_km": 16000.0,
   "distance_mi": 9942,
   "oil_life_pct": 55.0,
   "due_soon": false,
   "source": "estimated"
  },
  "geofence": {
   "alert": false,
   "distance_m": 13,
   "message": null
  },
  "report_card": {
   "days": 30,
   "percent_electric": 40.4,
   "electric_km": 211.1,
   "hybrid_km": 312.1,
   "net_saved": 13.36,
   "driven_km": 2242.0,
   "samples": 3451,
   "grade": "C"
  }
 }
}
"""#
}
// swiftlint:enable type_body_length
