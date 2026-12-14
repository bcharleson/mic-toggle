#!/bin/sh
set -eu
cd "$(dirname "$0")"
target="$(uname -m)-apple-macosx13.0"
mkdir -p build
case "${1:-build}" in
    test)
        xcrun swiftc -target "$target" -swift-version 5 Sources/Controller.swift Sources/Cue.swift Sources/Direct.swift Sources/Shortcut.swift Sources/MicIcon.swift Tests/main.swift -o build/tests
        build/tests
        ;;
    build)
        app="build/Mic Toggle.app"
        mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/MicToggle.iconset
        xcrun swiftc -target "$target" -swift-version 5 Sources/Controller.swift Sources/Cue.swift Sources/MicIcon.swift Tools/main.swift -o build/icons
        build/icons
        iconutil -c icns build/MicToggle.iconset -o "$app/Contents/Resources/MicToggle.icns"
        plutil -lint Info.plist
        cp Info.plist "$app/Contents/Info.plist"
        xcrun swiftc -target "$target" -swift-version 5 -O Sources/*.swift -o "$app/Contents/MacOS/MicToggle"
        codesign --force --sign - "$app"
        codesign --verify --strict --verbose "$app"
        ;;
    *) echo "Usage: ./build.sh [build|test]" >&2; exit 2 ;;
esac
