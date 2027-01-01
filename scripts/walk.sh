#!/bin/bash
# Runs the tests on the largest iPhone ("iphone") or iPad ("ipad") simulator, the App Store's picture sizes, and keeps
# their pictures in build/<kind>. Usage: walk.sh <iphone|ipad> <test>... (UITests/WalkTests.swift; "rules" for the typing rules,
# "probe" for a quick look at the keyboard (probe.sh),
# "shop" for the purchase. "shop" runs alone, on iOS 26.0 to 26.2: Apple's test shop does not work from the command line
# in later simulators, developer.apple.com/forums/thread/826971)
set -uo pipefail
KIND=$1; shift
mkdir -p "build/$KIND"
xcrun simctl list runtimes | grep iOS || true
DEVICE=$(xcrun simctl list devices available -j | TESTS="$*" KIND=$KIND python3 -c '
import json,os,re,sys
d=json.load(sys.stdin)["devices"]
want=["Pro Max"] if os.environ["KIND"]=="iphone" else ["iPad Pro 13-inch","iPad Air 13-inch"]
number=lambda rt: [int(n) for n in re.findall(r"\d+", rt.split("iOS")[-1])]
if os.environ["TESTS"]=="shop":
    want=["iPhone"]; d={rt:xs for rt,xs in d.items() if "iOS" in rt and (26,0) <= tuple(number(rt)[:2]) <= (26,2)}
for w in want:
    c=[(number(rt),x["name"],x["udid"]) for rt,xs in d.items() if "iOS" in rt for x in xs if w in x["name"]]
    if c: print(sorted(c)[-1][2]); print(sorted(c)[-1][:2], file=sys.stderr); break')
echo "Simulator $DEVICE"
xcrun simctl boot "$DEVICE" || true
(xcrun simctl bootstatus "$DEVICE" -b > boot.log 2>&1) & BOOT=$!
xcodebuild build-for-testing -project Slashtype.xcodeproj -scheme Slashtype -derivedDataPath build/derived -destination "id=$DEVICE" \
  DEBUG_INFORMATION_FORMAT=dwarf COMPILER_INDEX_STORE_ENABLE=NO > test.log 2>&1 || { grep -E "error:" test.log | sort -u | head -20; tail -5 test.log; exit 1; }
wait $BOOT; date -u +"built and booted %T"
# The on-screen keyboard, not the Mac's.
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false || true
[ "$1" = pictures ] && { shift; ./scripts/pictures.sh "$KIND" "$DEVICE" "$@"; exit; }
[ "$*" = probe ] && { ./scripts/probe.sh "$DEVICE"; exit; }
# Every test but the one that turns the keyboard on in Settings finds it on already, and first in line. The app is
# installed before that, and the simulator started again after it: iOS drops a keyboard it cannot find from the list.
# The computer selection walk needs no keyboard on its own. Its presence in a
# combined run must not skip setup for reusable replies or other keyboard walks.
case "$*" in *testA_*|*testS_*|shop|rules|computer) ;; *)
  xcrun simctl install "$DEVICE" build/derived/Build/Products/Debug-iphonesimulator/Slashtype.app
  xcrun simctl spawn "$DEVICE" defaults write -g AppleKeyboards -array co.slashtype.ios.keyboard "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji"
  xcrun simctl spawn "$DEVICE" defaults write -g AppleKeyboardsExpanded -int 1
  xcrun simctl spawn "$DEVICE" pluginkit -e use -i co.slashtype.ios.keyboard
  xcrun simctl shutdown "$DEVICE"; xcrun simctl boot "$DEVICE"; xcrun simctl bootstatus "$DEVICE" -b > /dev/null
  xcrun simctl spawn "$DEVICE" defaults read -g AppleKeyboards; date -u +"restarted %T" ;; esac
# The page testS_ types in.
(cd UITests/Page && exec python3 -m http.server 8123 > /dev/null 2>&1) &
SERVER=$!; trap 'kill $SERVER' EXIT
xcrun simctl status_bar "$DEVICE" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
ONLY=(); for t in "$@"; do case $t in rules) ONLY+=("-only-testing:SlashtypeTests/BlankFillTests" "-only-testing:SlashtypeTests/ReplyFileTests"); t=SlashtypeTests/RulesTests ;; computer) ONLY+=("-only-testing:SlashtypeTests/CopyTests"); t=SlashtypeUITests/ComputerTests ;; reusable) ONLY+=("-only-testing:SlashtypeTests/BlankFillTests"); t=SlashtypeUITests/ReusableReplyTests ;; shop) t=SlashtypeTests/ShopTests ;; *) t=SlashtypeUITests/WalkTests/$t ;; esac; ONLY+=("-only-testing:$t"); done
xcodebuild test-without-building -project Slashtype.xcodeproj -scheme Slashtype -derivedDataPath build/derived -destination "id=$DEVICE" \
  -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 1200 -maximum-test-execution-time-allowance 1500 \
  -retry-tests-on-failure -test-iterations 2 "${ONLY[@]}" -resultBundlePath "build/$KIND.xcresult" 2>&1 | tee -a test.log | grep --line-buffered -E "Test Case|error:|BOUGHT|\*\* TEST"
STATUS=${PIPESTATUS[0]}
xcrun xcresulttool export attachments --path "build/$KIND.xcresult" --output-path "build/$KIND" > /dev/null || true
(cd "build/$KIND" && KIND=$KIND python3 - <<'P'
import json, os
for t in json.load(open("manifest.json")):
    for a in t["attachments"]:
        n = a.get("suggestedHumanReadableName") or a["exportedFileName"]
        if n.endswith(".png"): os.rename(a["exportedFileName"], os.environ["KIND"] + "-" + n.split("_")[0] + ".png")
P
)
# What the tests said, kept beside the pictures: this run's log is long, and only its end is easy to read from outside.
(xcrun simctl spawn "$DEVICE" log show --last 40m --style compact --predicate 'process == "SlashtypeKeyboard" AND eventMessage CONTAINS "SIZE"' 2>/dev/null | grep -o "SIZE.*" | sort | uniq -c | head -40; xcrun simctl spawn "$DEVICE" defaults read -g AppleKeyboards; grep -E "Test Case|error:|BOUGHT|TEST|HEIGHT" test.log | sort -u; grep -A60 -E "^(TREE|SETTINGS)" test.log | head -300) | cut -c1-600 > "build/$KIND/$KIND-said.txt"
grep -E "Test Case.*(passed|failed)|error:" test.log | sort -u | cut -c1-300 | tail -30
exit $STATUS
