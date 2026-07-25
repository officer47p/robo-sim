#!/usr/bin/env bash

set -euo pipefail

readonly PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

find_godot() {
  if [[ -n "${GODOT_BIN:-}" ]]; then
    printf '%s\n' "${GODOT_BIN}"
    return
  fi

  if command -v godot4 >/dev/null 2>&1; then
    command -v godot4
    return
  fi

  if command -v godot >/dev/null 2>&1; then
    command -v godot
    return
  fi

  if [[ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
    printf '%s\n' "/Applications/Godot.app/Contents/MacOS/Godot"
    return
  fi

  printf '%s\n' "Godot executable not found. Set GODOT_BIN." >&2
  return 1
}

readonly GODOT_EXECUTABLE="$(find_godot)"
readonly GODOT_VERSION="$("${GODOT_EXECUTABLE}" --version)"

if [[ "${GODOT_VERSION}" != 4.6.1.* ]]; then
  printf 'Expected Godot 4.6.1, found %s\n' "${GODOT_VERSION}" >&2
  exit 1
fi

printf 'Using Godot %s\n' "${GODOT_VERSION}"

printf '%s\n' "Checking project import and GDScript static analysis..."
"${GODOT_EXECUTABLE}" --headless --path "${PROJECT_ROOT}" --editor --quit

printf '%s\n' "Running unit tests..."
"${GODOT_EXECUTABLE}" \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_project_foundation.gd

printf '%s\n' "Running headless scene smoke test..."
smoke_output="$(
  "${GODOT_EXECUTABLE}" \
    --headless \
    --path "${PROJECT_ROOT}" \
    -- \
    --smoke-test
)"
printf '%s\n' "${smoke_output}"

if [[ "${smoke_output}" != *"ROBO_SIM_SMOKE_TEST_OK"* ]]; then
  printf '%s\n' "Smoke-test success marker was not emitted." >&2
  exit 1
fi

printf '%s\n' "All checks passed."
