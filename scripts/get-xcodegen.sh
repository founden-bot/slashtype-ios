#!/bin/bash
# XcodeGen's own release (universal), pinned by checksum. Homebrew has no ready-made packages for Intel runners and would
# compile it from source.
set -euo pipefail
VERSION=2.49.1
SHA256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
D=$(mktemp -d)
curl -fsSL --retry 4 --retry-all-errors --connect-timeout 15 --max-time 90 -o "$D/xcodegen.zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip"
echo "$SHA256  $D/xcodegen.zip" | shasum -a 256 -c -
unzip -q "$D/xcodegen.zip" -d "$D"
echo "$D/xcodegen/bin" >> "$GITHUB_PATH"
"$D/xcodegen/bin/xcodegen" --version
