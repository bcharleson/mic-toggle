#!/bin/sh
set -eu
cd "$(dirname "$0")"
target="$(uname -m)-apple-macosx13.0"
mkdir -p build
# Use only the pinned public value. A private seed is also 32 bytes, so
# accepting an arbitrary Base64 value from the environment is unsafe.
configure_release() {
    public_key=$(cat SparklePublicKey.txt)
    if [ -z "$public_key" ] || [ "${SPARKLE_PUBLIC_ED_KEY:-$public_key}" != "$public_key" ]; then
        echo "Sparkle public key does not match the project pin." >&2
        exit 1
    fi
    export SPARKLE_PUBLIC_ED_KEY="$public_key"
    compile_release_check
    build/release-check --configuration
}
compile_release_check() {
    xcrun swiftc -target "$target" -swift-version 5 Sources/Updates.swift Tools/ReleaseCheck.swift Tools/ReleaseMain.swift -o build/release-check
}
case "${1:-build}" in
    check-release)
        [ "$#" -eq 4 ] || { echo "Usage: sh build.sh check-release PREVIOUS_BUILD ZIP APPCAST" >&2; exit 2; }
        configure_release
        plist=$(mktemp build/archive-plist.XXXXXX)
        trap 'rm -f "$plist"' EXIT
        unzip -p "$3" 'Mic Toggle.app/Contents/Info.plist' > "$plist"
        build/release-check "$2" "$3" "$4" "$plist"
        ;;
    test)
        xcrun swiftc -target "$target" -swift-version 5 Sources/Controller.swift Sources/Cue.swift Sources/Direct.swift Sources/Shortcut.swift Sources/KeyBinding.swift Sources/MicIcon.swift Sources/MicHUD.swift Sources/Updates.swift Sources/Settings.swift Tools/ReleaseCheck.swift Tests/UpdateTests.swift Tests/main.swift -o build/tests
        build/tests
        ;;
    test-sparkle)
        app="build/Mic Toggle.app"
        frameworks="$app/Contents/Frameworks"
        codesign --verify --deep --all-architectures --strict "$app"
        xcrun swiftc -target "$target" -swift-version 5 -F "$frameworks" -framework Sparkle \
            -Xlinker -rpath -Xlinker '@executable_path/Mic Toggle.app/Contents/Frameworks' \
            Sources/Updates.swift Sources/SparkleDriver.swift Tests/SparkleSmoke.swift -o build/sparkle-tests
        build/sparkle-tests "$PWD/$app"
        ;;
    build|universal)
        if [ -n "${SPARKLE_FEED_URL:-}${SPARKLE_PUBLIC_ED_KEY:-}" ]; then
            configure_release
        fi
        sh Tools/sparkle.sh
        sparkle=build/deps/Sparkle
        app="build/Mic Toggle.app"
        mkdir -p "$app/Contents/Frameworks"
        ditto "$sparkle/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
        mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/MicToggle.iconset
        xcrun swiftc -target "$target" -swift-version 5 Sources/Controller.swift Sources/Cue.swift Sources/MicIcon.swift Tools/main.swift -o build/icons
        build/icons
        iconutil -c icns build/MicToggle.iconset -o "$app/Contents/Resources/MicToggle.icns"
        plutil -lint Info.plist
        cp Info.plist "$app/Contents/Info.plist"
        cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
        if [ -n "${SPARKLE_FEED_URL:-}${SPARKLE_PUBLIC_ED_KEY:-}" ]; then
            plutil -insert SUFeedURL -string "$SPARKLE_FEED_URL" "$app/Contents/Info.plist"
            plutil -insert SUPublicEDKey -string "$SPARKLE_PUBLIC_ED_KEY" "$app/Contents/Info.plist"
        fi
        compile_app() {
            xcrun swiftc -target "$1" -swift-version 5 -O -F "$sparkle" -framework Sparkle \
                -Xlinker -rpath -Xlinker '@executable_path/../Frameworks' Sources/*.swift -o "$2"
        }
        binary="$app/Contents/MacOS/MicToggle"
        if [ "${1:-build}" = universal ]; then
            for arch in arm64 x86_64; do
                compile_app "$arch-apple-macosx13.0" "build/MicToggle-$arch"
            done
            xcrun lipo -create build/MicToggle-arm64 build/MicToggle-x86_64 -output "$binary"
        else
            compile_app "$target" "$binary"
        fi
        codesign --force --sign - "$app"
        codesign --verify --deep --all-architectures --strict --verbose "$app"
        ;;
    *) echo "Usage: ./build.sh [build|universal|test|test-sparkle|check-release]" >&2; exit 2 ;;
esac
