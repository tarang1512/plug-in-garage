# Plug-in Garage

An iOS client for a plug-in hybrid vehicle's **own** connected-services account. It shows what the car reports — charge level, fuel, range, tyre pressures, odometer, location, trips, recalls, service history, health warnings — and can send lock, unlock and remote-start commands.

**Unofficial.** Not affiliated with, endorsed by, sponsored by, or supported by any vehicle manufacturer. No manufacturer code, logos or content are included. Access uses the connected-services subscription the owner already pays for.

## Live on the App Store

Plug-in Garage is live on the App Store: https://apps.apple.com/app/id6848924547

App Store screenshots: see `screenshots/`

## Why it exists

The manufacturer's app is the only way to reach this data, and it is slow and cluttered. This presents the same data plainly, states when a value is missing instead of showing a fake zero, and reports what the vehicle actually did rather than implying success.

## How authentication works

Everything happens on the device:

1. Account login against the manufacturer's sign-in service (Gigya).
2. That session is exchanged for an identity token, then temporary AWS Cognito credentials.
3. Every vehicle call is signed with AWS Signature V4 and sent straight to the manufacturer's API.

Your password is never stored and never leaves the device. The access token lives in the Keychain, marked device-only, and is deleted when you sign out. **There is no server operated by this project** — nothing to breach, nothing to retain.

> One deliberate detail worth knowing: the canonical request path must come from `URLComponents.percentEncodedPath`, not `URL.path`. `URL.path` drops a trailing slash, which makes every signed request fail with `403 INVALID_SIGNATURE`.


## Configuration

The manufacturer's web client identifies itself with public API keys. They are not user credentials, but they are not ours to redistribute either, so this repository ships placeholders:

```
YOUR_GIGYA_API_KEY      sign-in service key
YOUR_VEHICLE_API_KEY    vehicle API key
YOUR_MFA_API_KEY        PIN-authentication gateway key
```

Fill them in `Shared/JeepAuth.swift` and `Shared/JeepCloud.swift` with the values your own session uses. Nothing works until you do — the app will fail at sign-in, which is the correct failure mode: no hidden defaults.

## Build

```bash
brew install xcodegen
cd ios/JeepControls
xcodegen generate
open JeepControls.xcodeproj
```

Set your own `DEVELOPMENT_TEAM` in `project.yml`. The `Public` configuration (`REQUIRE_LOGIN`) is the shipping flavour: on-device auth, demo mode, no backend. Without it the app expects a personal backend at `BackendConfig.baseURL`.

## Demo mode

The first screen offers "Preview with sample data". Every tab loads with fabricated values in the real response shape and commands return a simulated result, so the UI can be explored without an account or a vehicle.

## Layout

```
ios/JeepControls/
  Shared/            auth, SigV4 signing, cloud client, models, demo fixtures
  JeepControls/      SwiftUI screens (Vehicle, Energy, Stats, History, Profile)
  JeepControlsWidget App Group widget reading an app-pushed snapshot
  fastlane/          lanes: lint, beta, screenshots, metadata, release, ship
docs/                privacy policy, security review, API notes
```

## Privacy

No analytics, no advertising SDKs, no tracking, no third-party data sharing. See `docs/privacy-policy.md`.

## Licence

MIT — see `LICENSE`.
