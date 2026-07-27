#!/usr/bin/env python3
"""Run a versioned scenario batch with one isolated Godot process per entry."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from typing import Any


MANIFEST_VERSION = 1
RUNNER_SCENE = "res://simulator/scenarios/scenario_runner.tscn"


class ManifestError(ValueError):
    """An invalid batch manifest."""


def load_manifest(path: Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except OSError as error:
        raise ManifestError(f"manifest could not be read: {error}") from error
    except json.JSONDecodeError as error:
        raise ManifestError(
            f"manifest JSON is invalid at line {error.lineno}: {error.msg}"
        ) from error
    if not isinstance(value, dict):
        raise ManifestError("manifest root must be an object")
    unknown = set(value) - {"schema_version", "scenarios"}
    if unknown:
        raise ManifestError(f"manifest contains unknown field: {sorted(unknown)[0]}")
    if value.get("schema_version") != MANIFEST_VERSION:
        raise ManifestError(
            f"manifest schema_version must be {MANIFEST_VERSION}"
        )
    scenarios = value.get("scenarios")
    if not isinstance(scenarios, list) or not scenarios:
        raise ManifestError("manifest scenarios must be a non-empty array")
    for index, scenario in enumerate(scenarios):
        if (
            not isinstance(scenario, str)
            or not scenario.startswith("res://")
            or not scenario.endswith(".json")
        ):
            raise ManifestError(
                f"manifest scenarios[{index}] must be a project-local JSON path"
            )
    return value


def find_godot(requested: str | None) -> str:
    if requested:
        return requested
    environment_path = os.environ.get("GODOT_BIN")
    if environment_path:
        return environment_path
    for name in ("godot4", "godot"):
        executable = shutil.which(name)
        if executable:
            return executable
    macos_path = Path("/Applications/Godot.app/Contents/MacOS/Godot")
    if macos_path.is_file():
        return str(macos_path)
    raise ManifestError("Godot executable not found; use --godot or GODOT_BIN")


def run_batch(
    manifest: dict[str, Any],
    project_root: Path,
    output_directory: Path,
    godot: str,
) -> int:
    output_directory.mkdir(parents=True, exist_ok=True)
    (output_directory / "batch-manifest.json").write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )

    results: list[dict[str, Any]] = []
    failed = False
    for index, scenario in enumerate(manifest["scenarios"], start=1):
        run_directory = output_directory / f"run-{index:04d}"
        run_directory.mkdir()
        command = [
            godot,
            "--headless",
            "--path",
            str(project_root),
            RUNNER_SCENE,
            "--",
            "--scenario",
            scenario,
            "--output",
            str(run_directory),
        ]
        completed = subprocess.run(
            command,
            cwd=project_root,
            capture_output=True,
            text=True,
            check=False,
        )
        sys.stdout.write(completed.stdout)
        sys.stderr.write(completed.stderr)
        results.append(
            {
                "index": index,
                "output_directory": str(run_directory),
                "return_code": completed.returncode,
                "scenario": scenario,
            }
        )
        if completed.returncode != 0:
            failed = True

    (output_directory / "batch-results.json").write_text(
        json.dumps(
            {
                "batch_schema_version": MANIFEST_VERSION,
                "results": results,
            },
            indent=2,
            sort_keys=True,
        )
        + "\n",
        encoding="utf-8",
    )
    if failed:
        return 1
    print(f"ROBO_SCENARIO_BATCH_COMPLETE runs={len(results)}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--godot")
    arguments = parser.parse_args()
    try:
        manifest = load_manifest(arguments.manifest)
        godot = find_godot(arguments.godot)
        project_root = arguments.project.resolve()
        if not (project_root / "project.godot").is_file():
            raise ManifestError("project directory does not contain project.godot")
        return run_batch(
            manifest,
            project_root,
            arguments.output.resolve(),
            godot,
        )
    except ManifestError as error:
        print(f"BATCH_ERROR: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
