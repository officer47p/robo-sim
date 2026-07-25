# Robo Sim

Robo Sim is an early-stage, lightweight robotics simulator built with Godot.
The current Phase 0 foundation provides a runnable empty world, headless smoke
testing, automated checks, and architecture documentation. Robot simulation,
sensors, URDF import, and ROS 2 integration are intentionally not implemented
yet.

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

## Verify

Set `GODOT_BIN` if the executable is not named `godot` or `godot4`, then run:

```bash
GODOT_BIN=/path/to/godot ./tools/check.sh
```

See [Development](docs/development.md) for setup and troubleshooting, and
[Architecture](docs/architecture.md) for system boundaries.

## Project status

Phase 0 establishes repository and quality foundations only. See
[Known limitations](docs/known-limitations.md) for the intentionally deferred
robotics features.

## License

Robo Sim is available under the [MIT License](LICENSE).
