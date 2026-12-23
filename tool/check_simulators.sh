#!/usr/bin/env bash
# Verify the actual sign-in build first. Only the second, unshipped build has fixtures.
set -euo pipefail
APP="build/ios/iphonesimulator/Runner.app"
ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")
test "$ID" = io.github.sn811224.customergrid
mkdir -p screenshots
real="$(mktemp -d)/Runner.app"
ditto "$APP" "$real"
flutter build ios --simulator --debug --target=tool/simulator_preview.dart
test "$ID" = "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")"
for family in iPhone iPad; do
  device=$(xcrun simctl list devices available --json | python3 -c '
import sys,json
devices=json.load(sys.stdin)["devices"]
candidates=[d["udid"] for r in reversed(list(devices)) if ".iOS-" in r for d in devices[r] if d["name"].startswith(sys.argv[1])]
print(candidates[0])' "$family")
  xcrun simctl bootstatus "$device" -b
  xcrun simctl install "$device" "$real"
  result=$(xcrun simctl launch "$device" "$ID" -AppleLanguages '(zh-Hant)' -AppleLocale zh_TW)
  pid=${result##*: }
  sleep 12
  kill -0 "$pid"
  xcrun simctl io "$device" screenshot "screenshots/$family.png"
  xcrun simctl terminate "$device" "$ID"
  xcrun simctl uninstall "$device" "$ID"
  xcrun simctl install "$device" "$APP"
  root=$(xcrun simctl get_app_container "$device" "$ID" data)
  result=$(xcrun simctl launch "$device" "$ID" -AppleLanguages '(zh-Hant)' -AppleLocale zh_TW)
  pid=${result##*: }
  for screen in home customers detail policies family; do
    flag="$root/tmp/ready-$screen"
    for ((n=0;n<160;n++)); do
      if [[ -f "$flag" ]]; then break; fi
      kill -0 "$pid"
      sleep .5
    done
    if [[ ! -f "$flag" ]]; then
      xcrun simctl io "$device" screenshot "screenshots/$family-missing-$screen.png"
      echo "::error::$family did not finish rendering $screen"
      exit 1
    fi
    xcrun simctl io "$device" screenshot "screenshots/$family-$screen.png"
    rm -f "$flag"
  done
  xcrun simctl shutdown "$device"
done
