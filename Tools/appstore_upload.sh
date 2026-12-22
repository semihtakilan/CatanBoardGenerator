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

echo "Archiving build $BUILD…"
xcodebuild archive \
  -project CatanBoardGenerator.xcodeproj -scheme CatanBoardGenerator -configuration Release \
  -destination "generic/platform=iOS" -archivePath "$OUT/BoardNight.xcarchive" \
  DEVELOPMENT_TEAM="$ASC_TEAM_ID" CURRENT_PROJECT_VERSION="$BUILD" "${AUTH[@]}" \
  | grep -E "error:|warning: .*(sign|provision)|ARCHIVE (SUCCEEDED|FAILED)" || true
[ -d "$OUT/BoardNight.xcarchive" ] || { echo "The archive was not made." >&2; exit 1; }

cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>upload</string>
	<key>teamID</key><string>$ASC_TEAM_ID</string>
	<key>signingStyle</key><string>automatic</string>
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

echo "Uploading to App Store Connect…"
xcodebuild -exportArchive -archivePath "$OUT/BoardNight.xcarchive" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" "${AUTH[@]}" \
  | grep -E "error:|EXPORT (SUCCEEDED|FAILED)|Upload" || true
echo "Build $BUILD: see App Store Connect > TestFlight for its processing state."
