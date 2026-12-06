#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT

caller_root="$fixture/caller"
fake_bin="$fixture/bin"
log_root="$fixture/log"
output_root="$caller_root/relative/evidence"
mkdir -p "$caller_root" "$fake_bin" "$log_root"

cat >"$fake_bin/flutter" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == --version && "${2:-}" == --machine ]]; then
  printf '{"frameworkVersion":"9.9.9","dartSdkVersion":"8.8.8"}\n'
  exit 0
fi

printf '%s\n' "$PWD" >"$BUTLERLY_TEST_LOG/flutter-pwd.txt"
printf '%s\n' "$BUTLERLY_VISUAL_OUTPUT_DIR" >>"$BUTLERLY_TEST_LOG/output-paths.txt"
printf '%s\n' "$@" >"$BUTLERLY_TEST_LOG/arguments.txt"
if [[ "${BUTLERLY_TEST_FAIL:-0}" == 1 ]]; then
  exit 9
fi
printf '{"captureCompletionStatus":"complete"}\n' \
  >"$BUTLERLY_VISUAL_OUTPUT_DIR/manifest.json"
EOF
chmod +x "$fake_bin/flutter"

cat >"$fake_bin/dart" <<'EOF'
#!/usr/bin/env bash
printf 'Dart SDK version: 1.2.3 (standalone)\n' >&2
EOF
chmod +x "$fake_bin/dart"

cat >"$fake_bin/git" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == -C ]]; then
  shift 2
fi
case "${1:-} ${2:-}" in
  'rev-parse HEAD')
    printf '0123456789abcdef0123456789abcdef01234567\n'
    ;;
  'rev-parse --short=12')
    printf '0123456789ab\n'
    ;;
  'status --porcelain')
    if [[ "${BUTLERLY_TEST_GIT_DIRTY:-0}" == 1 ]]; then
      printf ' M apps/butlerly/lib/example.dart\n'
    fi
    ;;
  *)
    printf 'unexpected fake git arguments: %s\n' "$*" >&2
    exit 2
    ;;
esac
EOF
chmod +x "$fake_bin/git"

run_capture() {
  local command_output="$1"
  shift
  (
    cd "$caller_root"
    BUTLERLY_TEST_LOG="$log_root" PATH="$fake_bin:$PATH" \
      "$@" "$repo_root/tool/capture_visuals.sh" \
        fake-device \
        compact-320-light-red-home-en \
        relative/evidence >"$command_output"
  )
}

first_output="$log_root/first-output.txt"
run_capture "$first_output" env
first_path="$(sed -n 's/^Visual verification evidence: //p' "$first_output")"
[[ -n "$first_path" && -d "$first_path" ]]
[[ "$first_path" == "$output_root"/run-* ]]
[[ -f "$first_path/manifest.json" ]]
[[ -f "$first_path/.capture-complete" ]]
[[ ! -e "$first_path/.capture-incomplete" ]]
grep -Fqx -- 'BUTLERLY_SOURCE_STATUS=clean-authoritative' \
  "$log_root/arguments.txt"

second_output="$log_root/second-output.txt"
run_capture "$second_output" env
second_path="$(sed -n 's/^Visual verification evidence: //p' "$second_output")"
[[ -n "$second_path" && -d "$second_path" ]]
[[ "$second_path" != "$first_path" ]]
[[ -f "$second_path/manifest.json" ]]
[[ -f "$second_path/.capture-complete" ]]

failed_output="$log_root/failed-output.txt"
if run_capture \
  "$failed_output" \
  env BUTLERLY_TEST_FAIL=1 \
  2>"$log_root/failed-error.txt"; then
  printf 'error: failed capture unexpectedly succeeded\n' >&2
  exit 1
fi
failed_path="$(sed -n 's/^Visual verification incomplete: //p' "$log_root/failed-error.txt")"
[[ -n "$failed_path" && -d "$failed_path" ]]
[[ -f "$failed_path/.capture-incomplete" ]]
[[ ! -e "$failed_path/.capture-complete" ]]
[[ ! -e "$failed_path/manifest.json" ]]
[[ -f "$first_path/manifest.json" && -f "$second_path/manifest.json" ]]

dirty_output="$log_root/dirty-output.txt"
if run_capture \
  "$dirty_output" \
  env BUTLERLY_TEST_GIT_DIRTY=1 \
  2>"$log_root/dirty-error.txt"; then
  printf 'error: dirty authoritative capture unexpectedly succeeded\n' >&2
  exit 1
fi
grep -Fq 'requires a clean Git working tree' "$log_root/dirty-error.txt"

development_output="$log_root/development-output.txt"
run_capture \
  "$development_output" \
  env BUTLERLY_TEST_GIT_DIRTY=1 BUTLERLY_ALLOW_DIRTY=1
grep -Fqx -- '--dart-define' "$log_root/arguments.txt"
grep -Fqx -- 'BUTLERLY_VISUAL_SCENARIOS=compact-320-light-red-home-en' \
  "$log_root/arguments.txt"
grep -Fqx -- 'BUTLERLY_FLUTTER_VERSION=9.9.9' \
  "$log_root/arguments.txt"
grep -Fqx -- 'BUTLERLY_DART_VERSION=8.8.8' "$log_root/arguments.txt"
grep -Fqx -- 'BUTLERLY_SOURCE_STATUS=dirty-development' \
  "$log_root/arguments.txt"

actual_flutter_pwd="$(cat "$log_root/flutter-pwd.txt")"
[[ "$actual_flutter_pwd" == "$repo_root/apps/butlerly" ]] || {
  printf 'error: expected Flutter working directory %s, got %s\n' \
    "$repo_root/apps/butlerly" "$actual_flutter_pwd" >&2
  exit 1
}

printf 'Visual capture script regression checks passed.\n'
