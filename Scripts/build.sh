#!/bin/zsh
# No package manager, Apple account, network access or private entitlements.
set -euo pipefail
cd "${0:A:h}/.."
umask 022
sdk="$(xcrun --show-sdk-path)"
mkdir -p .build
stage="$(mktemp -d "$PWD/.build/stage.XXXXXXXX")"
out="$stage/EdgePair.app/Contents"
mkdir -p "$out"/{MacOS,Resources} "$stage/EdgePair.iconset"
flags=(-target arm64-apple-macos14.0 -swift-version 5 -O -file-prefix-map "$PWD"=. -debug-prefix-map "$PWD"=.)
if [[ "$(uname -m)" != arm64 ]]; then
    echo 'Build on an Apple silicon Mac.' >&2
    exit 1
fi
cp Sources/App/Info.plist "$out/Info.plist"
plutil -lint "$out/Info.plist"
xcrun swiftc "${flags[@]}" Sources/App/*.swift Sources/Core/*.swift -o "$out/MacOS/EdgePair"
xcrun swiftc -target arm64-apple-macos14.0 Scripts/Render.swift Sources/Core/*.swift Sources/App/{Artwork,Panel,Store}.swift -o "$stage/render"
"$stage/render" "$stage/EdgePair.iconset" --icon
iconutil --convert icns "$stage/EdgePair.iconset" -o "$out/Resources/EdgePair.icns"

# Compile just the ABI declarations into a module. No stub implementation
# is linked into the helper. The GUI itself never links the private framework.
if [[ "${1:-}" != "--diagnostics-only" ]]; then
    mkdir -p "$out/Helpers"
    xcrun swiftc -suppress-warnings -enable-library-evolution -emit-module -module-name UniversalControl \
        Sources/Engine/LayoutABI.swift -o "$stage/UniversalControl.swiftmodule"
    xcrun swiftc -O -file-prefix-map "$PWD"=. -debug-prefix-map "$PWD"=. -I "$stage" \
        -F "$sdk/System/Library/PrivateFrameworks" -framework UniversalControl \
        Sources/Core/*.swift Sources/Engine/{LayoutData,Plan,Run,Transaction,Existing,Scanner,NativeWake,Enable,DisplayRecovery,DisplayRun}.swift -o "$out/Helpers/EdgePairEngine"
    codesign --force --sign - "$out/Helpers/EdgePairEngine"
fi
app="$stage/EdgePair.app"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ -e .build/EdgePair.app ]]; then
    mv .build/EdgePair.app "$stage/previous.app"
fi
mv "$app" .build/EdgePair.app
if [[ "${1:-}" == "--previews" ]]; then
    mkdir -p .build/Previews
    "$stage/render" .build/Previews
fi
echo "Built $PWD/.build/EdgePair.app"
