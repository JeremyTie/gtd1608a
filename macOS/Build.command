#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "${GTD_TEST_ONLY:-}" != 1 ]]; then
  GTD_TEST_ONLY=1 /bin/bash ./Build.command
fi
log="$PWD/GTD-build-$(date +%Y%m%d-%H%M%S)-$$.log"
echo "Build log: $log"
result_path=$(mktemp "${TMPDIR:-/tmp}/GTDResult.XXXXXX")
trap 'rm -f "$result_path"' EXIT
{
echo "GTD Studio BLE 0.11.1 on macOS $(sw_vers -productVersion)"
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Install Apple Command Line Tools with xcode-select --install, then run this again."
  exit 1
fi
xcrun swiftc --version
export MACOSX_DEPLOYMENT_TARGET=13.0
tempdir=$(mktemp -d "${TMPDIR:-/tmp}/GTDStudioBuild.XXXXXX")
cleanup() {
  rm -f "$tempdir/Tests.o" "$tempdir/Codec.o"
  rmdir "$tempdir" 2>/dev/null || true
}
trap cleanup EXIT
echo "Compiling protocol and startup tests..."
xcrun clang -std=c11 -O2 -Wall -Wextra -Werror -DGTD_APP -c Tests.c -o "$tempdir/Tests.o"
xcrun clang -std=c11 -O2 -Wall -Wextra -Werror -c Codec.c -o "$tempdir/Codec.o"
echo "Compiling GTD Studio BLE for $(uname -m)..."
app="$tempdir/GTD Studio BLE.app"
mkdir -p "$app/Contents/MacOS"
cp AppInfo.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
if [[ "${GTD_TEST_ONLY:-}" == 1 ]]; then
  xcrun swiftc -warnings-as-errors -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx13.0" -import-objc-header Codec.h Studio.swift Radio.swift EQDrag.swift "$tempdir/Codec.o" "$tempdir/Tests.o" -framework SwiftUI -framework AppKit -framework CoreBluetooth -D OFFLINE_TESTS OfflineTests.swift -o "$tempdir/offline"
  "$tempdir/offline"
  rm -f "$tempdir/offline" "$app/Contents/Info.plist"
  rmdir "$app/Contents/MacOS" "$app/Contents" "$app"
  exit 0
fi
  xcrun swiftc -warnings-as-errors -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx13.0" -import-objc-header Codec.h Studio.swift Radio.swift EQDrag.swift "$tempdir/Codec.o" "$tempdir/Tests.o" -framework SwiftUI -framework AppKit -framework CoreBluetooth -o "$app/Contents/MacOS/GTDStudioBLE"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
dest="$PWD/GTD Studio BLE 0.11.1.app"
if [[ -e "$dest" ]]; then dest="$PWD/GTD Studio BLE 0.11.1 $(date +%Y%m%d-%H%M%S)-$$.app"; fi
mv "$app" "$dest"
echo "Built $dest"
printf '%s\n' "$dest" > "$result_path"
} 2>&1 | tee "$log"

if grep -Ei '(^|[[:space:]])(warning|error|fatal error):' "$log"; then
  echo "Diagnostics found. Review $log"
  exit 1
fi
if [[ "${GTD_TEST_ONLY:-}" != 1 && "${GTD_NO_OPEN:-}" != 1 ]]; then
  open "$(cat "$result_path")"
fi
