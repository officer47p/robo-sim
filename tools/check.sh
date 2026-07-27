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

run_godot_checked() {
  local output
  if ! output="$("${GODOT_EXECUTABLE}" "$@" 2>&1)"; then
    printf '%s\n' "${output}"
    return 1
  fi
  printf '%s\n' "${output}"
  if [[ "${output}" == *"SCRIPT ERROR:"* ]] || [[ "${output}" == *"ERROR:"* ]]; then
    printf '%s\n' "Godot emitted an error while returning a successful process status." >&2
    return 1
  fi
}

printf '%s\n' "Checking project import and GDScript static analysis..."
run_godot_checked --headless --path "${PROJECT_ROOT}" --editor --quit

printf '%s\n' "Running unit tests..."
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_project_foundation.gd
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_simulation_kernel.gd
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_simulator_cli.gd
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_differential_drive.gd
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_sensors.gd
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_lidar.gd
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_camera_sensor.gd
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_bridge_protocol.gd
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_urdf_importer.gd
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/unit/test_scenarios.gd

printf '%s\n' "Running Python client unit tests..."
PYTHONPATH="${PROJECT_ROOT}/python" \
  python3 -m unittest discover -s "${PROJECT_ROOT}/python/tests" -v

printf '%s\n' "Running ROS-independent adapter mapping tests..."
PYTHONPATH="${PROJECT_ROOT}/ros2/robo_sim_ros2" \
  python3 -m unittest discover \
    -s "${PROJECT_ROOT}/ros2/robo_sim_ros2/test" \
    -v

printf '%s\n' "Running bounded simulation integration tests..."
run_godot_checked \
  --headless \
  --path "${PROJECT_ROOT}" \
  --script res://tests/integration/urdf_editor_import_test.gd

fast_output="$(
  run_godot_checked \
    --headless \
    --path "${PROJECT_ROOT}" \
    -- \
    --steps 5 \
    --fixed-dt 0.02 \
    --mode fast
)"
printf '%s\n' "${fast_output}"
readonly EXPECTED_FAST_SUMMARY="ROBO_SIM_COMPLETE steps=5 simulation_time=0.100000000 fixed_delta=0.020000000 mode=fast"
if [[ "${fast_output}" != *"${EXPECTED_FAST_SUMMARY}"* ]]; then
  printf '%s\n' "Fast bounded simulation did not produce the expected summary." >&2
  exit 1
fi

repeated_fast_output="$(
  run_godot_checked \
    --headless \
    --path "${PROJECT_ROOT}" \
    -- \
    --steps 5 \
    --fixed-dt 0.02 \
    --mode fast
)"
if [[ "${repeated_fast_output}" != *"${EXPECTED_FAST_SUMMARY}"* ]]; then
  printf '%s\n' "Repeated fast simulation did not reproduce the expected summary." >&2
  exit 1
fi

real_time_output="$(
  run_godot_checked \
    --headless \
    --path "${PROJECT_ROOT}" \
    -- \
    --steps 3 \
    --fixed-dt 0.02 \
    --mode real-time
)"
printf '%s\n' "${real_time_output}"
if [[ "${real_time_output}" != *"ROBO_SIM_COMPLETE steps=3 simulation_time=0.060000000 fixed_delta=0.020000000 mode=real-time"* ]]; then
  printf '%s\n' "Real-time bounded simulation did not produce the expected summary." >&2
  exit 1
fi

printf '%s\n' "Running headless scene smoke test..."
smoke_output="$(
  run_godot_checked \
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

printf '%s\n' "Running differential-drive motion smoke test..."
robot_output="$(
  run_godot_checked \
    --headless \
    --path "${PROJECT_ROOT}" \
    res://examples/differential_drive/differential_drive.tscn \
    -- \
    --robot-smoke-test
)"
printf '%s\n' "${robot_output}"

if [[ "${robot_output}" != *"ROBOT_SMOKE_TEST_OK"* ]]; then
  printf '%s\n' "Differential-drive smoke-test success marker was not emitted." >&2
  exit 1
fi

printf '%s\n' "Running imported URDF example smoke test..."
urdf_example_output="$(
  run_godot_checked \
    --headless \
    --path "${PROJECT_ROOT}" \
    res://examples/urdf_import/urdf_import.tscn \
    -- \
    --urdf-smoke-test
)"
printf '%s\n' "${urdf_example_output}"

if [[ "${urdf_example_output}" != *"URDF_EXAMPLE_TEST_OK"* ]]; then
  printf '%s\n' "URDF example success marker was not emitted." >&2
  exit 1
fi

printf '%s\n' "Running native-headless camera behavior test..."
camera_headless_output="$(
  run_godot_checked \
    --headless \
    --path "${PROJECT_ROOT}" \
    res://examples/camera_sensors/camera_sensors.tscn \
    -- \
    --camera-smoke-test
)"
printf '%s\n' "${camera_headless_output}"

if [[ "${camera_headless_output}" != *"CAMERA_HEADLESS_TEST_OK"* ]]; then
  printf '%s\n' "Camera headless behavior test success marker was not emitted." >&2
  exit 1
fi

printf '%s\n' "Running non-visual sensor smoke test..."
sensor_output="$(
  run_godot_checked \
    --headless \
    --path "${PROJECT_ROOT}" \
    res://tests/integration/sensor_smoke_test.tscn
)"
printf '%s\n' "${sensor_output}"

if [[ "${sensor_output}" != *"SENSOR_SMOKE_TEST_OK"* ]]; then
  printf '%s\n' "Sensor smoke-test success marker was not emitted." >&2
  exit 1
fi

printf '%s\n' "Running physics-raycast LiDAR smoke test..."
lidar_output="$(
  run_godot_checked \
    --headless \
    --path "${PROJECT_ROOT}" \
    res://tests/integration/lidar_smoke_test.tscn
)"
printf '%s\n' "${lidar_output}"

if [[ "${lidar_output}" != *"LIDAR_SMOKE_TEST_OK"* ]]; then
  printf '%s\n' "LiDAR smoke-test success marker was not emitted." >&2
  exit 1
fi

printf '%s\n' "Running LiDAR ray-count benchmark..."
lidar_benchmark_output="$(
  run_godot_checked \
    --headless \
    --path "${PROJECT_ROOT}" \
    res://tools/lidar_benchmark.tscn
)"
printf '%s\n' "${lidar_benchmark_output}"

if [[ "${lidar_benchmark_output}" != *"LIDAR_BENCHMARK_OK"* ]]; then
  printf '%s\n' "LiDAR benchmark success marker was not emitted." >&2
  exit 1
fi

printf '%s\n' "Running Python-to-Godot bridge integration test..."
PYTHONPATH="${PROJECT_ROOT}/python" \
  GODOT_BIN="${GODOT_EXECUTABLE}" \
  python3 "${PROJECT_ROOT}/tests/integration/bridge_tcp_integration.py"

printf '%s\n' "Running reproducible scenario batch integration test..."
GODOT_BIN="${GODOT_EXECUTABLE}" \
  python3 "${PROJECT_ROOT}/tests/integration/scenario_integration.py"

printf '%s\n' "All checks passed."
