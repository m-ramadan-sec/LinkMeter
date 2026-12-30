#!/bin/bash
# Build universal, ad-hoc signed local packages. No developer account needed.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Assets/Info.plist)
name="LinkMeter-$version-macOS"
mkdir -p .work dist
work=$(mktemp -d "$PWD/.work/package.XXXXXX")
trap 'rm -rf "$work"' EXIT
xcodebuild -project LinkMeter.xcodeproj -scheme LinkMeter -configuration Release \
  -derivedDataPath .work/DD -destination 'generic/platform=macOS' \
  ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  GCC_GENERATE_DEBUGGING_SYMBOLS=NO SWIFT_SERIALIZE_DEBUGGING_OPTIONS=NO DEBUG_INFORMATION_FORMAT="" build
products="$PWD/.work/DD/Build/Products/Release"
mkdir "$work/image" "$work/bin"
ditto --norsrc --noextattr "$products/LinkMeter.app" "$work/image/LinkMeter.app"
cp "$products/linkmeter-cli" "$work/bin/linkmeter"
cp LICENSE "$work/bin/"
cp LICENSE "$work/image/"
for binary in "$work/image/LinkMeter.app/Contents/MacOS/LinkMeter" "$work/bin/linkmeter"; do
  archs=$(lipo -archs "$binary")
  [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]
  codesign --verify --strict --all-architectures "$binary"
done
app="$work/image/LinkMeter.app"
codesign --verify --deep --strict "$app"
codesign -d --entitlements - --xml "$app" > "$work/entitlements.plist"
python3 - "$work/entitlements.plist" "$app/Contents/MacOS/LinkMeter" "$work/bin/linkmeter" <<'PYTHON'
import os, plistlib, sys
from pathlib import Path

# Check raw bytes across both slices, including any debug symbol maps.
paths = [os.fsencode(Path.home()), os.fsencode(Path.cwd()), b'/private/var/folders/']
for binary in sys.argv[2:]:
    data = Path(binary).read_bytes()
    if any(path in data for path in paths):
        sys.exit(f'Local build path found in {Path(binary).name}')

with open(sys.argv[1], 'rb') as built, open('Assets/LinkMeter.entitlements', 'rb') as expected:
    if plistlib.load(built) != plistlib.load(expected):
        sys.exit('Unexpected distribution entitlements')
PYTHON
(cd "$work/image" && zip -q -X -r "$work/$name.zip" LinkMeter.app LICENSE)
(cd "$work/bin" && zip -q -X "$work/$name-CLI.zip" linkmeter LICENSE)
ln -s /Applications "$work/image/Applications"
hdiutil create -volname LinkMeter -srcfolder "$work/image" -format UDZO -fs HFS+ "$work/$name.dmg"
hdiutil verify "$work/$name.dmg"
ditto --norsrc --noextattr "$work/image/LinkMeter.app" dist/LinkMeter.app
cp "$work/bin/linkmeter" dist/
mv "$work/$name.zip" "$work/$name-CLI.zip" "$work/$name.dmg" dist/
(cd dist && shasum -a 256 "$name.zip" "$name-CLI.zip" "$name.dmg" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
