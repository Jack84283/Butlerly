#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT

printf 'void main(){print("hello");}\n' >"$fixture/example.dart"
cp "$fixture/example.dart" "$fixture/original.txt"
printf '// Existing sibling file.\n' >"$fixture/example_ci_format_probe.dart"
cp "$fixture/example_ci_format_probe.dart" "$fixture/sibling.txt"
mkdir "$fixture/.formatter-ignored"
cp "$fixture/example.dart" "$fixture/.formatter-ignored/probe.dart"

expect_format_drift() {
  local log="$1" status=0
  "$repo_root/tool/check_format.sh" "$fixture" >"$log" 2>&1 || status=$?
  if [[ "$status" != 1 ]] || ! grep -Fq '+void main()' "$log" ||
    grep -Fq '.formatter-ignored' "$log"; then
    printf 'error: expected a formatting failure with a diff\n' >&2
    cat "$log" >&2
    return 1
  fi
}

expect_format_drift "$fixture/first.log" &
first=$!
expect_format_drift "$fixture/second.log" &
second=$!
result=0
wait "$first" || result=1
wait "$second" || result=1
(( result == 0 )) || exit "$result"
cmp "$fixture/example.dart" "$fixture/original.txt"
cmp "$fixture/example_ci_format_probe.dart" "$fixture/sibling.txt"
if compgen -G "$fixture/.butlerly-format.*" >/dev/null; then
  printf 'error: formatter left temporary directories behind\n' >&2
  exit 1
fi

dart format "$fixture/example.dart" >/dev/null
"$repo_root/tool/check_format.sh" "$fixture/example.dart" >/dev/null
printf 'Formatting gate regression checks passed.\n'
