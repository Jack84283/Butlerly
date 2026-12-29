#!/usr/bin/env bash
set -euo pipefail

# Report formatting drift without changing the caller's files.
if format_output="$(dart format --output=none --set-exit-if-changed "$@" 2>&1)"; then
  printf '%s\n' "$format_output"
  exit 0
fi
printf '%s\n' "$format_output"

# Provide actionable diffs for the files actually reported by the formatter.
# Use private hidden directories beside the source so probes inherit package
# settings and stay out of other directory-wide formatter runs.
probe_dirs=()
cleanup() {
  local dir
  [[ -n "${probe_dirs[0]:-}" ]] || return 0
  for dir in "${probe_dirs[@]}"; do
    rm -f "$dir/probe.dart"
    rmdir "$dir"
  done
}
trap cleanup EXIT

while IFS= read -r line; do
  [[ "$line" == Changed\ *.dart ]] || continue
  file="${line#Changed }"
  [[ -f "$file" ]] || continue
  [[ "$file" == /* ]] || file="$PWD/$file"
  probe_dir="$(mktemp -d "${file%/*}/.butlerly-format.XXXXXXXX")"
  probe_dirs+=("$probe_dir")
  probe="$probe_dir/probe.dart"
  cp "$file" "$probe"
  dart format "$probe" >/dev/null
  diff -u "$file" "$probe" || true
  # Keep a large unrelated formatting failure from overwhelming CI logs.
  if (( ${#probe_dirs[@]} >= 10 )); then
    break
  fi
done <<< "$format_output"
exit 1
