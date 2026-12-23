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
xcrun swiftc Sources/Core/*.swift Tests/PeerTests.swift -o .build/PeerTests
.build/PeerTests
xcrun swiftc Sources/Core/*.swift Tests/StartTests.swift -o .build/StartTests
.build/StartTests
if [[ -d .build/EdgePair.app/Contents/Helpers ]]; then
    if grep -rE 'AirDrop[.]app|/usr/bin/open|showDiscovery[(]' Sources/Engine; then
        echo "Unexpected Finder launch in helper." >&2
        exit 1
    fi
fi
xcrun swiftc Sources/Core/*.swift Tests/SwitchTests.swift -o .build/SwitchTests
.build/SwitchTests
xcrun swiftc Sources/Core/*.swift Tests/ReceiverTests.swift -o .build/ReceiverTests
.build/ReceiverTests
