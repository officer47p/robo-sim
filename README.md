# Robo Sim

Robo Sim is an early-stage, lightweight robotics simulator built with Godot.
The current simulation kernel provides fixed-step simulation time, lifecycle
controls, stable entity identifiers, reset support, structured logging, and
bounded headless execution. Robot simulation, sensors, URDF import, and ROS 2
integration are intentionally not implemented yet.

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

## Verify

Set `GODOT_BIN` if the executable is not named `godot` or `godot4`, then run:

```bash
GODOT_BIN=/path/to/godot ./tools/check.sh
```

See [Development](docs/development.md) for setup and troubleshooting, and
[Architecture](docs/architecture.md) for system boundaries.

## Project status

Phase 1 establishes the simulation kernel without adding robot behavior. See
[Simulation kernel](docs/simulation-kernel.md) for its contracts and
[Known limitations](docs/known-limitations.md) for intentionally deferred
features.

## License

Robo Sim is available under the [MIT License](LICENSE).
