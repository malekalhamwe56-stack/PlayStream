#!/usr/bin/env bash
#
# Builds PlayStream with the console engine linked and packs it as an unsigned
# IPA, to be signed and installed with a sideloading tool.
#
#   Scripts/package-ipa.sh      # result: build/PlayStream-unsigned.ipa
#
# The Xcode project is not changed: the engine library is handed to xcodebuild
# on the command line. It is built first when it is not there yet.
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
XCFRAMEWORK="$ROOT/Frameworks/ChiakiKit.xcframework"
SLICE="$XCFRAMEWORK/ios-arm64"
BUILD="$ROOT/build"

if [ ! -f "$SLICE/libChiakiKit.a" ]; then
	SLICES=ios "$ROOT/Scripts/build-engine.sh"
fi

xcodebuild \
	-project "$ROOT/PlayStream.xcodeproj" \
	-scheme PlayStream \
	-configuration Release \
	-destination 'generic/platform=iOS' \
	-derivedDataPath "$BUILD/DerivedData" \
	CODE_SIGNING_ALLOWED=NO \
	SWIFT_INCLUDE_PATHS="$SLICE/Headers" \
	LIBRARY_SEARCH_PATHS="$SLICE" \
	OTHER_LDFLAGS='$(inherited) -lChiakiKit' \
	build

APP="$BUILD/DerivedData/Build/Products/Release-iphoneos/PlayStream.app"

# A build that silently left the engine out would look fine and never stream.
nm "$APP/PlayStream" | grep ck_session_create >/dev/null ||
	{ echo "The app was built without the engine library" >&2; exit 1; }

rm -rf "$BUILD/Payload" "$BUILD/PlayStream-unsigned.ipa"
mkdir -p "$BUILD/Payload"
cp -R "$APP" "$BUILD/Payload/"
(cd "$BUILD" && zip -qry PlayStream-unsigned.ipa Payload)

echo "Built $BUILD/PlayStream-unsigned.ipa"
