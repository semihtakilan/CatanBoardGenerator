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
# The archive is made unsigned and signed for distribution when it is exported: a signed
# archive needs a development profile, and that needs a registered device on the team.
# The export signs with the keychain in ~/.appstoreconnect/signing when there is one
# (ASC_SIGNING_DIR and ASC_PROFILE_NAME override where and which profile).
set -euo pipefail

: "${ASC_KEY_ID:?set it to the Key ID of the API key}"
: "${ASC_ISSUER_ID:?set it to the Issuer ID of the API key}"
: "${ASC_TEAM_ID:?set it to the Team ID of the developer team}"
KEY="${ASC_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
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
if [ -f "$KEYCHAIN" ]; then
  security unlock-keychain -p "$(cat "$SIGN_DIR/keychain_password")" "$KEYCHAIN"
  OLD_LIST=()
  while IFS= read -r line; do OLD_LIST+=("$line"); done < <(security list-keychains -d user | sed -e 's/^ *"//' -e 's/"$//')
  trap 'security list-keychains -d user -s "${OLD_LIST[@]}"' EXIT
  security list-keychains -d user -s "$KEYCHAIN" "${OLD_LIST[@]}"
  SIGNING="<key>signingStyle</key><string>manual</string>
	<key>signingCertificate</key><string>Apple Distribution</string>
	<key>provisioningProfiles</key><dict><key>$BUNDLE_ID</key><string>$PROFILE</string></dict>"
else
  SIGNING="<key>signingStyle</key><string>automatic</string>"
fi

cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>upload</string>
	<key>teamID</key><string>$ASC_TEAM_ID</string>
	$SIGNING
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

echo "Uploading to App Store Connect..."
xcodebuild -exportArchive -archivePath "$OUT/BoardNight.xcarchive" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" "${AUTH[@]}" > "$OUT/export.log" 2>&1 || true
grep -E "error:|EXPORT (SUCCEEDED|FAILED)|Upload succeeded" "$OUT/export.log" || true
grep -q "EXPORT SUCCEEDED" "$OUT/export.log" || { echo "The upload failed: see $OUT/export.log" >&2; exit 1; }
echo "Build $BUILD is uploaded: App Store Connect > TestFlight shows its processing state."
