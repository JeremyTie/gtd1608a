#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
if ! xcrun --sdk iphoneos --show-sdk-path >/dev/null; then
  echo 'Open full Xcode and complete iOS platform setup first.'
  exit 1
fi
if ! xcrun --find python3 >/dev/null; then
  echo 'Opening the project. Select your team and iPhone, then press Command-R.'
  open GTDStudio.xcodeproj
  exit 1
fi
exec xcrun python3 Checks/install.py
