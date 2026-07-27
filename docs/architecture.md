# Architecture

## Scope

Robo Sim is a lightweight robotics simulator whose primary product surface is
a deterministic, headless-capable Godot application. The project targets
differential-drive robots, basic physics-backed sensors, URDF import, scenario
execution, and optional ROS 2 integration.

The project does not target photorealistic rendering, high-fidelity synthetic
data, a reinforcement-learning platform, or parity with specialized industrial
robotics simulators.

## Design goals

- Keep simulation time independent from rendering time.
- Make headless operation a first-class execution mode.
- Keep deterministic logic testable without editor interaction.
- Keep ROS 2 and other transports outside the simulation core.
- Prefer GDScript until profiling demonstrates a concrete bottleneck.
- Keep each sensor independently scheduled by simulation time.

## Component boundaries

```text
examples / scenarios
         |
         v
 simulator/core <---- simulator/robots
         ^                    |
         |                    v
 simulator/transport     simulator/sensors
         |
         v
 optional external bridges (including ROS 2)
```

### Core

`simulator/core/` owns simulation lifecycle, fixed-step time, entity identity,
structured logging, and CLI parsing. It does not depend on robot types,
sensors, rendering, or ROS 2.

### Robots

`simulator/robots/` owns robot, link, joint, actuator, kinematics, and
controller abstractions. Robots consume fixed time and lifecycle services from
the core. The first implementation is a differential-drive `RigidBody3D`
whose velocity controller is a simulation participant.

### Sensors

`simulator/sensors/` owns update scheduling, seeded noise, measurement
envelopes, and sensor implementations. Sensor timestamps come from scheduled
simulation time rather than wall-clock or render time. Sensors are lifecycle
participants and therefore reset their schedule and pseudo-random sequence with
the simulation. Physics-backed perception sensors query the active physics
space directly. RGB sensors request on-demand dedicated-viewport renders and
deliver completed frames outside physics callbacks.

### Scenarios

`simulator/scenarios/` owns strict versioned configuration, validation,
project-scene composition, seeded sensor configuration, exact-duration
execution, and JSONL recording. Process-isolated batch orchestration stays in
`tools/` so each experiment receives a fresh Godot runtime.

### Transport

`simulator/transport/` exposes simulator state and control operations over a
versioned transport-neutral protocol. The first transport is loopback
newline-delimited JSON over TCP. A dependency-free Python client consumes the
same protocol as the separately installed `rclpy` adapter, so the simulator
remains runnable without Python or ROS installed.

### Import tooling

`addons/robo_sim_urdf/` contains the enabled URDF `EditorImportPlugin`, its
render-independent parser, explicit coordinate conversion, and scene builder.
Each source becomes one replaceable `PackedScene`; imported visual and
collision geometry remain separate.

## Runtime lifecycle

The empty-world main scene is the composition root. The implemented lifecycle
is:

1. Load and validate configuration.
2. Initialize the core, capture reset state, and register entities in sorted
   scene-path order.
3. Run zero or more fixed simulation steps.
4. Publish state produced by each completed step.
5. Shut down transports and simulator services cleanly.

Simulation time is derived from an integer step count rather than accumulated
floating-point additions. Real-time mode aligns Godot's physics tick rate with
the configured fixed timestep. Fast mode can execute multiple logical steps per
engine tick, while bounded fast runs execute synchronously.

Nodes join the `simulation_participant` group to receive ordered initialize,
before-step, after-step, reset, and shutdown callbacks. Nodes in the
`simulator_entity` group receive deterministic identifiers and have supported
initial state captured for reset. See [Simulation kernel](simulation-kernel.md)
for the public contract.

## Testing strategy

- Unit scripts test deterministic logic through Godot's headless runtime.
- Integration tests load scenes and exercise component boundaries.
- Smoke tests verify project import and bounded main-scene startup.
- CI runs `tools/check.sh`, the same entry point used locally.

Scene tests should avoid assertions based on rendered pixels unless the
rendering behavior itself is under test.

## Repository map

```text
addons/                  editor plugins and importers
assets/                  small redistributable assets
docs/                    architecture, decisions, and development guidance
examples/                runnable scenes
python/                  dependency-free external client SDK
ros2/                    optional external ROS 2 packages
simulator/               runtime implementation
tests/                   unit, integration, and fixture data
tools/                   developer, CI, and batch orchestration commands
```

## Decisions

- [ADR-0001: Use Godot 4.6 and Jolt](adr/0001-use-godot-and-jolt.md)
- [ADR-0002: Use a step-count-based simulation kernel](adr/0002-simulation-kernel-timing.md)
- [ADR-0003: Use velocity-controlled native robot bodies](adr/0003-velocity-controlled-native-robot.md)
- [ADR-0004: Schedule sensors from simulation time](adr/0004-simulation-timed-sensors.md)
- [ADR-0005: Use direct physics raycasts for planar LiDAR](adr/0005-use-direct-physics-raycasts-for-lidar.md)
- [ADR-0006: Maintain a scoped internal URDF importer](adr/0006-maintain-a-scoped-internal-urdf-importer.md)
- [ADR-0007: Use on-demand SubViewports for RGB cameras](adr/0007-use-on-demand-subviewports-for-cameras.md)
- [ADR-0008: Use an external versioned bridge for Python and ROS 2](adr/0008-use-an-external-versioned-bridge.md)
- [ADR-0009: Use versioned JSON scenarios and JSONL recordings](adr/0009-use-versioned-json-scenarios-and-jsonl-recordings.md)

New decisions that materially constrain future implementation should be
recorded under `docs/adr/`.
