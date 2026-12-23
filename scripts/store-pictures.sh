#!/bin/bash
# The App Store pictures from the raw ones the `pictures` jobs put on their releases: fetches every language that has
# all five and frames it into <out>/<store language>/iphone-0N.jpg, the folder `store/asc.py update` takes.
#   scripts/store-pictures.sh <out> build-25 build-26 ...      (a later release's language replaces an earlier one's)
# A language already framed in <out> is left alone; it ends by naming the languages of store/headlines.json still missing.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); OUT=$1; shift; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
swiftc -suppress-warnings -O -o "$WORK/frame" "$HERE/frame-pictures.swift" || exit 1
stores() { case $1 in ar) echo ar-SA;; nb) echo no;; de) echo de-DE;; fr) echo fr-FR;; es) echo es-ES es-MX;; nl) echo nl-NL;; en) echo en-US;; *) echo "$1";; esac; }
for TAG in "$@"; do
  curl -sf -m 60 "https://github.com/founden-bot/slashtype-ios/releases/expanded_assets/$TAG" | grep -oE "iphone-[A-Za-z-]+-store-0[1-5]\.png" | sort -u > "$WORK/$TAG" || true
  for L in $(sed -E 's/iphone-(.*)-store-.*/\1/' "$WORK/$TAG" | sort | uniq -c | awk '$1 == 5 { print $2 }'); do
    FIRST=$(stores "$L" | cut -d' ' -f1); [ -f "$OUT/$FIRST/iphone-05.jpg" ] && continue
    mkdir -p "$WORK/$L"
    for N in 1 2 3 4 5; do echo "iphone-$L-store-0$N.png"; done | xargs -P 5 -I{} curl -sfL -m 90 --retry 2 -o "$WORK/$L/{}" "https://github.com/founden-bot/slashtype-ios/releases/download/$TAG/{}"
    for S in $(stores "$L"); do "$WORK/frame" "$WORK/$L" "$OUT/$S" "$L" > /dev/null || echo "$L: not framed"; done
    echo "$L ($TAG)"
  done
done
for L in $(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1])))' "$HERE/../store/headlines.json"); do [ -f "$OUT/$(stores "$L" | cut -d' ' -f1)/iphone-05.jpg" ] || echo "missing: $L"; done
