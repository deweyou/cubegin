#!/usr/bin/env bash
set -euo pipefail

runtime=com.apple.CoreSimulator.SimRuntime.iOS-26-2
device_type=com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro
if ! xcrun simctl list runtimes --json | jq -e --arg runtime "$runtime" \
  'any(.runtimes[]; .identifier == $runtime and .isAvailable)' >/dev/null; then
  xcodebuild -downloadPlatform iOS -buildVersion 26.2 -architectureVariant arm64 >&2
fi

simulator=$(xcrun simctl list devices available --json | jq -r --arg runtime "$runtime" --arg type "$device_type" \
  'first(.devices[$runtime][]? | select(.deviceTypeIdentifier == $type) | .udid) // empty')
if [[ -z "$simulator" ]]; then
  simulator=$(xcrun simctl create 'Cubegin iPhone 17 Pro' "$device_type" "$runtime")
fi
xcrun simctl bootstatus "$simulator" -b >&2
printf '%s\n' "$simulator"
