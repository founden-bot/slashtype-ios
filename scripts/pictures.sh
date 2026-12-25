#!/bin/bash
# The App Store pictures in several languages, one after another on one simulator: walk.sh <kind> pictures <language>...
# makes build/<kind>/<kind>-<language>-store-0N.png. The keyboard and the app both follow the simulator's own language.
# A language takes 8 minutes on a good day and 20 on a slow machine (25 Dec 2026), when a limit of 7 minutes a test cut Polish
# off after two pictures: so the test may take 20 minutes, and three or four languages a group end in time.
set -uo pipefail
KIND=$1 DEVICE=$2; shift 2
# "sellers" first: the pictures for people who sell things (store/sellers.json) in place of the store page's own.
TEST=testStorePictures; [ "$1" = sellers ] && { TEST=testSellerPictures; shift; }; [ "$1" = hosts ] && { TEST=testHostPictures; shift; }
xcrun simctl install "$DEVICE" build/derived/Build/Products/Debug-iphonesimulator/Slashtype.app
STATUS=0
for L in "$@"; do
  case $L in cs) P=cs_CZ;; da) P=da_DK;; el) P=el_GR;; he) P=he_IL;; ar) P=ar_AE;; ja) P=ja_JP;; ko) P=ko_KR;; nb) P=nb_NO;; sv) P=sv_SE;; uk) P=uk_UA;; vi) P=vi_VN;;
    zh-Hans) P=zh_CN;; zh-Hant) P=zh_TW;; pt-BR) P=pt_BR;; pt-PT) P=pt_PT;; en) P=en_US;; *) P=${L}_$(echo $L | tr a-z A-Z);; esac
  xcrun simctl spawn "$DEVICE" defaults write -g AppleLanguages -array "$L"
  xcrun simctl spawn "$DEVICE" defaults write -g AppleLocale "$P"
  xcrun simctl spawn "$DEVICE" defaults write -g AppleKeyboards -array co.slashtype.ios.keyboard "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji"
  xcrun simctl spawn "$DEVICE" defaults write -g AppleKeyboardsExpanded -int 1
  xcrun simctl spawn "$DEVICE" pluginkit -e use -i co.slashtype.ios.keyboard
  xcrun simctl shutdown "$DEVICE"; xcrun simctl boot "$DEVICE"; xcrun simctl bootstatus "$DEVICE" -b > /dev/null
  xcrun simctl status_bar "$DEVICE" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  TEST_RUNNER_PICTURES=$L xcodebuild test-without-building -project Slashtype.xcodeproj -scheme Slashtype -derivedDataPath build/derived -destination "id=$DEVICE" \
    -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 1200 -maximum-test-execution-time-allowance 1500 \
    -retry-tests-on-failure -test-iterations 2 -only-testing:SlashtypeUITests/WalkTests/$TEST -resultBundlePath "build/$L.xcresult" 2>&1 | tee "$L.log" | grep --line-buffered -E "Test Case|error:"
  [ "${PIPESTATUS[0]}" = 0 ] || STATUS=1
  mkdir -p "build/one-$L"; xcrun xcresulttool export attachments --path "build/$L.xcresult" --output-path "build/one-$L" > /dev/null || true
  KIND=$KIND L=$L python3 - <<'P'
import json, os
K, L = os.environ["KIND"], os.environ["L"]
for t in json.load(open(f"build/one-{L}/manifest.json")):
    for a in t["attachments"]:
        n = a.get("suggestedHumanReadableName") or a["exportedFileName"]
        if n.endswith(".png"): os.replace(f"build/one-{L}/" + a["exportedFileName"], f"build/{K}/{K}-{L}-" + n.split("_")[0] + ".png")
P
  ./scripts/release.sh build/$KIND/$KIND-$L-*.png
  date -u +"$L done %T"
done
exit $STATUS
