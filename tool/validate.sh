#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

targets=(all finance_domain database finance_application flutter_application
  integration_test restore_journeys restore_ui_replace restore_busy_reader
  android_smoke ios_simulator macos_backup)

target_description() {
  case "$1" in
    all) echo 'Run package and Flutter application checks (default)' ;;
    finance_domain) echo 'Check formatting, analyze and test the finance domain package' ;;
    database) echo 'Check formatting, analyze and test the database package' ;;
    finance_application) echo 'Check formatting, analyze and test the finance application package' ;;
    flutter_application) echo 'Check formatting, analyze, test and build the Flutter web app' ;;
    integration_test) echo 'Run the V1 integration journeys' ;;
    restore_journeys) echo 'Run all applicable targeted restore journeys' ;;
    restore_ui_replace) echo 'Run the encrypted replacement journey' ;;
    restore_busy_reader) echo 'Run the blocked-reader refusal and retry journey' ;;
    android_smoke) echo 'Run Android unit tests and build a debug APK' ;;
    ios_simulator) echo 'Build for an iOS simulator without signing' ;;
    macos_backup) echo 'Run backup tests and build the macOS debug app' ;;
    *) return 1 ;;
  esac
}

usage() {
  local name
  printf 'Usage: ./tool/validate.sh [TARGET] [--help]\n\nTargets:\n'
  for name in "${targets[@]}"; do
    printf '  %-20s %s\n' "$name" "$(target_description "$name")"
  done
  cat <<'EOF'

Every run checks the pinned SDKs. Run ./tool/setup.sh first.
Integration and restore targets use macos by default. Set BUTLERLY_IOS_DEVICE_ID
to use a different Flutter device. Native targets require their platform tools.
For unattended runs, set a deadline in the caller and capture stderr along with
stdout. The last START line identifies the active check if the deadline expires.

Examples:
  ./tool/validate.sh
  ./tool/validate.sh finance_domain </dev/null
  ./tool/validate.sh ios_simulator --help
EOF
}

target_help() {
  printf 'Usage: ./tool/validate.sh %s [--help]\n\n' "$target"
  target_description "$target"
  case "$target" in
    all) echo 'Includes finance domain, database, finance application and Flutter web checks. Run native targets separately.' ;;
    integration_test|restore_journeys|restore_ui_replace|restore_busy_reader)
      echo 'Set BUTLERLY_IOS_DEVICE_ID to a ready Flutter device ID. The default is macos.'
      if [[ "$target" == restore_journeys ]]; then
        echo 'Each journey runs separately. The wide desktop journey runs only on macOS.'
      fi
      ;;
    android_smoke) echo 'Requires the Android SDK and a compatible Java toolchain.' ;;
    ios_simulator) echo 'Requires macOS and Xcode with iOS simulator support.' ;;
    macos_backup) echo 'Requires macOS and Xcode.' ;;
  esac
  printf '\nRun ./tool/setup.sh first to prepare the pinned toolchain.\n\nExamples:\n  ./tool/validate.sh %s </dev/null\n' "$target"
}

usage_error() {
  printf 'error: %s\nTry: ./tool/validate.sh --help\n' "$1" >&2
  exit 2
}

target="${1-all}"
case "$target" in
  -h|--help)
    (( $# == 1 )) || usage_error 'help takes no additional arguments'
    usage
    exit 0
    ;;
esac
target_description "$target" >/dev/null || usage_error "unknown target: $target"

if (( $# == 2 )) && [[ "$2" == -h || "$2" == --help ]]; then
  target_help
  exit 0
fi
(( $# <= 1 )) || usage_error 'expected a single validation target'

run_check() {
  local check="$1"
  shift
  local status
  printf 'START target=%s check=%s\n' "$target" "$check" >&2
  if "$@" </dev/null; then
    printf 'PASS target=%s check=%s exit=0\n' "$target" "$check" >&2
  else
    status=$?
    printf 'FAIL target=%s check=%s exit=%s\n' "$target" "$check" "$status" >&2
    return "$status"
  fi
}

run_check preflight.toolchain_consistency ./tool/check_toolchain_consistency.sh
run_check preflight.verify_toolchain ./tool/verify_toolchain.sh
run_check preflight.test_check_format ./tool/test_check_format.sh
run_check preflight.test_capture_visuals ./tool/test_capture_visuals.sh

validate_finance_domain() (
  run_check finance_domain.format "$repo_root/tool/check_format.sh" .
  run_check finance_domain.analyze dart analyze --fatal-infos
  run_check finance_domain.test dart test
)

validate_finance_application() (
  run_check finance_application.format "$repo_root/tool/check_format.sh" .
  run_check finance_application.analyze dart analyze --fatal-infos
  run_check finance_application.test dart test
)

validate_database() (
  run_check database.format "$repo_root/tool/check_format.sh" .
  run_check database.analyze dart analyze --fatal-infos
  run_check database.test dart test
)

validate_flutter_application() (
  run_check flutter_application.format "$repo_root/tool/check_format.sh" .
  run_check flutter_application.analyze flutter analyze
  run_check flutter_application.test flutter test
  run_check flutter_application.build_web flutter build web
)

validate_integration_test() (
  run_check integration_test.journeys flutter test -d "${BUTLERLY_IOS_DEVICE_ID:-macos}" integration_test/v1_journeys_test.dart
)

# Individually callable cases let CI place a separate native launch deadline
# on each journey and run the WAL retry even if the first launch hangs.
validate_restore_ui_replace() (
  run_check restore_ui_replace.journey flutter test -d "${BUTLERLY_IOS_DEVICE_ID:-macos}" integration_test/v1_journeys_test.dart --plain-name "production backup restore page completes an encrypted replacement"
)

validate_restore_busy_reader() (
  run_check restore_busy_reader.journey flutter test -d "${BUTLERLY_IOS_DEVICE_ID:-macos}" integration_test/v1_journeys_test.dart --plain-name "production Replace refuses a blocked WAL reader and safely retries"
)

validate_restore_journeys() (
  local device="${BUTLERLY_IOS_DEVICE_ID:-macos}"
  local failures=0

  # Run each case in its own Flutter process. Even when one fails, execute
  # the remaining restore journeys so native CI exposes every failure.
  if ! validate_restore_ui_replace; then
    failures=$((failures + 1))
  fi

  if ! validate_restore_busy_reader; then
    failures=$((failures + 1))
  fi

  if [[ "$device" == macos ]]; then
    if ! run_check restore_journeys.macos_wide_desktop flutter test -d "$device" integration_test/v1_journeys_test.dart --plain-name "macOS wide desktop Replace refuses a WAL reader and retries"; then
      failures=$((failures + 1))
    fi
  fi

  if ((failures > 0)); then
    echo "Restore journeys: $failures failed." >&2
    return 1
  fi
  echo "All targeted restore journeys passed."
)

validate_ios_simulator() (
  run_check ios_simulator.build flutter build ios --simulator --no-codesign
)

validate_macos_backup() (
  run_check macos_backup.test flutter test test/core/data/raw_restore_service_test.dart test/core/data/atomic_evidence_publication_test.dart
  run_check macos_backup.build flutter build macos --debug
)

validate_android_smoke() (
  run_check android_smoke.unit_test ./gradlew :app:testDebugUnitTest
  run_check android_smoke.app_workdir cd -- "$repo_root/apps/butlerly"
  run_check android_smoke.build_apk flutter build apk --debug
)

validate_target() (
  local name="$1" directory
  case "$name" in
    finance_domain|database|finance_application) directory="packages/butlerly_$name" ;;
    android_smoke) directory=apps/butlerly/android ;;
    *) directory=apps/butlerly ;;
  esac
  run_check "$name.workdir" cd -- "$repo_root/$directory"
  "validate_$name"
)

case "$target" in
  all)
    validate_target finance_domain
    validate_target database
    validate_target finance_application
    validate_target flutter_application
    ;;
  *)
    validate_target "$target"
    ;;
esac
printf 'PASS target=%s exit=0\n' "$target" >&2
