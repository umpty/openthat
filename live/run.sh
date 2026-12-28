#!/usr/bin/env bash
set -euo pipefail

if [ "${GITHUB_ACTIONS:-}" != true ]; then
  echo "live tests take over the screen and the keyboard, so they only run on a worker" >&2
  exit 2
fi

# usage: live/run.sh <image> <directory for the pictures> [minutes of a long test]
image=$1
out=$2
mkdir -p "$out"
sw_vers

mount=$(mktemp -d)
hdiutil attach -quiet -nobrowse -mountpoint "$mount" "$image"
cp -R "$mount/openthat.app" /Applications/
hdiutil detach -quiet "$mount"
codesign --verify --strict /Applications/openthat.app
lipo -archs /Applications/openthat.app/Contents/MacOS/openthat
du -sh /Applications/openthat.app "$image"

# What a person allows in System Settings, so that a copy can be pasted into another program.
id=io.github.umpty.openthat
requirement=$(codesign -d -r- /Applications/openthat.app 2> /dev/null | sed -n 's/^.*designated => //p')
csreq -r="$requirement" -b "$RUNNER_TEMP/requirement"
sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "insert or replace into access (service, client, client_type, auth_value, auth_reason, auth_version, csreq, indirect_object_identifier, flags) values ('kTCCServiceAccessibility', '$id', 0, 2, 4, 1, X'$(xxd -p "$RUNNER_TEMP/requirement" | tr -d '\n')', 'UNUSED', 0)"
sudo killall tccd || true

# The virtual Mac has Spotlight switched off.
for service in mds mds.index mds.scan; do
  sudo launchctl enable "system/com.apple.metadata.$service"
  sudo launchctl bootstrap system "/System/Library/LaunchDaemons/com.apple.metadata.$service.plist" 2> /dev/null || true
done
launchctl enable "gui/$(id -u)/com.apple.corespotlightd"
launchctl bootstrap "gui/$(id -u)" /System/Library/LaunchAgents/com.apple.corespotlightd.plist 2> /dev/null || true
for volume in / /System/Volumes/Data; do
  sudo mdutil -i on "$volume" || true
done

# An older system has no compiler that reads this, so it gets the driver that was built elsewhere.
if [ -f dist/driver ]; then
  install -m 755 dist/driver "$RUNNER_TEMP/driver"
else
  swiftc -swift-version 5 -suppress-warnings live/*.swift -o "$RUNNER_TEMP/driver"
fi

# The first picture can make macOS ask for something, which would take the keyboard from the first test.
screencapture -x "$out/first.png" || true
sleep 3
pkill -x UserNotificationCenter || true

exec "$RUNNER_TEMP/driver" "$out" ${3:+"$3"}
