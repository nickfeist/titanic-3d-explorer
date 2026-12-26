#!/bin/sh
# Builds the standalone macOS app into build/.
#
# usage: sh tools/build_app.sh [--open]
#
# Needs Godot 4.8 with its export templates, and Xcode with the Metal toolchain
# (xcodebuild -downloadComponent MetalToolchain) so that shaders are baked in.
# The export opens a window for a moment: baking shaders needs the graphics chip.
# GODOT and DEVELOPER_DIR can be set to use other installs.
set -eu

cd "$(dirname "$0")/.."

godot="${GODOT:-godot}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
name="RMS_Titanic_3D_Explorer.app"

fail() { echo "build_app: $*" >&2; exit 1; }

open_after=false
case "${1:-}" in
	"") ;;
	--open) open_after=true ;;
	*) fail "unknown option $1 (usage: sh tools/build_app.sh [--open])" ;;
esac

command -v "$godot" >/dev/null || fail "Godot not found. Set GODOT to its path."
case "$("$godot" --version)" in
	4.8.*) ;;
	*) fail "Godot 4.8 is needed, found $("$godot" --version)" ;;
esac
xcrun -f metal >/dev/null 2>&1 || fail "no Metal toolchain under $DEVELOPER_DIR"

# Stops Godot from importing, and packing, anything already in build/.
mkdir -p build
touch build/.gdignore

# Export beside the old app, so that a failed build leaves it in place.
staging=build/staging
rm -rf "$staging"
mkdir -p "$staging"

# run LOG ARGS... : Godot can exit 0 after an error, so the log is checked too.
run() {
	log="build/$1.log"
	shift
	"$godot" "$@" >"$log" 2>&1 || { tail -20 "$log" >&2; fail "Godot failed, see $log"; }
	if grep -q 'ERROR:' "$log"; then
		grep -A2 'ERROR:' "$log" | head -20 >&2
		fail "Godot reported errors, see $log"
	fi
}

echo "Importing assets..."
run import --headless --import
echo "Exporting..."
run export --export-release macOS "$staging/$name"
[ -d "$staging/$name/Contents/MacOS" ] || fail "no app was written, see build/export.log"

rm -rf "build/$name"
mv "$staging/$name" "build/$name"
rmdir "$staging"
echo "Built build/$name ($(du -sh "build/$name" | cut -f1))"
if $open_after; then open "build/$name"; fi
