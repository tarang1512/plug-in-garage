#!/usr/bin/env bash
set -euo pipefail

# TestFlight build script for JeepControls.
# Requires: Xcode 16+, valid Apple Developer team, App Store Connect API key.

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$PROJECT_DIR/JeepControls.xcodeproj"
SCHEME="JeepControls"
VERSION="1.0"
BUILD="1"
EXPORT_PLIST="$PROJECT_DIR/ExportOptions.plist"
ARCHIVE_PATH="$PROJECT_DIR/build/JeepControls.xcarchive"
EXPORT_PATH="$PROJECT_DIR/build/export"

TEAM_ID="${TEAM_ID:-YOUR_TEAM_ID}"

# Optional: App Store Connect API key for upload
ASC_ISSUER_ID="${ASC_ISSUER_ID:-}"
ASC_KEY_ID="${ASC_KEY_ID:-}"
ASC_KEY_PATH="${ASC_KEY_PATH:-}"

if [[ "$TEAM_ID" == "YOUR_TEAM_ID" ]]; then
    echo "ERROR: set TEAM_ID environment variable"
    exit 1
fi

mkdir -p "$PROJECT_DIR/build"

echo "==> Archiving..."
xcodebuild -project "$PROJECT" \
    -scheme "$SCHEME" \
    -sdk iphoneos \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    CURRENT_PROJECT_VERSION="$BUILD" \
    MARKETING_VERSION="$VERSION" \
    DEVELOPMENT_TEAM="$TEAM_ID" \
    CODE_SIGN_STYLE="Manual" \
    clean archive

echo "==> Exporting IPA..."
xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportOptionsPlist "$EXPORT_PLIST" \
    -exportPath "$EXPORT_PATH"

IPA=$(find "$EXPORT_PATH" -name "*.ipa" | head -n 1)
echo "==> IPA: $IPA"

if [[ -n "$ASC_ISSUER_ID" && -n "$ASC_KEY_ID" && -n "$ASC_KEY_PATH" ]]; then
    echo "==> Uploading to TestFlight..."
    xcrun altool --upload-app \
        --type ios \
        --file "$IPA" \
        --apiKey "$ASC_KEY_ID" \
        --apiIssuer "$ASC_ISSUER_ID" \
        --verbose
else
    echo "==> Skipping upload. Set ASC_ISSUER_ID, ASC_KEY_ID, ASC_KEY_PATH to upload automatically."
fi

echo "==> Done"
