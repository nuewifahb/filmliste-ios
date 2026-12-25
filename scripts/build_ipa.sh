#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Filmliste .ipa Build Script (macOS / Xcode 15+)
#
# Usage:
#   1) Unsigned .ipa (for AltStore, SideStore, Sideloadly, Feather):
#      ./scripts/build_ipa.sh unsigned
#
#   2) Signed .ipa (with Apple Developer Team ID):
#      ./scripts/build_ipa.sh signed YOUR_TEAM_ID
# ==============================================================================

MODE="${1:-unsigned}"
TEAM_ID="${2:-}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
PROJECT="$ROOT_DIR/Filmliste.xcodeproj"
SCHEME="Filmliste"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

if [[ "$MODE" == "unsigned" ]]; then
    echo "▸ Baue Release-Bundle (Ad-Hoc / Sideloading-ready für AltStore, SideStore, Sideloadly, Feather)..."
    xcodebuild build \
        -project "$PROJECT" \
        -scheme "$SCHEME" \
        -configuration Release \
        -sdk iphoneos \
        -derivedDataPath "$BUILD_DIR/DerivedData" \
        CODE_SIGN_IDENTITY="" \
        CODE_SIGNING_REQUIRED=NO \
        CODE_SIGNING_ALLOWED=NO

    APP_PATH="$BUILD_DIR/DerivedData/Build/Products/Release-iphoneos/Filmliste.app"
    mkdir -p "$BUILD_DIR/Payload"
    cp -R "$APP_PATH" "$BUILD_DIR/Payload/Filmliste.app"

    # Ad-hoc Mach-O signature (-): requires no Apple Developer account and ensures valid LC_CODE_SIGNATURE
    codesign --force --deep --sign - "$BUILD_DIR/Payload/Filmliste.app"

    (cd "$BUILD_DIR" && zip -qry "$BUILD_DIR/Filmliste.ipa" Payload)
    cp "$BUILD_DIR/Filmliste.ipa" "$BUILD_DIR/Filmliste-unsigned.ipa"
    rm -rf "$BUILD_DIR/Payload"
    echo "✓ Fertig: $BUILD_DIR/Filmliste.ipa"

elif [[ "$MODE" == "signed" ]]; then
    if [[ -z "$TEAM_ID" ]]; then
        echo "Fehler: Bitte Apple Developer TEAM_ID angeben: ./scripts/build_ipa.sh signed DEINE_TEAM_ID"
        exit 1
    fi

    echo "▸ Archiviere signiertes Release mit Team-ID $TEAM_ID..."
    ARCHIVE_PATH="$BUILD_DIR/Filmliste.xcarchive"
    xcodebuild archive \
        -project "$PROJECT" \
        -scheme "$SCHEME" \
        -configuration Release \
        -sdk iphoneos \
        -archivePath "$ARCHIVE_PATH" \
        DEVELOPMENT_TEAM="$TEAM_ID" \
        -allowProvisioningUpdates

    xcodebuild -exportArchive \
        -archivePath "$ARCHIVE_PATH" \
        -exportOptionsPlist "$ROOT_DIR/ExportOptions.plist" \
        -exportPath "$BUILD_DIR/Export" \
        -allowProvisioningUpdates

    echo "✓ Fertig: $BUILD_DIR/Export/Filmliste.ipa"
else
    echo "Unbekannter Modus '$MODE'. Nutze 'unsigned' oder 'signed <TEAM_ID>'."
    exit 1
fi
