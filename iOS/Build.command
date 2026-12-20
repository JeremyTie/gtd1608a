#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
log="$PWD/iOS-build-$(date +%Y%m%d-%H%M%S).log"
echo "Build log $log"

{
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
if ! xcrun --sdk iphoneos --show-sdk-path; then
  echo "Open full Xcode and install iOS platform support, then run this again."
  exit 1
fi
xcodebuild -version
/usr/bin/plutil -lint App/Info.plist
derived=$(mktemp -d "${TMPDIR:-/tmp}/GTDPhone.XXXXXX")
trap 'rm -rf -- "$derived"' EXIT
xcrun --sdk macosx clang -std=c11 -Wall -Wextra -Werror -O2 App/Codec.c App/Tests.c -o "$derived/CodecCheck"
"$derived/CodecCheck"
echo "Protocol checks passed. Checking unsigned iPhone build."
for configuration in Debug Release; do
  echo "Checking $configuration"
  xcrun xcodebuild -project GTDStudio.xcodeproj -scheme GTDStudio -configuration "$configuration" \
    -destination 'generic/platform=iOS' -derivedDataPath "$derived" CODE_SIGNING_ALLOWED=NO \
    SWIFT_TREAT_WARNINGS_AS_ERRORS=YES GCC_TREAT_WARNINGS_AS_ERRORS=YES build
done
} 2>&1 | tee "$log"
if grep -Ei '(^|[[:space:]])(warning|error|fatal error):' "$log"; then
  echo "Diagnostics found. Review $log"
  exit 1
fi
echo "Both unsigned iPhone builds passed without reported warnings. Choose your team and phone, then press Command-R."
open GTDStudio.xcodeproj
