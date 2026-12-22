# Security & Bug Fixes - JeepControls iOS App

## Date: 2026-12-22
## Commit: Fixes applied to prevent crashes, memory leaks, and data corruption

---

## 🚨 CRITICAL FIXES APPLIED

### 1. FIXED: `exit(0)` Killing Process Abruptly (CRITICAL)
**Files:** `JeepControlsApp.swift`, `ProfileView.swift`
**Issue:** `exit(0)` terminated the app immediately without allowing async cleanup to complete.
**Risk:** Keychain writes could be corrupted, UIKit left in inconsistent state.
**Fix:** Replaced with `NotificationCenter.post` to gracefully transition to login gate.

```swift
// BEFORE:
exit(0)

// AFTER:
await MainActor.run {
    NotificationCenter.default.post(name: .init("JeepSignOutComplete"), object: nil)
}
```

---

### 2. FIXED: Force Unwrap on URL Construction (HIGH)
**File:** `Shared/JeepAuth.swift` - `bootstrap()`
**Issue:** `URL(string:...)!` force unwrap would crash if URL was malformed.
**Fix:** Replaced with `guard let` + proper error throw.

```swift
// BEFORE:
let url = URL(string: "\(JeepBrand.loginBase)/accounts.webSdkBootstrap...")!

// AFTER:
guard let url = URL(string: "\(JeepBrand.loginBase)/accounts.webSdkBootstrap...") else {
    throw JeepAuthError.badResponse("accounts.webSdkBootstrap")
}
```

---

### 3. FIXED: Keychain Save Silently Failing (HIGH)
**File:** `Shared/JeepAuth.swift` - `Keychain.save()`
**Issue:** `SecItemAdd()` return value ignored. Failed saves appeared successful.
**Fix:** Added proper error checking with guard.

```swift
// BEFORE:
SecItemAdd(add as CFDictionary, nil)

// AFTER:
let status = SecItemAdd(add as CFDictionary, nil)
guard status == errSecSuccess else {
    throw JeepAuthError.login("Keychain save failed (status: \(status))")
}
```

---

### 4. FIXED: Infinite Task Loop Without Cancellation (HIGH)
**File:** `JeepControlsApp.swift` - `keepSessionFresh()`
**Issue:** `while !Task.isCancelled` loop with `try?` swallowed cancellation errors.
**Fix:** Proper cancellation handling with do/catch block.

```swift
// BEFORE:
while !Task.isCancelled {
    try? await Task.sleep(nanoseconds: ...)
}

// AFTER:
while !Task.isCancelled {
    do {
        try await Task.sleep(nanoseconds: ...)
    } catch {
        return  // Exit cleanly on cancellation
    }
}
```

---

### 5. FIXED: Unbounded Probe Log File Growth (MEDIUM)
**File:** `Shared/JeepAPILogger.swift` - `probe()`
**Issue:** `probe.txt` appended forever without size limits.
**Fix:** Added 1MB file size limit with automatic rotation.

```swift
// ADDED:
private static let maxProbeBytes = 1_048_576

// Rotate if file exceeds max size
if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
   let size = attrs[.size] as? Int, size > Self.maxProbeBytes {
    try? FileManager.default.removeItem(at: url)
}
```

---

### 6. FIXED: AutoTripDetector Memory Leaks (MEDIUM)
**File:** `JeepControls/AutoTripDetector.swift`
**Issue:** Timer, MotionManager, LocationManager, NotificationCenter not cleaned up.
**Fix:** Added `deinit` with proper cleanup.

```swift
deinit {
    endTimer?.invalidate()
    endTimer = nil
    motion.stopActivityUpdates()
    location.stopMonitoringSignificantLocationChanges()
    NotificationCenter.default.removeObserver(self)
}
```

---

### 7. FIXED: CLGeocoder Memory Leak (MEDIUM)
**File:** `JeepControls/MapViews.swift`
**Issue:** `CLGeocoder` instances accumulated without cancellation.
**Fix:** Added `defer { geocoder.cancelGeocode() }` to cancel after use.

---

### 8. FIXED: UserDefaults Unbounded Cache Growth (MEDIUM)
**File:** `Shared/JeepCloud.swift`
**Issue:** `rangeCache.{vin}` keys accumulated for every VIN ever seen.
**Fix:** Added `cleanupOldRangeCaches()` to purge entries older than 30 days.

---

### 9. FIXED: Animation Running Off-Screen (LOW)
**File:** `JeepControls/InsightsViews.swift`
**Issue:** `BuildingHistoryCard` animation kept running after view disappeared.
**Fix:** Added `.onDisappear { animate = false }`.

---

## ⚠️ REMAINING ISSUES (Still Require Manual Review)

### A. HARDCODED API KEYS (CRITICAL - Requires Architecture Change)
**Files:** `JeepAuth.swift`, `JeepCloud.swift`, `JeepAPI.swift`
```
JeepBrand.gigyaKey     = "3_5qxvrevRPG7--nEXe6huWdVvF5kV7bmmJcyLdaTJ8A45XUYpaR398QNeHkd7EB1X"
JeepBrand.apiKey       = "OgNqp2eAv84oZvMrXPIzP8mR8a6d9bVm1aaH9LqU"
JeepCloudEndpoint.mfaKey = "fNQO6NjR1N6W0E5A6sTzR3YY4JGbuPv48Nj9aZci"
```
**Note:** These are public API identifiers (Gigya key, API gateway keys). They're meant to identify the app, not authorize access. User credentials are still required. However, for defense-in-depth, consider:
- Moving to a server-side proxy
- Using build-time injection (not in source)
- Obfuscation in release builds

### B. EMPTY BACKEND TOKEN (HIGH)
**File:** `Shared/JeepAPI.swift` lines 11-20
```swift
static let value = ""  // Both branches empty!
```
When `REQUIRE_LOGIN` is NOT defined, the `X-Token` header is empty string.
**Fix needed:** Add actual token or remove backend dependency for non-login builds.

### C. Tyre Wheel Progress Bar (LOW)
**File:** `InsightsViews.swift` - `TripRow`
The overlay logic for the EV progress bar may still show inverted fill.
**Review needed:** Verify the visual output matches intended behavior.

---

## 📋 Testing Checklist

- [ ] Build succeeds without warnings
- [ ] Sign-out flow completes without crash
- [ ] Sign-in persists across app launches
- [ ] Keychain errors are surfaced to user
- [ ] Session refresh works after 45+ minutes
- [ ] Map location reverse geocoding works
- [ ] Auto trip detection starts/stops cleanly
- [ ] Animation stops when tab is switched away
- [ ] Probe file stays under 1MB
- [ ] UserDefaults doesn't accumulate stale VIN keys

---

## 🔒 Security Audit Status

| Issue | Severity | Status |
|-------|----------|--------|
| exit(0) crash | Critical | ✅ FIXED |
| Force unwrap URL | High | ✅ FIXED |
| Keychain silent fail | High | ✅ FIXED |
| Infinite task loop | High | ✅ FIXED |
| Hardcoded API keys | Critical | ⚠️ Architecture decision needed |
| Empty backend token | High | ⚠️ Build config needed |
| Unbounded log growth | Medium | ✅ FIXED |
| Memory leaks (Timer/CL) | Medium | ✅ FIXED |
| Animation off-screen | Low | ✅ FIXED |
| UserDefaults bloat | Medium | ✅ FIXED |

---

## 📝 Notes

- All fixes are backward compatible
- No breaking API changes
- Notification-based sign-out requires handler in `AuthGate` to return to login
- The `JeepSignOutComplete` notification should be observed in `AuthGate.swift`
