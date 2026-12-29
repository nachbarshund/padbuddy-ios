#!/bin/bash
# bash Tools/pictures/watch.sh "Apple Watch Series 11 (46mm)" folder
# The real watch app with its own sample states, see WalkSnapshot.example. Only the badge "DEMO" is left out, in this build alone.
set -uo pipefail
OUT=$PWD/$2; mkdir -p "$OUT"
step() { echo "== $(date +%T) $*"; }
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }
sed -i '' 's/var isMadeUp: Bool { isExample || isDemo == true }/var isMadeUp: Bool { isDemo == true }/' Shared/WalkSnapshot.swift
sed -i '' 's/isDemo: snapshot.isExample || walk.isDemo == true/isDemo: walk.isDemo == true/; s/beltName: "Beispiel-Laufband"/beltName: nil/' Watch/PadBuddyWatchApp.swift
git diff --stat
ruby Tools/pictures/add_targets.rb
step build
xcodebuild build-for-testing -project PadBuddy.xcodeproj -scheme WatchPictures -destination "generic/platform=watchOS Simulator" -derivedDataPath build ONLY_ACTIVE_ARCH=NO ARCHS="$(uname -m)" CODE_SIGN_IDENTITY=- > "$OUT/build.log" 2>&1 || { grep error "$OUT/build.log" | sort -u | head -20; exit 1; }
WATCH=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; r=json.load(sys.stdin)["devices"]; print([d["udid"] for k in sorted(r) for d in r[k] if d["name"]==sys.argv[1]][-1])' "$1")
step boot
xcrun simctl boot "$WATCH"; limit 900 xcrun simctl bootstatus "$WATCH" > /dev/null
sleep 60
step install
for TRY in 1 2 3; do limit 200 xcrun simctl install "$WATCH" build/Build/Products/Debug-watchsimulator/PadBuddyWatch.app && break; sleep 20; done
for SCREEN in ready live control done; do
  step "$SCREEN"
  for TRY in 1 2 3; do limit 150 xcrun simctl launch --terminate-running-process "$WATCH" com.zotter.padbuddy.watchkitapp -screen "$SCREEN" -AppleLanguages "(de)" -AppleLocale de_DE && break; sleep 20; done
  sleep 25
  for TRY in 1 2 3; do limit 90 xcrun simctl io "$WATCH" screenshot "$OUT/$SCREEN.png" && break; sleep 10; done
done
step done
