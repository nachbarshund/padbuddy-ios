#!/bin/bash
# Runs the tests of the plain logic (no SwiftUI, no CoreBluetooth) without Xcode, also on Linux: bash Tools/test_logic.sh
# Needs `swift` in the path, see https://www.swift.org/install. The full tests run in Xcode with Cmd+U.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/Sources/PadBuddy" "$WORK/Tests/PadBuddyTests"
cp "$ROOT"/App/Data/{BeltControl,BeltProtocol,BeltReport,BeltWalk,DemoBelt,HealthPlan,HealthSteps,LJJControl,ManualBelt,Release,WalkBelt}.swift "$ROOT"/Activity/{DaySteps,WalkStatus}.swift "$ROOT"/Shared/{Format,PulseRule,Walk,WalkMath,WalkSnapshot}.swift "$WORK/Sources/PadBuddy/"
cat > "$WORK/Package.swift" <<'SWIFT'
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "PadBuddy", targets: [.target(name: "PadBuddy"), .testTarget(name: "PadBuddyTests", dependencies: ["PadBuddy"])])
SWIFT
python3 - "$ROOT/Tests/PadBuddyTests.swift" "$WORK/Tests/PadBuddyTests/PadBuddyTests.swift" <<'PYTHON'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read().replace("@MainActor\n", "")
# These need the app itself.
for name in ["StoreKeepsAndResets", "SetupAsksOnce", "SetupKeepsWhatIsThere", "WeekStartsOnMonday", "RealWalksReplaceTheExamples", "HiddenDemoLeavesOnlyRealWalks", "DeletedWalkIsGoneForGood", "WhatPadBuddyHasWrittenToHealth", "ChangelogStartsWithThisVersion", "WatchAppIsEmbedded", "WidgetIsEmbedded"]:
    text, count = re.subn(r"    func test" + name + r"\(\).*?\n    }\n", "", text, flags=re.S)
    assert count == 1, name
open(sys.argv[2], "w", encoding="utf-8").write(text)
PYTHON
swift test --package-path "$WORK"
