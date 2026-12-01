#!/bin/bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
build_dir="$repo_root/apps/native/DerivedData"
app_path="$build_dir/Build/Products/Debug/EchoPaw.app"

if ! /usr/bin/arch -arm64 /usr/bin/true 2>/dev/null; then
  echo "EchoPaw requires a Mac with Apple silicon." >&2
  exit 1
fi

xcodebuild -quiet \
  -project "$repo_root/apps/native/EchoPaw.xcodeproj" \
  -scheme EchoPaw \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$build_dir" \
  build

if [[ "$(xcrun lipo -archs "$app_path/Contents/MacOS/EchoPaw")" != arm64 ]]; then
  echo "Expected an arm64-only EchoPaw build. Check the target’s Architectures setting." >&2
  exit 1
fi

open "$app_path"
