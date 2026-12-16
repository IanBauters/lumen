#!/bin/bash
# Builds Lumen.app with the Command Line Tools only (no Xcode) and installs it in /Applications.
# The app runs on both Intel Macs (like the 2019 iMac) and Apple silicon Macs.
#
#   ./build.sh                 build + install into /Applications (macOS asks for an admin name/password)
#   ./build.sh --no-install    only build, the app ends up in ./build/Lumen.app
set -euo pipefail

APP="Lumen"
cd "$(dirname "$0")"

if ! command -v swift >/dev/null 2>&1; then
    echo "Swift isn't available. Install the Command Line Tools first:  xcode-select --install"
    exit 1
fi

echo "> Compiling for Apple silicon..."
swift build -c release --triple arm64-apple-macosx14.0
ARM_BIN="$(swift build -c release --triple arm64-apple-macosx14.0 --show-bin-path)/${APP}"

echo "> Compiling for Intel..."
swift build -c release --triple x86_64-apple-macosx14.0
INTEL_BIN="$(swift build -c release --triple x86_64-apple-macosx14.0 --show-bin-path)/${APP}"

BUNDLE="build/${APP}.app"
echo "> Assembling ${BUNDLE}..."
rm -rf "${BUNDLE}"
mkdir -p "${BUNDLE}/Contents/MacOS" "${BUNDLE}/Contents/Resources"
lipo -create "${ARM_BIN}" "${INTEL_BIN}" -output "${BUNDLE}/Contents/MacOS/${APP}"
cp Resources/Info.plist "${BUNDLE}/Contents/Info.plist"
if [[ -f Resources/AppIcon.icns ]]; then
    cp Resources/AppIcon.icns "${BUNDLE}/Contents/Resources/AppIcon.icns"
    /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "${BUNDLE}/Contents/Info.plist" 2>/dev/null || true
fi

echo "> Signing (ad-hoc, for this Mac)..."
codesign --force --sign - --timestamp=none "${BUNDLE}"

if [[ "${1:-}" == "--no-install" ]]; then
    echo "OK: Built ${PWD}/${BUNDLE}"
    exit 0
fi

echo "> Installing to /Applications (macOS will ask for an administrator)..."
SRC="${PWD}/${BUNDLE}"
osascript - "${SRC}" <<'APPLESCRIPT'
on run argv
    set src to item 1 of argv
    do shell script "pkill -x Lumen || true; rm -rf /Applications/Lumen.app && ditto " & quoted form of src & " /Applications/Lumen.app" with administrator privileges
end run
APPLESCRIPT

echo "OK: Installed /Applications/${APP}.app"
open "/Applications/${APP}.app"
