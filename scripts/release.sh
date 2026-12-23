#!/bin/bash
# Puts files on this run's release, which the jobs share. The runners lose api.github.com now and then (23 Dec 2026),
# so it asks again for up to about five minutes.
set -uo pipefail
[ $# -gt 0 ] || { echo "nothing to put on the release"; exit 1; }
for TURN in 1 2 3 4 5 6; do
  gh release view "$TAG" >/dev/null 2>&1 || gh release create "$TAG" --prerelease --title "Build ${GITHUB_RUN_NUMBER}" --notes "Slashtype for iPhone and iPad, build ${GITHUB_RUN_NUMBER}: the unsigned app and pictures of its screens." || true
  sleep 3
  gh release upload "$TAG" "$@" --clobber && exit 0
  sleep $((TURN * 15))
done
exit 1
