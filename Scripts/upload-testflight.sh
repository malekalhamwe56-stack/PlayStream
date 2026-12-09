#!/usr/bin/env bash
#
# Signs PlayStream with an Apple Developer account and sends it to TestFlight,
# for internal testing only. Needs a Mac with Xcode; the TestFlight workflow
# runs it on GitHub.
#
# Needs: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (an App Store Connect API key
# with the Admin role) and APPLE_TEAM_ID.
# Optional: BUNDLE_PREFIX, BUILD_NUMBER.
# DRY_RUN=1 stops before anything is sent to Apple and needs no key.
#
# The work happens on a copy, so the project's own identifiers are not changed.
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SLICE="$ROOT/Frameworks/ChiakiKit.xcframework/ios-arm64"
PREFIX="${BUNDLE_PREFIX:-com.malekalhamwe56}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
DRY_RUN="${DRY_RUN:-0}"

if [ "$DRY_RUN" != 1 ]; then
	for name in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8 APPLE_TEAM_ID; do
		[ -n "${!name:-}" ] || { echo "error: the secret $name is not set" >&2; exit 1; }
	done
	case "$ASC_KEY_P8" in
		*"BEGIN PRIVATE KEY"*) ;;
		*) echo "error: ASC_KEY_P8 must hold the whole .p8 file, BEGIN and END lines included" >&2; exit 1 ;;
	esac
fi

[ -f "$SLICE/libChiakiKit.a" ] || { echo "error: build the engine first (Scripts/build-engine.sh)" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/src"
(cd "$ROOT" && tar --exclude=./.git --exclude=./build --exclude=./Frameworks -cf - .) | (cd "$WORK/src" && tar -xf -)
cd "$WORK/src"

grep -rl 'com\.organizationName' PlayStream PlayStreamWidgetExtension PlayStream.xcodeproj/project.pbxproj |
	while read -r file; do
		sed -i '' "s/com\.organizationName/$PREFIX/g" "$file"
	done
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" PlayStream/Info.plist

ARCHIVE="$WORK/PlayStream.xcarchive"
xcodebuild archive \
	-project PlayStream.xcodeproj \
	-scheme PlayStream \
	-configuration Release \
	-destination 'generic/platform=iOS' \
	-archivePath "$ARCHIVE" \
	CODE_SIGNING_ALLOWED=NO \
	DEVELOPMENT_TEAM="${APPLE_TEAM_ID:-}" \
	CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
	DEBUG_INFORMATION_FORMAT=dwarf-with-dsym \
	SWIFT_INCLUDE_PATHS="$SLICE/Headers" \
	LIBRARY_SEARCH_PATHS="$SLICE" \
	OTHER_LDFLAGS='$(inherited) -lChiakiKit' \
	>"$WORK/archive.log" 2>&1 ||
	{ grep -E "error:|\*\* " "$WORK/archive.log" | tail -40; exit 1; }

APP="$ARCHIVE/Products/Applications/PlayStream.app"
WIDGET="$APP/PlugIns/PlayStreamWidgetExtension.appex"

# An archive strips the app's symbols, so the engine is looked for in the dSYM.
nm "$ARCHIVE/dSYMs/PlayStream.app.dSYM/Contents/Resources/DWARF/PlayStream" | grep ck_session_create >/dev/null ||
	{ echo "error: the app was built without the engine library" >&2; exit 1; }
[ -f "$APP/PrivacyInfo.xcprivacy" ] || { echo "error: the privacy manifest is missing" >&2; exit 1; }

# The widget's folder is not synchronised with the project, so its manifest is
# copied in here.
cp PlayStreamWidgetExtension/PrivacyInfo.xcprivacy "$WIDGET/"

# An ad-hoc signature records the entitlements; the export below replaces it
# with the real one and keeps them.
codesign --force --sign - --entitlements PlayStreamWidgetExtension/PlayStreamWidgetExtension.entitlements "$WIDGET"
codesign --force --sign - --entitlements PlayStream/PlayStream.entitlements "$APP"
for bundle in "$APP" "$WIDGET"; do
	codesign -d --entitlements - "$bundle" 2>/dev/null | grep "group.$PREFIX" >/dev/null ||
		{ echo "error: the app group is missing from $(basename "$bundle")" >&2; exit 1; }
done

if [ "$DRY_RUN" = 1 ]; then
	echo "Dry run passed: archived and ready to sign as $PREFIX.PlayStream, build $BUILD_NUMBER"
	exit 0
fi

KEY="$WORK/AuthKey_$ASC_KEY_ID.p8"
(umask 077 && printf '%s\n' "$ASC_KEY_P8" >"$KEY")

cat >"$WORK/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>upload</string>
	<key>teamID</key><string>$APPLE_TEAM_ID</string>
	<key>signingStyle</key><string>automatic</string>
	<key>testFlightInternalTestingOnly</key><true/>
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST

# Only errors and results are printed: the logs of a public repository are public.
xcodebuild -exportArchive \
	-archivePath "$ARCHIVE" \
	-exportPath "$WORK/export" \
	-exportOptionsPlist "$WORK/ExportOptions.plist" \
	-allowProvisioningUpdates \
	-authenticationKeyPath "$KEY" \
	-authenticationKeyID "$ASC_KEY_ID" \
	-authenticationKeyIssuerID "$ASC_ISSUER_ID" \
	>"$WORK/export.log" 2>&1 ||
	{ grep -E "error:|error |ITMS|\*\* " "$WORK/export.log" | tail -40; exit 1; }

echo "Sent build $BUILD_NUMBER to App Store Connect. It appears under TestFlight once processed."
