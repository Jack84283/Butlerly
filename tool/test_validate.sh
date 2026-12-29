#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture/tool" "$fixture/bin" "$fixture/apps/butlerly" \
  "$fixture/packages/"{butlerly_finance_domain,butlerly_database,butlerly_finance_application}
cp "$repo_root/tool/"{validate.sh,verify_toolchain.sh,toolchain.env} "$fixture/tool/"
export PATH="$fixture/bin:$PATH"

cat >"$fixture/bin/stub" <<'EOF'
#!/usr/bin/env bash
if read -r unexpected_input; then
  echo 'unexpected input reached a check' >&2
  exit 98
fi
if [[ "${0##*/}" == flutter && "${1:-}" != --version && "$PWD" != */apps/butlerly ]]; then
  echo 'Flutter check ran outside the app directory' >&2
  exit 99
fi
case "${0##*/}:$*" in
  'flutter:--version')
    if [[ "${FAIL_CHECK:-}" == flutter_version ]]; then
      echo 'SDK cache is unavailable' >&2
      exit 43
    fi
    printf 'Flutter %s\n' "$FLUTTER_VERSION"
    ;;
  'dart:--version') printf 'Dart SDK version: %s\n' "$DART_VERSION" >&2 ;;
  'dart:analyze --fatal-infos')
    if [[ "${FAIL_CHECK:-}" == analyze ]]; then
      echo 'analyzer diagnostic'
      exit 42
    fi
    ;;
  flutter:*'production backup restore page'*) exit 44 ;;
esac
EOF
chmod +x "$fixture/bin/stub"
for command in dart flutter; do
  ln -s stub "$fixture/bin/$command"
done
for script in check_toolchain_consistency test_check_format test_capture_visuals check_format; do
  ln -s ../bin/stub "$fixture/tool/$script.sh"
done
set -a
# shellcheck disable=SC1091
source "$fixture/tool/toolchain.env"
set +a

run() {
  local expected="$1" actual=0
  shift
  "$fixture/tool/validate.sh" "$@" <<< 'checks should never read this' >"$fixture/output" 2>&1 || actual=$?
  if [[ "$actual" != "$expected" ]]; then
    printf 'Expected exit %s, got %s for %s\n' "$expected" "$actual" "$*" >&2
    cat "$fixture/output" >&2
    exit 1
  fi
}

contains() {
  grep -Fq -- "$1" "$fixture/output" || { cat "$fixture/output" >&2; exit 1; }
}

omits() {
  if grep -Fq -- "$1" "$fixture/output"; then
    cat "$fixture/output" >&2
    exit 1
  fi
}

FAIL_CHECK=flutter_version run 0 --help
contains 'Examples:'
omits 'START target='
FAIL_CHECK=flutter_version run 0 finance_domain --help
contains 'Usage: ./tool/validate.sh finance_domain [--help]'
contains 'Check formatting, analyze and test the finance domain package'
contains 'Examples:'
omits 'Targets:'
omits 'START target='
FAIL_CHECK=flutter_version run 0 restore_journeys --help
contains 'BUTLERLY_IOS_DEVICE_ID'
contains 'The wide desktop journey runs only on macOS.'
contains './tool/validate.sh restore_journeys </dev/null'
omits 'START target='
run 2 does_not_exist
contains 'unknown target: does_not_exist'
omits 'START target='
run 2 finance_domain extra
omits 'START target='

FAIL_CHECK=flutter_version run 43 finance_domain
contains 'SDK cache is unavailable'
contains 'FAIL target=finance_domain check=preflight.verify_toolchain exit=43'
omits 'check=preflight.test_check_format'

FAIL_CHECK=analyze run 42
contains 'analyzer diagnostic'
contains 'START target=all check=finance_domain.analyze'
contains 'FAIL target=all check=finance_domain.analyze exit=42'
omits 'check=finance_domain.test'
omits 'check=database.format'

run 0
contains 'PASS target=all check=flutter_application.build_web exit=0'
contains 'PASS target=all exit=0'

BUTLERLY_IOS_DEVICE_ID=macos run 1 restore_journeys
contains 'FAIL target=restore_journeys check=restore_ui_replace.journey exit=44'
contains 'PASS target=restore_journeys check=restore_busy_reader.journey exit=0'
contains 'PASS target=restore_journeys check=restore_journeys.macos_wide_desktop exit=0'
omits 'No such file or directory'

run 1 android_smoke
contains 'FAIL target=android_smoke check=android_smoke.workdir exit=1'
contains '/apps/butlerly/android'
omits 'check=android_smoke.unit_test'

rmdir "$fixture/apps/butlerly"
run 1 restore_journeys
contains 'FAIL target=restore_journeys check=restore_journeys.workdir exit=1'
omits 'check=restore_ui_replace.journey'
omits 'check=restore_busy_reader.journey'

rmdir "$fixture/packages/butlerly_database"
run 1 all
contains 'PASS target=all check=finance_domain.test exit=0'
contains 'FAIL target=all check=database.workdir exit=1'
omits 'check=database.format'
omits 'check=finance_application.workdir'

printf 'Validation CLI regression checks passed.\n'
