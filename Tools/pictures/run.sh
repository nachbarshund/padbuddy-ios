#!/bin/bash
# bash Tools/pictures/run.sh "iPhone 17 Pro Max" "Apple Watch Series 11 (46mm)" folder
set -uo pipefail
OUT=$3; mkdir -p "$OUT"
ruby Tools/pictures/add_targets.rb
udid() { xcrun simctl list devices available -j | python3 -c 'import json,sys; print([d["udid"] for r in json.load(sys.stdin)["devices"].values() for d in r if d["name"]==sys.argv[1]][-1])' "$1"; }
PHONE=$(udid "$1"); WATCH=$(udid "$2")
xcrun simctl pair "$WATCH" "$PHONE" || true
xcrun simctl list pairs
for D in "$PHONE" "$WATCH"; do xcrun simctl boot "$D" || true; done
for D in "$PHONE" "$WATCH"; do xcrun simctl bootstatus "$D"; done
xcrun simctl status_bar "$PHONE" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
for S in PhonePictures:$PHONE WatchPictures:$WATCH; do
  xcodebuild build-for-testing -project PadBuddy.xcodeproj -scheme "${S%%:*}" -destination "id=${S##*:}" -derivedDataPath "build/${S%%:*}" CODE_SIGN_IDENTITY=- > "$OUT/build-${S%%:*}.log" 2>&1 || { grep -E 'error' "$OUT/build-${S%%:*}.log" | sort -u | head -30; exit 1; }
done
# On a Friday morning the week has something to show. Afterwards the clock goes back, otherwise the upload fails.
REAL=$(date +%s); BEGIN=$SECONDS
sudo systemsetup -settimezone Europe/Berlin >/dev/null 2>&1; sudo systemsetup -setusingnetworktime off >/dev/null 2>&1
sudo date 010809352027
test_() { xcodebuild test-without-building -project PadBuddy.xcodeproj -scheme "$1" -destination "id=$2" -derivedDataPath "build/$1" -resultBundlePath "$OUT/$1.xcresult" > "$OUT/$1.log" 2>&1; }
test_ PhonePictures "$PHONE" & PID=$!
until grep -q "Orientation\|orientation\|Einheit" "$OUT/PhonePictures.log" 2>/dev/null || ! kill -0 $PID 2>/dev/null; do sleep 3; done
test_ WatchPictures "$WATCH"
wait $PID
sudo date -u "$(date -u -r $((REAL + SECONDS - BEGIN)) +%m%d%H%M%Y.%S)"; sudo systemsetup -setusingnetworktime on >/dev/null 2>&1
for S in PhonePictures WatchPictures; do
  xcrun xcresulttool export attachments --path "$OUT/$S.xcresult" --output-path "$OUT/$S"
  tail -30 "$OUT/$S.log"; rm -rf "$OUT/$S.xcresult"
done
