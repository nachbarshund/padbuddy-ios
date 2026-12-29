#!/bin/bash
# bash Tools/pictures/run.sh phone|watch "iPhone 17 Pro Max" folder
set -uo pipefail
KIND=$1; OUT=$PWD/$3; mkdir -p "$OUT/seeds"
step() { echo "== $(date +%T) $*"; }
ruby Tools/pictures/add_targets.rb
if [ "$KIND" = phone ]; then SCHEME=PhonePictures; PLATFORM="iOS Simulator"; else SCHEME=WatchPictures; PLATFORM="watchOS Simulator"; fi

# Built first: with simulators running a small Mac no longer finds its devices.
build() { # scheme platform action
  step "build $1"
  xcodebuild "$3" -project PadBuddy.xcodeproj -scheme "$1" -destination "generic/platform=$2" -derivedDataPath "build/$1" ONLY_ACTIVE_ARCH=NO ARCHS="$(uname -m)" CODE_SIGN_IDENTITY=- > "$OUT/build-$1.log" 2>&1 \
    || { grep -E 'error' "$OUT/build-$1.log" | sort -u | head -30; tail -20 "$OUT/build-$1.log"; exit 1; }
}
build $SCHEME "$PLATFORM" build-for-testing
[ "$KIND" = watch ] && build PadBuddy "iOS Simulator" build

# The pair of the newest system that exists on this Mac.
udid() { xcrun simctl list devices available -j | python3 -c 'import json,sys; r=json.load(sys.stdin)["devices"]; print([d["udid"] for k in sorted(r) for d in r[k] if d["name"]==sys.argv[1]][-1])' "$1"; }
PHONE=$(udid "$2"); WATCH=$(udid "Apple Watch Series 11 (46mm)")
# On a Friday morning the week has something to show. Afterwards the clock goes back, otherwise the upload fails.
REAL=$(date +%s); BEGIN=$SECONDS
sudo systemsetup -setusingnetworktime off >/dev/null 2>&1; sudo systemsetup -settimezone Europe/Berlin >/dev/null 2>&1
sudo date 010809302027
back() { sudo date -u "$(date -u -r $((REAL + SECONDS - BEGIN)) +%m%d%H%M%Y.%S)"; }
trap back EXIT

step boot
if [ "$KIND" = watch ]; then xcrun simctl pair "$WATCH" "$PHONE" 2>&1; xcrun simctl list pairs | grep -B1 -A2 "$WATCH"; fi
xcrun simctl boot "$PHONE"; xcrun simctl bootstatus "$PHONE" > /dev/null
xcrun simctl status_bar "$PHONE" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
if [ "$KIND" = watch ]; then
  xcrun simctl boot "$WATCH"; xcrun simctl bootstatus "$WATCH" > /dev/null
  step "phone app"
  xcrun simctl install "$PHONE" build/PadBuddy/Build/Products/Debug-iphonesimulator/PadBuddy.app
  xcrun simctl install "$WATCH" build/PadBuddy/Build/Products/Debug-iphonesimulator/PadBuddy.app/Watch/PadBuddyWatch.app
  ARGS=(); while IFS= read -r line; do ARGS+=("$line"); done < <(python3 Tools/pictures/seed.py open lines)
  xcrun simctl launch "$PHONE" com.zotter.padbuddy "${ARGS[@]}"
  sleep 20; xcrun simctl io "$PHONE" screenshot "$OUT/phone.png"
fi

# Without tests, in case they do not get going: the overview and the running walk.
if [ "$KIND" = phone ]; then
  fresh() { # The app without anything from before, a walk left open would cover the overview.
  xcrun simctl uninstall "$PHONE" com.zotter.padbuddy 2>/dev/null
  xcrun simctl install "$PHONE" build/PhonePictures/Build/Products/Debug-iphonesimulator/PadBuddy.app
  # Like the switches in the settings. A launch argument is always text, the app wants a real yes or no.
  PREFS="$(xcrun simctl get_app_container "$PHONE" com.zotter.padbuddy data)/Library/Preferences"; mkdir -p "$PREFS"
  python3 -c 'import plistlib,sys; plistlib.dump({"showsDemo": False, "addsStepsToHealth": False}, open(sys.argv[1], "wb"))' "$PREFS/com.zotter.padbuddy.plist"
  }
  fresh
  for STATE in "" open; do
    ARGS=(); while IFS= read -r line; do ARGS+=("$line"); done < <(python3 Tools/pictures/seed.py $STATE lines)
    xcrun simctl launch --terminate-running-process "$PHONE" com.zotter.padbuddy "${ARGS[@]}"
    sleep 30; xcrun simctl io "$PHONE" screenshot "$OUT/direct-${STATE:-start}.png"
  done
  fresh
fi
# Right after the start a simulator is too busy for tests.
sleep 90
step test
DEVICE=$PHONE; [ "$KIND" = watch ] && DEVICE=$WATCH
for TRY in 1 2 3 4; do
  rm -rf "$OUT/test.xcresult"
  [ "$KIND" = phone ] && [ $TRY -gt 1 ] && fresh
  python3 Tools/pictures/seed.py > "$OUT/seeds/closed.json"; python3 Tools/pictures/seed.py open > "$OUT/seeds/open.json"
  TEST_RUNNER_SEEDS="$OUT/seeds" xcodebuild test-without-building -project PadBuddy.xcodeproj -scheme $SCHEME -destination "id=$DEVICE" -destination-timeout 180 -derivedDataPath "build/$SCHEME" -resultBundlePath "$OUT/test.xcresult" > "$OUT/test-$TRY.log" 2>&1
  grep -qE "Unable to find a device|failed to initialize|Timed out|Failed to launch|failed to launch" "$OUT/test-$TRY.log" || break
  sleep 20
done
step export
xcrun simctl io "$DEVICE" screenshot "$OUT/last.png"
xcrun xcresulttool export attachments --path "$OUT/test.xcresult" --output-path "$OUT/$SCHEME"
grep -E "error|Executed|\*\*" "$OUT/test-$TRY.log" | head -30
rm -rf "$OUT/test.xcresult"
step done
