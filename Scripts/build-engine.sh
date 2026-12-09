#!/usr/bin/env bash
#
# Builds the console engine: chiaki-ng compiled for iOS as ChiakiKit.xcframework.
#
#   bash Scripts/build-engine.sh            # device and simulator slices
#   SLICES=sim bash Scripts/build-engine.sh # simulator only (quick check)
#
# The result is Frameworks/ChiakiKit.xcframework, which the app's target links
# through Frameworks/Package.swift, so Streaming/ChiakiEngine.swift compiles
# against the engine here instead of the "no engine" path. Building the app after
# this is all that is left.
#
# Where this comes from: the iOS build of chiaki-ng's library, its two dependencies
# and the small C bridge (ck_bridge) are the work of the iPlay5 project, which is
# AGPL-3.0-only like this app. This script fetches that project at a pinned tag and
# builds its ChiakiKit target, so the recipe is the one that is known to work
# rather than a second, unproven port. iPlay5 is credited in
# THIRD-PARTY-NOTICES.md, and its source is published at the address below.
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IPLAY5_REPO="${IPLAY5_REPO:-https://github.com/reefbarman/iPlay5.git}"
IPLAY5_TAG="${IPLAY5_TAG:-v0.14.6}"
WORK="$ROOT/Engine/build"
SRC="$WORK/iPlay5"
OUT="$ROOT/Frameworks"
SLICES="${SLICES:-ios sim}"
CONFIG="${CONFIG:-Release}"

command -v cmake >/dev/null || { echo "cmake is needed: brew install cmake" >&2; exit 1; }
command -v ninja >/dev/null || { echo "ninja is needed: brew install ninja" >&2; exit 1; }

mkdir -p "$WORK" "$OUT"

if [ ! -d "$SRC/.git" ]; then
	echo "Fetching iPlay5 $IPLAY5_TAG (the iOS build of chiaki-ng)…"
	git clone --depth 1 --branch "$IPLAY5_TAG" \
		--recurse-submodules --shallow-submodules \
		"$IPLAY5_REPO" "$SRC"
else
	echo "Using the checkout already in $SRC"
fi

echo "Building ChiakiKit for: $SLICES ($CONFIG)"
CONFIG="$CONFIG" SLICES="$SLICES" "$SRC/scripts/build-chiaki.sh"

BUILT="$SRC/Frameworks/ChiakiKit.xcframework"
[ -d "$BUILT" ] || { echo "The build finished without producing ChiakiKit.xcframework" >&2; exit 1; }

rm -rf "$OUT/ChiakiKit.xcframework"
cp -R "$BUILT" "$OUT/ChiakiKit.xcframework"

echo
echo "Built $OUT/ChiakiKit.xcframework"
echo "Build the app: the target links it through Frameworks/Package.swift."
