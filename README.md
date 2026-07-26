# Robo Sim

Robo Sim is an early-stage, lightweight robotics simulator built with Godot.
The simulator currently provides a fixed-step kernel and a native
differential-drive `RigidBody3D` with limited wheel-velocity actuators,
programmatic and keyboard control, reset support, repeatable headless motion
tests, simulation-timed core sensors, and configurable planar physics-raycast
LiDAR with optional debug visualization. It also includes a deliberately
limited URDF scene importer and independently scheduled RGB camera sensors.
ROS 2 integration is intentionally not implemented yet.

## Requirements

- Godot 4.6.1 (standard build)
- macOS 13+, Ubuntu 22.04+, or Windows 11
- Bash for the repository check command (Git Bash or WSL on Windows)

Jolt is selected as the 3D physics engine. No third-party Godot addons are
required.

## Run

Open `project.godot` in Godot and press **F6**, or use:

```bash
godot --path .
```

For a bounded headless smoke run:

```bash
godot --headless --path . -- --smoke-test
```

The process exits successfully after the main scene has completed two frames.

Run an exact number of fixed simulation steps:

```bash
godot --headless --path . -- --steps 500 --fixed-dt 0.01 --mode fast
```

Use `--help` for all simulator options. In the graphical example, **Space**
pauses/resumes, **N** single-steps while paused, **R** resets, and **S** starts
after a reset.

Run the differential-drive obstacle demonstration:

```bash
godot --path . res://examples/differential_drive/differential_drive.tscn
```

Drive with **W/S** or the up/down arrows and rotate with **A/D** or the
left/right arrows. The robot can also be controlled in GDScript with
`set_twist_command(linear_velocity, angular_velocity)`.

Run the imported URDF fixture demonstration:

```bash
godot --path . res://examples/urdf_import/urdf_import.tscn
```

Run the independent RGB camera demonstration:

```bash
godot --path . res://examples/camera_sensors/camera_sensors.tscn
```

## Verify

Set `GODOT_BIN` if the executable is not named `godot` or `godot4`, then run:

```bash
GODOT_BIN=/path/to/godot ./tools/check.sh
```

See [Development](docs/development.md) for setup and troubleshooting, and
[Architecture](docs/architecture.md) for system boundaries.

## Project status

Phase 6 adds independently scheduled RGB cameras with on-demand viewport
rendering and deferred frame delivery. See
[Differential drive](docs/differential-drive.md) for its configuration and
control contract, [Sensors](docs/sensors.md) for shared measurements,
[Physics-raycast LiDAR](docs/lidar.md) for scan geometry and benchmarks,
[RGB camera](docs/rgb-camera.md) for frame output and platform behavior,
[URDF importer](docs/urdf-importer.md) for the supported subset and workflow,
[Simulation kernel](docs/simulation-kernel.md) for timing, and
[Known limitations](docs/known-limitations.md) for intentionally deferred
features.

## License

Robo Sim is available under the [MIT License](LICENSE).
