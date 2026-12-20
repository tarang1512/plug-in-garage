# Security review — 4xe Companion

Date: 2026-12-17. Scope: the iOS app (both flavours) and the self-hosted backend.
Standard: **OWASP MASVS v2** categories, guided by **OWASP MASTG**.

Reference repos (verified live via the GitHub API):

| Repo | ★ | Last push | Use |
| --- | --- | --- | --- |
| `OWASP/mastg` | 13.4k | 2026-12-12 | Mobile Application Security Testing Guide — the how-to-test manual |
| `OWASP/masvs` | 2.5k | 2026-12-06 | The verification standard these categories come from |
| `ashishb/osx-and-ios-security-awesome` | 1.8k | 2026-12-09 | Tooling index (Frida, class-dump, otool, etc.) |
| `realm/SwiftLint` | 19.8k | 2026-12-11 | Static checks — already wired into `fastlane lint` |

---

## What this app is, security-wise

It holds **temporary AWS credentials** (issued by Cognito after the user's own Uconnect login) and can
**lock, unlock, remote-start and honk** a real vehicle. That is the threat model: credential theft, and
unauthorised vehicle commands.

---

## MASVS assessment

### MASVS-STORAGE — credential and data storage  ·  **PASS**
- Session (Cognito access key, secret, session token) is stored in the **Keychain** with
  `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` — device-bound, excluded from backups, unreadable while locked.
- The user's **password is never stored anywhere**, by the app or any server.
- Vehicle data is held in memory only; nothing is written to disk.
- No logging of credentials: log lines carry method, path and status only, never bodies or headers.

### MASVS-CRYPTO —  ·  **PASS**
- Transport is HTTPS/TLS 1.2+ to Stellantis endpoints. No custom crypto.
- AWS SigV4 implemented with **CryptoKit** (`HMAC<SHA256>`, `SHA256`) — no hand-rolled primitives.
- No secrets encrypted with hardcoded keys.

### MASVS-AUTH —  ·  **PARTIAL**
- ✅ Per-user authentication; no shared credential broker.
- ✅ Session expiry is checked before use.
- ⛔ **No token refresh.** Cognito credentials last ~1 hour; once expired the user must sign in again. Not a
  security hole, but it will read as a bug in review. Fix: refresh via the same exchange before expiry.
- ⛔ **No re-authentication for destructive commands.** Remote start/lock should require Face ID (or the
  account PIN) each time, not just an unlocked phone.

### MASVS-NETWORK —  ·  **FAIL (public build)**
- ⛔ `Info.plist` still carries **ATS exceptions for two raw IP addresses** (the personal backend) with insecure
  HTTP allowed. Those must be **removed from the public build** — App Review asks why, and the answer right now
  is "so the app can talk to a home server over plain HTTP". Unacceptable for a shipped app.
- ⛔ The **shared backend token was hardcoded in the binary** (`<redacted>`, present in `Shared/JeepAPI.swift` and
  `healthcheck.sh`). Anyone could extract it with `strings` and drive the owner's backend.
  **Fixed:** public builds now compile `BackendToken.value = ""`; verified the token no longer appears in the
  public binary. Personal builds keep it.
- Decision: **no certificate pinning.** Stellantis rotates Amazon-issued certs; pinning would break the app for
  every user on rotation, which is a worse failure than the theoretical MITM it prevents on a TLS-1.2+ API.

### MASVS-PLATFORM —  ·  **PARTIAL**
- ✅ Password field is `SecureField`; no pasteboard exposure of credentials.
- ✅ No third-party SDKs, no analytics, no ad libraries — nothing to leak data sideways.
- ⛔ **App-switcher snapshot shows the vehicle's mapped location.** Add a privacy overlay on
  `sceneWillResignActive` so the switcher shows a blank card instead.
- Not implemented, by choice: jailbreak detection, anti-debugging. Low value for this app; they mainly break
  legitimate users and add maintenance.

### MASVS-CODE —  ·  **PASS**
- No `eval`, no dynamic code loading, no WebView.
- SwiftLint clean (0 findings) and wired into CI via `fastlane lint`.
- No secrets in the repository (`.env` is gitignored and never committed; verified with `git ls-files`).

### MASVS-RESILIENCE —  ·  **PARTIAL**
- ✅ **Command debounce added:** a repeat press within 2.5 s is ignored — closes the accidental double-fire
  seen when the second driver pressed Lock twice.
- ✅ Safe-mode build (`-D SAFE_CONFIRM`) asks before every command.
- ⛔ No integrity/tamper checks. Acceptable: the app holds no local secrets worth extracting beyond a
  short-lived token.

### MASVS-PRIVACY —  ·  **PASS**
- No analytics, no tracking, no data leaves the device except to Stellantis under the user's own account.
- Location is displayed, never stored or transmitted elsewhere.
- Privacy policy published in `docs/privacy-policy.md`; the App Privacy answer is truthfully
  "Data Not Collected".

---

## Action list before submission

| # | Item | Severity | Effort |
| --- | --- | --- | --- |
| 1 | Remove ATS exceptions from the public build's Info.plist | **High** | 1 h |
| 2 | Finish the on-device data path so the public build needs no backend at all | **High** | 2–3 d |
| 3 | Face ID / PIN re-auth before lock, unlock, start, panic | Medium | 4 h |
| 4 | Token refresh instead of forced re-login every hour | Medium | 3 h |
| 5 | Privacy overlay for the app switcher | Low | 30 m |
| 6 | Rotate any backend token before a public release | **High** | 15 m |

Item 6 matters even though the code is fixed: the value is in commit history on this machine, so treat it as
compromised and generate a new one when the public build stops depending on the backend.

---

## Residual risk

1. **Stellantis can change the API** — not a security risk to the user, but a hard failure mode for every user at once.
2. **A compromised device** exposes whatever the Keychain gives up; `WhenUnlockedThisDeviceOnly` is the correct
   ceiling for this class of app.
3. **The unofficial API relationship** means there is no security contact at Stellantis if something goes wrong.
