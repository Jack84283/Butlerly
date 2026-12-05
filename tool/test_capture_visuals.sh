#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT

caller_root="$fixture/caller"
fake_bin="$fixture/bin"
log_root="$fixture/log"
mkdir -p "$caller_root" "$fake_bin" "$log_root"

cat >"$fake_bin/flutter" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' "$PWD" >"$BUTLERLY_TEST_LOG/flutter-pwd.txt"
printf '%s\n' "$BUTLERLY_VISUAL_OUTPUT_DIR" >"$BUTLERLY_TEST_LOG/output-path.txt"
printf '%s\n' "$@" >"$BUTLERLY_TEST_LOG/arguments.txt"
EOF
chmod +x "$fake_bin/flutter"

(
  cd "$caller_root"
  BUTLERLY_TEST_LOG="$log_root" PATH="$fake_bin:$PATH" \
    "$repo_root/tool/capture_visuals.sh" \
      fake-device \
      compact-home \
      relative/evidence >"$log_root/command-output.txt"
)

expected_output="$caller_root/relative/evidence"
actual_output="$(cat "$log_root/output-path.txt")"
[[ "$actual_output" == "$expected_output" ]] || {
  printf 'error: expected absolute output path %s, got %s\n' \
    "$expected_output" "$actual_output" >&2
  exit 1
}

actual_flutter_pwd="$(cat "$log_root/flutter-pwd.txt")"
[[ "$actual_flutter_pwd" == "$repo_root/apps/butlerly" ]] || {
  printf 'error: expected Flutter working directory %s, got %s\n' \
    "$repo_root/apps/butlerly" "$actual_flutter_pwd" >&2
  exit 1
}

grep -Fqx -- '--device-id' "$log_root/arguments.txt"
grep -Fqx -- 'fake-device' "$log_root/arguments.txt"
grep -Fqx -- '--dart-define' "$log_root/arguments.txt"
grep -Fqx -- 'BUTLERLY_VISUAL_SCENARIOS=compact-home' \
  "$log_root/arguments.txt"
grep -Fqx -- "Visual verification evidence: $expected_output" \
  "$log_root/command-output.txt"

printf 'Visual capture script regression checks passed.\n'
