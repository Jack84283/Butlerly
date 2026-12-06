#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_root="$repo_root/apps/butlerly"
device="${1:-macos}"
selection="${2:-all}"
output_root="${3:-$repo_root/build/visual-verification}"
commit_sha="$(git -C "$repo_root" rev-parse HEAD)"
commit_short="$(git -C "$repo_root" rev-parse --short=12 HEAD)"
dirty_status="$(git -C "$repo_root" status --porcelain --untracked-files=all)"
source_status="clean-authoritative"

if [[ -n "$dirty_status" ]]; then
  if [[ "${BUTLERLY_ALLOW_DIRTY:-0}" != 1 ]]; then
    printf '%s\n' \
      'error: authoritative visual verification requires a clean Git working tree.' \
      'Commit or stash staged, unstaged, and untracked files, or set' \
      'BUTLERLY_ALLOW_DIRTY=1 for explicitly non-authoritative development evidence.' >&2
    exit 3
  fi
  source_status="dirty-development"
fi

flutter_metadata="$(flutter --version --machine)"
flutter_version="$(printf '%s\n' "$flutter_metadata" | sed -n 's/.*"frameworkVersion"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
dart_version="$(printf '%s\n' "$flutter_metadata" | sed -n 's/.*"dartSdkVersion"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
if [[ -z "$flutter_version" || -z "$dart_version" ]]; then
  printf 'error: unable to resolve Flutter and Dart toolchain versions.\n' >&2
  exit 4
fi

mkdir -p "$output_root"
output_root="$(cd "$output_root" && pwd)"
safe_device="${device//[^a-zA-Z0-9._-]/-}"
output_path="$(mktemp -d "$output_root/run-$commit_short-$safe_device-XXXXXX")"
incomplete_marker="$output_path/.capture-incomplete"
complete_marker="$output_path/.capture-complete"
touch "$incomplete_marker"

capture_failed() {
  status=$?
  if ((status != 0)); then
    printf 'Visual verification incomplete: %s\n' "$output_path" >&2
  fi
  return "$status"
}
trap capture_failed EXIT

cd "$app_root"
BUTLERLY_VISUAL_OUTPUT_DIR="$output_path" \
BUTLERLY_VISUAL_SCENARIOS="$selection" \
  flutter drive \
    --no-pub \
    --device-id "$device" \
    --driver test_driver/visual_verification_test.dart \
    --target integration_test/visual_verification_test.dart \
    --dart-define "BUTLERLY_COMMIT_SHA=$commit_sha" \
    --dart-define "BUTLERLY_CAPTURE_TARGET=$device" \
    --dart-define "BUTLERLY_VISUAL_SCENARIOS=$selection" \
    --dart-define "BUTLERLY_FLUTTER_VERSION=$flutter_version" \
    --dart-define "BUTLERLY_DART_VERSION=$dart_version" \
    --dart-define "BUTLERLY_SOURCE_STATUS=$source_status"

if [[ ! -f "$output_path/manifest.json" ]]; then
  printf 'error: capture completed without a validated manifest.\n' >&2
  exit 5
fi

mv "$incomplete_marker" "$complete_marker"
trap - EXIT

echo "Visual verification evidence: $output_path"
