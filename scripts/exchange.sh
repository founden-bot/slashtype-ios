#!/bin/bash
# Run after build-for-testing with -derivedDataPath build/derived.
# Only the disposable simulator created here is ever modified.
set -euo pipefail
device=$(xcrun simctl create "Slashtype reply test" "com.apple.CoreSimulator.SimDeviceType.${1:-iPhone-17-Pro}" "com.apple.CoreSimulator.SimRuntime.iOS-${2:-26-5}")
cleanup() {
    xcrun simctl shutdown "$device" || true
    xcrun simctl delete "$device"
}
trap cleanup EXIT
boot() {
    xcrun simctl boot "$device"
    xcrun simctl bootstatus "$device" -b > /dev/null
}
app=build/derived/Build/Products/Debug-iphonesimulator/Slashtype.app
check() {
    local log=build/"$1".log
    xcodebuild test-without-building -project Slashtype.xcodeproj -scheme Slashtype -derivedDataPath build/derived \
        -destination "id=$device" -parallel-testing-enabled NO "-only-testing:SlashtypeUITests/ExchangeTests/$1" > "$log" 2>&1 || { tail -25 "$log"; exit 1; }
    grep -E "Test Case .*ExchangeTests.*$1.*passed" "$log"
}
boot
xcrun simctl install "$device" "$app"
xcrun simctl spawn "$device" defaults write -g AppleKeyboards -array co.slashtype.ios.keyboard "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji"
xcrun simctl spawn "$device" defaults write -g AppleKeyboardsExpanded -int 1
xcrun simctl spawn "$device" pluginkit -e use -i co.slashtype.ios.keyboard
xcrun simctl shutdown "$device"
boot
check testSend
home=$(xcrun simctl getenv "$device" HOME)
url=$(python3 - "$home" <<'PY'
import json,sys
from pathlib import Path
doc=next((Path(sys.argv[1]) / 'Containers/Shared/AppGroup').rglob('Slashtype.slashtype'))
data=json.loads(doc.read_bytes())
assert data["format"]=="co.slashtype.replies" and data["version"]==1
assert [s["keyword"] for s in data["snippets"]]==["/pickup","/return","/hours"]
assert all(set(s)=={"keyword","name","text"} for s in data["snippets"])
print(doc.as_uri())
PY
)
xcrun simctl terminate "$device" co.slashtype.ios 2>/dev/null || true
xcrun simctl install "$device" "$app"
xcrun simctl launch "$device" co.slashtype.ios -welcomed YES -samples YES -AppleLanguages '(en)'
xcrun simctl openurl "$device" "$url"
check testReceive
