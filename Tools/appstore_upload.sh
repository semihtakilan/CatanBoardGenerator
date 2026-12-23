#!/bin/bash
# Builds the app for the App Store and uploads it to App Store Connect.
#
# Needs an App Store Connect API key (Users and Access > Integrations > App Store
# Connect API). Keep the key file out of the repository: its usual home is
#   ~/.appstoreconnect/private_keys/AuthKey_<KEY ID>.p8
#
#   ASC_KEY_ID=ABC123DEFG ASC_ISSUER_ID=<issuer uuid> ASC_TEAM_ID=<team id> Tools/appstore_upload.sh
#
# ASC_KEY_PATH overrides where the key file is. The build number is the time of the
# build (year, month, day, hour, minute), so every upload has a higher one.
#
# The archive is made unsigned: a signed archive needs a development profile, and that
# needs a registered device on the team. The script then signs the archived app itself
# with the distribution certificate and the app's entitlements (iCloud, push), because
# the export only carries over entitlements it finds in the archive's signature. The
# export signs for the store with the keychain in ~/.appstoreconnect/signing when there
# is one (ASC_SIGNING_DIR and ASC_PROFILE_NAME override where and which profile).
#
# Before anything is uploaded the exported app is checked: it must carry the iCloud
# container and the push entitlement, or parties would fail on every phone.
# ASC_SKIP_UPLOAD=1 stops after that check.
set -euo pipefail

# The three values may also be kept next to the key, so the script runs with no arguments:
# ~/.appstoreconnect/issuer_id and ~/.appstoreconnect/team_id hold one line each, and the
# Key ID is read from the name of the only key file in ~/.appstoreconnect/private_keys.
ASC_HOME="$HOME/.appstoreconnect"
if [ -z "${ASC_KEY_ID:-}" ]; then
  FOUND=("$ASC_HOME"/private_keys/AuthKey_*.p8)
  [ "${#FOUND[@]}" -eq 1 ] && [ -f "${FOUND[0]}" ] && ASC_KEY_ID="$(basename "${FOUND[0]}" .p8)" && ASC_KEY_ID="${ASC_KEY_ID#AuthKey_}"
fi
[ -z "${ASC_ISSUER_ID:-}" ] && [ -f "$ASC_HOME/issuer_id" ] && ASC_ISSUER_ID="$(tr -d '[:space:]' < "$ASC_HOME/issuer_id")"
[ -z "${ASC_TEAM_ID:-}" ] && [ -f "$ASC_HOME/team_id" ] && ASC_TEAM_ID="$(tr -d '[:space:]' < "$ASC_HOME/team_id")"
: "${ASC_KEY_ID:?set it to the Key ID of the API key}"
: "${ASC_ISSUER_ID:?set it to the Issuer ID of the API key}"
: "${ASC_TEAM_ID:?set it to the Team ID of the developer team}"
KEY="${ASC_KEY_PATH:-$ASC_HOME/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
[ -f "$KEY" ] || { echo "No API key file at $KEY" >&2; exit 1; }

cd "$(dirname "$0")/.."
OUT="${TMPDIR:-/tmp}/boardnight-appstore"
rm -rf "$OUT" && mkdir -p "$OUT"
BUILD="$(date +%Y%m%d%H%M)"
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")

echo "Archiving build ${BUILD}..."
xcodebuild archive \
  -project CatanBoardGenerator.xcodeproj -scheme CatanBoardGenerator -configuration Release \
  -destination "generic/platform=iOS" -archivePath "$OUT/BoardNight.xcarchive" \
  DEVELOPMENT_TEAM="$ASC_TEAM_ID" CURRENT_PROJECT_VERSION="$BUILD" CODE_SIGNING_ALLOWED=NO \
  | grep -E "error:|ARCHIVE (SUCCEEDED|FAILED)" || true
[ -d "$OUT/BoardNight.xcarchive" ] || { echo "The archive was not made." >&2; exit 1; }

# Signing. With a signing keychain in place the export signs with its Apple Distribution
# certificate and the named App Store profile. Without one, Xcode signs with a
# cloud-managed certificate, which needs an API key with the Admin role.
SIGN_DIR="${ASC_SIGNING_DIR:-$HOME/.appstoreconnect/signing}"
KEYCHAIN="$SIGN_DIR/signing.keychain-db"
PROFILE="${ASC_PROFILE_NAME:-Board Night App Store}"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c "Print :ApplicationProperties:CFBundleIdentifier" "$OUT/BoardNight.xcarchive/Info.plist")"
APP="$OUT/BoardNight.xcarchive/Products/Applications/BoardNight.app"
ENTITLEMENTS_SOURCE="CatanBoardGenerator/BoardNight.entitlements"
PB=/usr/libexec/PlistBuddy
if [ -f "$KEYCHAIN" ]; then
  security unlock-keychain -p "$(cat "$SIGN_DIR/keychain_password")" "$KEYCHAIN"
  OLD_LIST=()
  while IFS= read -r line; do OLD_LIST+=("$line"); done < <(security list-keychains -d user | sed -e 's/^ *"//' -e 's/"$//')
  trap 'security list-keychains -d user -s "${OLD_LIST[@]}"' EXIT
  security list-keychains -d user -s "$KEYCHAIN" "${OLD_LIST[@]}"

  # The app's entitlements as the store wants them, signed into the archived app.
  ENT="$OUT/store.entitlements"
  cp "$ENTITLEMENTS_SOURCE" "$ENT"
  $PB -c "Add :application-identifier string $ASC_TEAM_ID.$BUNDLE_ID" "$ENT"
  $PB -c "Add :com.apple.developer.team-identifier string $ASC_TEAM_ID" "$ENT"
  $PB -c "Set :aps-environment production" "$ENT"
  $PB -c "Add :com.apple.developer.icloud-container-environment string Production" "$ENT"
  IDENTITY="$(security find-identity -v -p codesigning "$KEYCHAIN" | awk '/Apple Distribution/ {print $2; exit}')"
  [ -n "$IDENTITY" ] || { echo "No Apple Distribution certificate in $KEYCHAIN" >&2; exit 1; }
  find "$APP" -type d -name "*.framework" -print0 | while IFS= read -r -d '' framework; do
    codesign --force --sign "$IDENTITY" --keychain "$KEYCHAIN" "$framework"
  done
  codesign --force --sign "$IDENTITY" --keychain "$KEYCHAIN" --entitlements "$ENT" --generate-entitlement-der "$APP"
  SIGNING="<key>signingStyle</key><string>manual</string>
	<key>signingCertificate</key><string>Apple Distribution</string>
	<key>provisioningProfiles</key><dict><key>$BUNDLE_ID</key><string>$PROFILE</string></dict>"
else
  SIGNING="<key>signingStyle</key><string>automatic</string>"
fi

# Writes the export's options: `$1` is "export" (an .ipa on disk) or "upload".
options() {
  cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>$1</string>
	<key>teamID</key><string>$ASC_TEAM_ID</string>
	$SIGNING
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST
}

# First to disk, to look at what would be uploaded.
echo "Exporting for the store..."
options export
xcodebuild -exportArchive -archivePath "$OUT/BoardNight.xcarchive" -exportPath "$OUT/check" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" "${AUTH[@]}" > "$OUT/check.log" 2>&1 || true
grep -E "error:|EXPORT (SUCCEEDED|FAILED)" "$OUT/check.log" || true
grep -q "EXPORT SUCCEEDED" "$OUT/check.log" || { echo "The export failed: see $OUT/check.log" >&2; exit 1; }
IPA="$(find "$OUT/check" -name "*.ipa" | head -1)"
[ -n "$IPA" ] || { echo "The export made no .ipa" >&2; exit 1; }
rm -rf "$OUT/ipa" && mkdir "$OUT/ipa" && unzip -q "$IPA" -d "$OUT/ipa"
codesign -d --entitlements - --xml "$OUT/ipa/Payload/BoardNight.app" > "$OUT/exported.entitlements" 2>/dev/null
for wanted in $($PB -c "Print :com.apple.developer.icloud-container-identifiers" "$ENTITLEMENTS_SOURCE" | grep iCloud); do
  grep -q "$wanted" "$OUT/exported.entitlements" || { echo "The exported app lacks the iCloud container $wanted: not uploading." >&2; exit 1; }
done
[ "$($PB -c "Print :aps-environment" "$OUT/exported.entitlements" 2>/dev/null)" = "production" ] \
  || { echo "The exported app lacks the push entitlement: not uploading." >&2; exit 1; }
[ "$($PB -c "Print :com.apple.developer.icloud-container-environment" "$OUT/exported.entitlements" 2>/dev/null)" = "Production" ] \
  || { echo "The exported app does not use iCloud's production environment: not uploading." >&2; exit 1; }
echo "The exported app carries its iCloud and push entitlements."
if [ -n "${ASC_SKIP_UPLOAD:-}" ]; then
  echo "Not uploaded (ASC_SKIP_UPLOAD). The app is at $IPA"
  exit 0
fi

echo "Uploading to App Store Connect..."
options upload
xcodebuild -exportArchive -archivePath "$OUT/BoardNight.xcarchive" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" "${AUTH[@]}" > "$OUT/export.log" 2>&1 || true
grep -E "error:|EXPORT (SUCCEEDED|FAILED)|Upload succeeded" "$OUT/export.log" || true
grep -q "EXPORT SUCCEEDED" "$OUT/export.log" || { echo "The upload failed: see $OUT/export.log" >&2; exit 1; }
echo "Build $BUILD is uploaded: App Store Connect > TestFlight shows its processing state."
