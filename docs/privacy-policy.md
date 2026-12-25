# Privacy Policy — Plug-in Garage

**Last updated:** 24 December 2026
**Applies to:** the "Plug-in Garage" iOS app ("the app")

## The short version

The app talks directly to your vehicle manufacturer's cloud service using the account you already have.
**We do not operate a server, we do not receive your data, and we cannot see your vehicle.**

## What the app handles, and where it goes

| Data | Where it goes | Do we receive it? |
| --- | --- | --- |
| Your Uconnect email and password | Sent directly from your device to Stellantis' sign-in service (`login-us.jeep.com`) over HTTPS | **No.** Never transmitted to us, never stored on the device |
| Access tokens issued after sign-in | Stored in the iOS Keychain on your device only | **No** |
| Vehicle data (charge, fuel, tyres, trips, location) | Retrieved directly from Stellantis' API and displayed on your device | **No.** Not uploaded anywhere |
| Vehicle location | Retrieved from Stellantis and displayed using Apple Maps; Apple location services may process coordinates | **No.** Not received or stored by the developer |

The app contains **no analytics, no advertising SDKs, no crash reporting SDKs, and no third-party trackers.**

## Sample data

The app offers a "Preview with sample data" mode. Everything shown in that mode is fabricated. It does not
contact any server and is clearly marked as sample data.

## Notifications

Command-result notifications are generated locally on your device. There is no push server, so nothing leaves
your phone to produce them.

## Data retention and deletion

- Signing out deletes the stored access token from the Keychain.
- To remove everything: use "Delete my data" in the app, or delete the app. No copies exist anywhere else,
  because we hold none.
- Your vehicle account itself is held by Stellantis; deleting data in this app does not close that account.

## Children

The app is not directed at children under 13 and collects no personal information.

## Changes

If the app ever adds a server component, this policy will be updated before that version ships, and the change
will be stated in the App Store release notes.

## Contact

Questions about this policy: **patelbot1512@gmail.com**

## Trademarks

Not affiliated with, endorsed by, or sponsored by Stellantis. "Jeep", "Uconnect" and related marks are the
property of their respective owners. This app uses the account and connected-services subscription you
already have with your vehicle manufacturer.

### Local diagnostics and widgets
The current app may keep diagnostic logs and widget information locally. The next app update keeps only non-sensitive diagnostic labels in memory, removes precise addresses from widget storage and clears vehicle-status caches at sign-out. Apple Maps and location services may process coordinates to show maps or resolve addresses. The developer receives none of this data.
