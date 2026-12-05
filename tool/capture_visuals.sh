#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_root="$repo_root/apps/butlerly"
device="${1:-macos}"
selection="${2:-all}"
commit_sha="$(git -C "$repo_root" rev-parse HEAD)"
commit_short="$(git -C "$repo_root" rev-parse --short=12 HEAD)"
output_path="${3:-$repo_root/build/visual-verification/$commit_short/$device}"

mkdir -p "$output_path"
output_path="$(cd "$output_path" && pwd)"

cd "$app_root"
BUTLERLY_VISUAL_OUTPUT_DIR="$output_path" \
  flutter drive \
    --no-pub \
    --device-id "$device" \
    --driver test_driver/visual_verification_test.dart \
    --target integration_test/visual_verification_test.dart \
    --dart-define "BUTLERLY_COMMIT_SHA=$commit_sha" \
    --dart-define "BUTLERLY_CAPTURE_TARGET=$device" \
    --dart-define "BUTLERLY_VISUAL_SCENARIOS=$selection"

echo "Visual verification evidence: $output_path"
