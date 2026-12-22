#!/bin/bash
# Picks the newest stable Xcode on the runner (App Store uploads must be built with Apple's current SDK), or the one named.
set -euo pipefail
[ -n "${1:-}" ] && X=/Applications/Xcode_$1.app || X=$(ls -d /Applications/Xcode_*.app 2>/dev/null | grep -viE "beta|rc" | sort -V | tail -1)
echo "Using $X"
sudo xcode-select -s "$X"
xcodebuild -version
