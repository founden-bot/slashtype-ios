#!/bin/bash
# probe.sh <simulator>: a quick look at the keyboard without the walk tests. Opens the practice screen, whose field takes
# the cursor by itself, with Slashtype first in the list of keyboards, and keeps a picture, what iOS says of the
# extension, and any crash. Pictures and probe-said.txt go to build/iphone.
set -uo pipefail
D=$1; OUT=build/iphone; APP=build/derived/Build/Products/Debug-iphonesimulator/Slashtype.app; K=co.slashtype.ios.keyboard
S() { xcrun simctl spawn "$D" "$@"; }
look() { xcrun simctl launch --terminate-running-process "$D" co.slashtype.ios -samples YES -open practice; sleep 12; xcrun simctl io "$D" screenshot "$OUT/iphone-probe-$1.png"; }
{
  codesign -dv --entitlements - "$APP/PlugIns/SlashtypeKeyboard.appex" 2>&1 | head -30
  plutil -p "$APP/PlugIns/SlashtypeKeyboard.appex/Info.plist" | grep -A12 NSExtension
  xcrun simctl install "$D" "$APP"; sleep 4
  echo "== extensions"; S pluginkit -m -v -p com.apple.keyboard-service
  S defaults write -g AppleKeyboards -array $K "en_US@sw=QWERTY;hw=Automatic" "emoji@sw=Emoji"
  S pluginkit -e use -i $K; S defaults write -g AppleKeyboardsExpanded -int 1
  xcrun simctl shutdown "$D"; xcrun simctl boot "$D"; xcrun simctl bootstatus "$D" -b > /dev/null; sleep 5
  echo "== elected"; S pluginkit -m -v -p com.apple.keyboard-service
  look 1-restarted; sleep 10; xcrun simctl io "$D" screenshot "$OUT/iphone-probe-2-later.png"
  echo "== keyboards"; S defaults read -g AppleKeyboards; S defaults read -g | grep -i keyb
  echo "== processes"; S launchctl list | grep -i -E "slashtype|keyb"
  echo "== log"; S log show --last 3m --style compact --predicate 'eventMessage CONTAINS[c] "slashtype.ios.keyboard" OR process CONTAINS "SlashtypeKeyboard"' 2>/dev/null | cut -c1-420 | tail -120
  echo "== input modes"; S log show --last 3m --style compact --predicate 'process == "Slashtype" AND (subsystem CONTAINS[c] "keyboard" OR subsystem CONTAINS[c] "TextInput" OR category CONTAINS[c] "Keyboard" OR category CONTAINS[c] "extension")' 2>/dev/null | cut -c1-300 | tail -80
  echo "== crashes"; for f in ~/Library/Logs/DiagnosticReports/*lashtype*; do [ -e "$f" ] && { echo "$f"; head -c 6000 "$f"; }; done
} > "$OUT/probe-said.txt" 2>&1
tail -60 "$OUT/probe-said.txt" | cut -c1-300
