from __future__ import annotations

from collections import Counter
import json
import os
from pathlib import Path
import subprocess
import tempfile


PROJECT_ROOT = Path(__file__).resolve().parents[2]
GODOT_BIN = os.environ.get("GODOT_BIN", "godot")
RECORDING_NAME = "obstacle-recording.jsonl"


def load_recording(path: Path) -> list[dict]:
    return [
        json.loads(line)
        for line in path.read_text(encoding="utf-8").splitlines()
    ]


def validate_recording(records: list[dict]) -> None:
    if records[0]["type"] != "metadata":
        raise AssertionError("recording does not begin with metadata")
    if records[0]["scenario"]["seed"] != 1200:
        raise AssertionError("recording omitted normalized scenario metadata")
    if records[-1]["type"] != "complete":
        raise AssertionError("recording does not end with completion metadata")
    if (
        records[-1]["step_count"] != 50
        or records[-1]["timestamp"] != 1.0
    ):
        raise AssertionError("recording completion does not match exact duration")

    type_counts = Counter(record["type"] for record in records)
    if type_counts["state"] != 50:
        raise AssertionError(f"expected 50 state records, got {type_counts['state']}")
    sensor_counts = Counter(
        record["sensor"] for record in records if record["type"] == "sensor"
    )
    expected_counts = {
        "contact": 10,
        "ground_truth_pose": 20,
        "imu": 50,
        "joint_state": 25,
        "lidar": 10,
        "wheel_encoder": 50,
    }
    if sensor_counts != expected_counts:
        raise AssertionError(f"unexpected sensor schedule: {sensor_counts}")

    for sensor in expected_counts:
        timestamps = [
            record["timestamp"]
            for record in records
            if record.get("sensor") == sensor
        ]
        if timestamps != sorted(timestamps) or len(timestamps) != len(set(timestamps)):
            raise AssertionError(f"{sensor} timestamps are not strictly monotonic")


def run_integration() -> None:
    with tempfile.TemporaryDirectory(prefix="robo-sim-scenarios-") as directory:
        output = Path(directory)
        command = [
            "python3",
            str(PROJECT_ROOT / "tools/run_scenario_batch.py"),
            "--manifest",
            str(PROJECT_ROOT / "examples/scenarios/reproducibility_batch.json"),
            "--output",
            str(output),
            "--project",
            str(PROJECT_ROOT),
            "--godot",
            GODOT_BIN,
        ]
        completed = subprocess.run(
            command,
            cwd=PROJECT_ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        if completed.returncode != 0:
            raise RuntimeError(
                "scenario batch failed:\n"
                f"{completed.stdout}\n{completed.stderr}"
            )
        if completed.stdout.count("ROBO_SCENARIO_COMPLETE") != 2:
            raise AssertionError("batch did not complete both isolated scenarios")
        if "ROBO_SCENARIO_BATCH_COMPLETE runs=2" not in completed.stdout:
            raise AssertionError("batch completion marker is missing")

        first_path = output / "run-0001" / RECORDING_NAME
        second_path = output / "run-0002" / RECORDING_NAME
        first_bytes = first_path.read_bytes()
        second_bytes = second_path.read_bytes()
        if first_bytes != second_bytes:
            raise AssertionError("identical scenario and seed did not reproduce exactly")
        records = load_recording(first_path)
        validate_recording(records)

        results = json.loads(
            (output / "batch-results.json").read_text(encoding="utf-8")
        )
        if [result["return_code"] for result in results["results"]] != [0, 0]:
            raise AssertionError("batch result metadata contains failed runs")

        invalid = subprocess.run(
            [
                GODOT_BIN,
                "--headless",
                "--path",
                str(PROJECT_ROOT),
                "res://simulator/scenarios/scenario_runner.tscn",
                "--",
                "--scenario",
                "res://tests/fixtures/scenarios/invalid_unknown_field.json",
                "--validate-only",
            ],
            cwd=PROJECT_ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        if invalid.returncode != 2:
            raise AssertionError("invalid scenario did not fail with validation status")
        invalid_output = invalid.stdout + invalid.stderr
        if "unknown field: unsupported" not in invalid_output:
            raise AssertionError("invalid scenario did not emit an actionable diagnostic")
        if "simulation_initialized" in invalid_output:
            raise AssertionError("invalid scenario initialized physics")

        print(
            "SCENARIO_INTEGRATION_SUMMARY "
            f"records={len(records)} states=50 sensors=165 "
            f"bytes={len(first_bytes)} reproducible=true"
        )
        print("SCENARIO_INTEGRATION_OK")


if __name__ == "__main__":
    run_integration()
