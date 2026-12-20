#!/bin/bash
# Builds the Public (App Store) flavour to an .ipa using the verified path:
# xcodebuild + App Store Connect API key for automatic signing.
set -euo pipefail
cd "$(dirname "$0")/.."

KEY_PATH="${ASC_KEY_PATH:?ASC_KEY_PATH not set}"
KEY_ID="${ASC_KEY_ID:?ASC_KEY_ID not set}"
ISSUER="${ASC_ISSUER_ID:?ASC_ISSUER_ID not set}"
OUT="$PWD/build/public"
ARCHIVE="$PWD/build/JeepControls.xcarchive"

rm -rf "$OUT" "$ARCHIVE"

xcodegen generate >/dev/null

xcodebuild -project JeepControls.xcodeproj -scheme JeepControls \
  -configuration Public -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$PWD/build/dd" -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_PATH" -authenticationKeyID "$KEY_ID" \
  -authenticationKeyIssuerID "$ISSUER" \
  archive

cat > "$PWD/build/ExportOptions.public.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>YOUR_TEAM_ID</string>
  <key>stripSwiftSymbols</key><true/>
  <key>compileBitcode</key><false/>
</dict>
</plist>
PLIST

xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT" \
  -exportOptionsPlist "$PWD/build/ExportOptions.public.plist" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY_PATH" -authenticationKeyID "$KEY_ID" \
  -authenticationKeyIssuerID "$ISSUER"

ls -1 "$OUT"/*.ipa
