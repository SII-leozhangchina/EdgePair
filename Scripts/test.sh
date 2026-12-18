#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
mkdir -p .build
xcrun swiftc Sources/Core/*.swift Tests/Safety.swift -o .build/Safety
.build/Safety
if nm -u .build/Safety | grep -q CFPreferencesSet; then
    echo "Unsafe test executable." >&2
    exit 1
fi
if [[ -d .build/EdgePair.app ]]; then
    codesign --verify --strict --deep .build/EdgePair.app
    if otool -L .build/EdgePair.app/Contents/MacOS/EdgePair | grep -q 'UniversalControl.framework'; then
        echo "Private framework unexpectedly linked into GUI." >&2
        exit 1
    fi
fi
