#!/usr/bin/env bash
# Fresh, unauthenticated simulators only. Never sign in with customer data on CI.
set -euo pipefail
APP="build/ios/iphonesimulator/Runner.app"
ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")
test "$ID" = io.github.sn811224.customergrid
mkdir -p screenshots
for family in iPhone iPad; do
  device=$(xcrun simctl list devices available --json | python3 -c '
import sys,json
devices=json.load(sys.stdin)["devices"]
candidates=[d["udid"] for r in reversed(list(devices)) if ".iOS-" in r for d in devices[r] if d["name"].startswith(sys.argv[1])]
print(candidates[0])' "$family")
  xcrun simctl bootstatus "$device" -b
  xcrun simctl install "$device" "$APP"
  result=$(xcrun simctl launch "$device" "$ID" -AppleLanguages '(zh-Hant)' -AppleLocale zh_TW)
  pid=${result##*: }
  sleep 12
  kill -0 "$pid"
  xcrun simctl io "$device" screenshot "screenshots/$family.png"
  xcrun simctl shutdown "$device"
done
