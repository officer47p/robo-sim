# Development

## Supported environment

The pinned engine version is Godot 4.6.1 standard (non-.NET) with Jolt physics.
The supported desktop targets are:

- Ubuntu 22.04 or newer (Ubuntu 24.04 is the CI environment)
- macOS 13 or newer
- Windows 11 with Git Bash or WSL for `tools/check.sh`

Godot patch upgrades require a deliberate repository change and a passing
clean-checkout CI run. The project does not currently publish export builds.

## Setup

1. Install the standard build of Godot 4.6.1.
2. Clone the repository.
3. Open `project.godot` once to import project resources.
4. Press **F6** in the editor or run `godot --path .`.

The Godot simulator has no addon, package-manager, ROS, or native compiler
dependency. Python and ROS 2 are optional external clients.

## Repository checks

Run every check from the repository root:

```bash
./tools/check.sh
```

If Godot is not available as `godot4` or `godot`, set the executable explicitly:

```bash
GODOT_BIN=/absolute/path/to/godot ./tools/check.sh
```

The command fails fast and performs:

1. Engine version validation.
2. Project import and GDScript static parsing.
3. Foundation, kernel, CLI, robot, sensor, protocol, and Python unit tests.
4. Bounded real-time and fast simulation checks.
5. Main-scene headless smoke testing with a bounded exit.
6. A two-cycle Jolt differential-drive motion smoke test.
7. An integrated encoder, joint-state, pose, IMU, and contact smoke test.
8. LiDAR reference-geometry acceptance and representative ray-count benchmark.
9. URDF parser, fixture, editor-resource, reimport, and example checks.
10. A live Python-to-Godot TCP control, telemetry, single-step, and reset test.
11. Two isolated, byte-identical scenario recordings plus invalid-input checks.

The standard check does not require ROS. The ROS package is additionally built
and linted in an official ROS 2 environment at the Phase 7 boundary.

The GDScript warning policy is configured in `project.godot`. Formatting is
configured in `.editorconfig`: GDScript uses tabs, structured data and shell
continuations use two spaces, files use LF endings, and trailing whitespace is
removed except in Markdown.

## Manual checks

Before a phase boundary:

1. Open and run the main scene graphically.
2. Confirm the origin marker, floor, and background render.
3. Press **Escape** and confirm a clean exit.
4. Run `./tools/check.sh`.
5. Inspect `git diff --check` and `git status --short`.

## Tests

The current test runner is intentionally dependency-free. Unit test scripts
extend `SceneTree`, print a stable success marker, and return a non-zero process
exit code on failure. As features grow, split tests by component and keep
fixture assets small.

Smoke-test mode is a user argument after Godot's `--` separator:

```bash
godot --headless --path . -- --smoke-test
```

It runs the actual configured main scene, emits `ROBO_SIM_SMOKE_TEST_OK`, and
exits after two process frames.

### Simulator CLI

Run a deterministic bounded simulation without editor interaction:

```bash
godot --headless --path . -- \
  --steps 1000 \
  --fixed-dt 0.01 \
  --mode fast
```

`--mode real-time` advances one simulation step per aligned Godot physics tick.
`--mode fast` executes bounded runs synchronously; an unbounded graphical fast
run uses `--steps-per-tick` logical steps per physics tick. Fixed timesteps must
be reciprocals of integral tick rates from 1 through 1000 Hz.

A successful bounded run emits a machine-readable summary marker such as:

```text
ROBO_SIM_COMPLETE steps=1000 simulation_time=10.000000000 fixed_delta=0.010000000 mode=fast
```

Invalid arguments fail before simulation begins and exit with status 2.

### Differential-drive example

Launch the obstacle demonstration directly:

```bash
godot --path . res://examples/differential_drive/differential_drive.tscn
```

Run its bounded headless acceptance scenario:

```bash
godot --headless --path . \
  res://examples/differential_drive/differential_drive.tscn \
  -- --robot-smoke-test
```

The acceptance scenario performs forward, reverse, rotate, and stop commands,
resets the simulation, repeats the sequence, checks motion tolerances, and
emits `ROBOT_SMOKE_TEST_OK`.

### URDF import example

Launch the imported differential-drive fixture:

```bash
godot --path . res://examples/urdf_import/urdf_import.tscn
```

Run its bounded headless scene check:

```bash
godot --headless --path . res://examples/urdf_import/urdf_import.tscn \
  -- --urdf-smoke-test
```

The example instances the `.urdf` path directly through the enabled editor
importer and checks the generated links, joints, visuals, and collisions before
emitting `URDF_EXAMPLE_TEST_OK`.

### RGB camera example

Launch two independently scheduled camera previews:

```bash
godot --path . res://examples/camera_sensors/camera_sensors.tscn
```

The bounded graphical check uses the same scene with
`-- --camera-smoke-test`. It validates 160×120 at 10 Hz and 80×60 at 4 Hz,
simulation timestamps, reference-scene pixels, and disabled-camera resource
release. Native `--headless` mode runs a separate branch that advances exactly
50 steps while confirming that no render resources or dummy frames are
created.

Run the integrated non-visual sensor scenario:

```bash
godot --headless --path . res://tests/integration/sensor_smoke_test.tscn
```

It validates exact scheduled counts, monotonic timestamps, disabled-sensor
behavior, encoder/joint agreement, robot motion, IMU response, and floor
contact before emitting `SENSOR_SMOKE_TEST_OK`.

### LiDAR benchmark

Run the headless ray-count benchmark independently:

```bash
godot --headless --path . res://tools/lidar_benchmark.tscn
```

It measures 90-, 360-, and 1,440-ray scans against a bounded Jolt world and
prints one `LIDAR_BENCHMARK_CASE` record per configuration. It validates ray
and scan counts without imposing a machine-dependent throughput threshold.

### Scenario acceptance

Run one scenario directly:

```bash
godot --headless --path . \
  res://simulator/scenarios/scenario_runner.tscn \
  -- \
  --scenario res://examples/scenarios/obstacle_recording.json \
  --output /tmp/robo-sim-recordings
```

Run the isolated reproducibility batch:

```bash
GODOT_BIN=/absolute/path/to/godot \
  python3 tools/run_scenario_batch.py \
  --manifest examples/scenarios/reproducibility_batch.json \
  --output /tmp/robo-sim-batch
```

The repository integration test parses both complete JSONL recordings,
validates state and sensor counts and timestamps, requires byte equality, and
confirms invalid configuration fails before `simulation_initialized`.

## CI

`.github/workflows/ci.yml` downloads the pinned Linux Godot release and invokes
`tools/check.sh` for pushes and pull requests. CI deliberately calls the same
entry point developers use locally.

## Contribution hygiene

- Do not commit `.godot/`, exported builds, local editor settings, logs, or
  credentials.
- Add documentation in the same commit as a behavior change.
- Use focused Conventional Commit messages.
- Record architectural choices in `docs/adr/`.
- Run all checks before each commit.
