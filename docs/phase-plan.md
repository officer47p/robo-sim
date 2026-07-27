# Implementation phase status

## Phase 0 — Repository and quality foundation

Status: Complete (2026-07-25)

- [x] Audit repository and available Godot installations.
- [x] Pin Godot 4.6.1 and explicitly select Jolt.
- [x] Add a graphical and bounded-headless empty-world scene.
- [x] Add repository hygiene and formatting/static-analysis configuration.
- [x] Add dependency-free unit and smoke tests.
- [x] Add one-command local checks and CI.
- [x] Document setup, architecture, decisions, and limitations.
- [x] Complete final graphical/headless verification and inspect the diff.
- [x] Commit focused Phase 0 changes.

Phase 1 must not begin until every Phase 0 acceptance criterion passes.

### Acceptance result

- Project import: Passed with Godot 4.6.1.
- Graphical main scene: Passed on macOS using the Compatibility renderer.
- Headless main scene: Passed with a bounded, successful exit.
- Unit tests: Passed.
- Clean-checkout CI workflow: Configured to run the same passing local command.
- Reproducible setup documentation: Complete.

## Phase 1 — Simulation kernel

Status: Complete (2026-07-25)

- [x] Review Phase 1 scope and Phase 0 repository state.
- [x] Define fixed-step, reset, lifecycle, identity, logging, and CLI contracts.
- [x] Add deterministic unit and integration tests.
- [x] Implement the simulation kernel.
- [x] Integrate the kernel into the empty-world example.
- [x] Document commands, behavior, and architectural decisions.
- [x] Complete acceptance verification and focused commits.

Phase 2 must not begin until every Phase 1 acceptance criterion passes.

### Acceptance result

- Exact bounded headless steps: Passed in real-time and fast modes.
- Pause and single-step clock behavior: Passed.
- Reset of clock and registered initial entity state: Passed.
- Repeated identical runs: Passed with equivalent clock and summary output.
- Stable entity identifiers: Passed.
- Initialization and shutdown lifecycle: Passed.
- Structured simulation-time logging: Passed.
- Graphical and headless examples: Passed.

## Phase 2 — First native robot

Status: Complete (2026-07-25)

- [x] Review Phase 2 scope and Phase 1 simulation contracts.
- [x] Define robot, link, joint, actuator, controller, and motion-test contracts.
- [x] Add deterministic kinematics and actuator tests.
- [x] Implement reusable robot interfaces and differential-drive control.
- [x] Add a graphical and headless obstacle demonstration.
- [x] Verify command limits, stopping, repeatability, and physical motion.
- [x] Document behavior, limitations, and architectural decisions.
- [x] Complete focused commits and the Phase 2 acceptance report.

Phase 3 must not begin until every Phase 2 acceptance criterion passes.

### Acceptance result

- Forward, reverse, and rotation commands: Passed in the Jolt scene.
- Stable zero-command stop: Passed below the documented 0.02 speed tolerance.
- Configured wheel velocity and acceleration limits: Passed.
- Deterministic motor response and control results: Passed.
- Repeated physical command sequence: Passed within 0.03 m and 0.03 rad.
- Exposed pose, chassis velocity, commands, joints, and wheel state: Passed.
- Programmatic and keyboard control: Passed.
- Graphical and headless obstacle example: Passed.

## Phase 3 — Core non-visual sensors

Status: Complete (2026-07-26)

- [x] Review Phase 3 scope and Phase 2 robot/kernel contracts.
- [x] Define shared simulation-time scheduling, noise, reset, and output contracts.
- [x] Add deterministic sensor timing, seeded-noise, encoder, and IMU tests.
- [x] Implement wheel encoder, joint-state, ground-truth pose, IMU, and contact sensors.
- [x] Integrate sensors with the differential-drive example.
- [x] Add a headless sensor acceptance scenario.
- [x] Document sensor behavior, units, fidelity, and limitations.
- [x] Complete focused commits and the Phase 3 acceptance report.

Phase 4 must not begin until every Phase 3 acceptance criterion passes.

### Acceptance result

- Render-independent configured sensor rates: Passed.
- Monotonic scheduled simulation timestamps: Passed.
- Disabled sensors stop output without reenable backfill: Passed.
- Equal seeds and reset reproduce identical noise: Passed.
- Encoder ticks and velocities match known wheel state: Passed.
- Joint-state order and values match robot state: Passed.
- Ground-truth pose matches known transforms: Passed.
- Approximate IMU matches known velocity changes and angular velocity: Passed.
- Contact sensor detects the Jolt floor contact: Passed.
- Integrated headless sensor scenario: Passed.

## Phase 4 — Raycast LiDAR

Status: Complete (2026-07-26)

- [x] Review Phase 4 scope and Phase 3 sensor/kernel contracts.
- [x] Define deterministic partial/full scan geometry and configuration limits.
- [x] Implement configurable planar LiDAR with direct Jolt physics raycasts.
- [x] Support range limits, collision masks, scheduled scan rates, and seeded noise.
- [x] Add optional debug-ray visualization with explicit headless suppression.
- [x] Add fixed reference geometry for ranges and collision-layer filtering.
- [x] Profile representative ray counts before applying a targeted optimization.
- [x] Record repeatable 90-, 360-, and 1,440-ray benchmark results.
- [x] Document scan fields, conventions, performance, and limitations.
- [x] Complete focused commits and the Phase 4 acceptance report.

Phase 5 must not begin until every Phase 4 acceptance criterion passes.

### Acceptance result

- Known obstacle ranges: Passed at 2.5000 m and 1.2500 m within 0.02 m.
- Excluded collision layers: Passed with sensors sharing one origin.
- Scan timing: Passed with exactly 10 scans in one simulated second at 10 Hz.
- Optional noise: Passed with identical seeded outputs and a perturbed hit range.
- Headless independence: Passed with visualization enabled but no mesh created.
- Graphical visualization: Passed with the bounded reference scene.
- Representative benchmark: Recorded for 90, 360, and 1,440 rays per scan.
- Profile-guided optimization: Removed quadratic angle regeneration after baseline.
- Complete repository checks: Passed with Godot 4.6.1 and Jolt.

## Phase 5 — URDF importer MVP

Status: Complete (2026-07-26)

- [x] Review Phase 5 scope and the existing scene, physics, and import boundaries.
- [x] Evaluate the available community importer and record the internal implementation decision.
- [x] Define the supported URDF subset, coordinate conversion, and stable diagnostics.
- [x] Import link visual, collision, mass, and inertia data into separated scene branches.
- [x] Import fixed, revolute, continuous, and prismatic joints with axes and limits.
- [x] Enable editor import and stable reimport without duplicate generated nodes.
- [x] Add differential-drive and articulated-arm fixtures with common primitive and OBJ geometry.
- [x] Add invalid and unsupported-feature fixtures with actionable diagnostics.
- [x] Add a bounded graphical and headless URDF import demonstration.
- [x] Document the workflow, supported subset, design decision, and limitations.
- [x] Complete focused commits and the Phase 5 acceptance report.

Phase 6 must not begin until every Phase 5 acceptance criterion passes.

### Acceptance result

- Differential-drive fixture: Passed with three links, two continuous joints,
  separated visual/collision branches, and imported inertial data.
- Articulated-arm fixture: Passed with four links, fixed/revolute/prismatic
  joints, converted axes, enforced limits, and imported OBJ geometry.
- Invalid inputs: Passed with stable diagnostics for malformed semantics,
  unknown links, unsupported joint types, and closed chains.
- Unsupported features: Passed with clear warnings for Gazebo extensions,
  transmissions, mimic behavior, and textures.
- Package mesh resolution: Passed for explicit mappings and clear unmapped
  package diagnostics.
- Repeatable reimport: Passed after importing the same fixture twice with one
  generated robot, three links, and two joints.
- Editor resource import: Passed by loading both `.urdf` fixtures as packed
  scenes through the enabled import plugin.
- Example scene: Passed in bounded headless and graphical runs.
- Automated coverage: Passed with 58 focused URDF assertions and the complete
  repository check suite on Godot 4.6.1 with Jolt.

## Phase 6 — Camera sensors

Status: Complete (2026-07-26)

- [x] Review Phase 6 scope and the existing simulation-timed sensor contract.
- [x] Define the dedicated-viewport and asynchronous frame-delivery architecture.
- [x] Evaluate maintainable depth output for the selected Compatibility renderer.
- [x] Add deterministic camera configuration, scheduling, and dimension tests.
- [x] Implement independently scheduled RGB camera sensors.
- [x] Disable render resources when cameras or rendering are unavailable.
- [x] Add bounded graphical and headless camera verification scenes.
- [x] Document the measurement schema, platform behavior, and fidelity limits.
- [x] Complete focused commits and the Phase 6 acceptance report.

Phase 7 must not begin until every Phase 6 acceptance criterion passes.

### Acceptance result

- Configured frame sizes: Passed at 160×120 and 80×60 in the real
  Compatibility renderer and deterministic frame-delivery tests.
- Configured rates: Passed with five 10 Hz frames and two 4 Hz frames over
  0.50 seconds of simulation time.
- Simulation timestamps: Passed at exact scheduled times through 0.50 seconds,
  independent of render completion time.
- Disabled rendering: Passed with no viewport allocation at startup and
  pending work/resource cleanup when disabled after a request.
- Independent cameras: Passed with separate resolutions, schedules, render
  targets, frame identifiers, and histories.
- Deferred delivery: Passed with due timestamps queued during physics and
  completed images published only after a rendered frame is supplied.
- Graphical output: Passed with two real viewport captures containing the
  bounded reference scene on Godot 4.6.1 Compatibility/Apple M3.
- Native headless behavior: Passed with 50 physics steps, zero pixel frames,
  zero camera viewports, and expected dropped-frame accounting.
- Approximate depth evaluation: Deferred because the selected renderer has no
  maintainable renderer-neutral metric depth-buffer readback.
- Automated coverage: Passed with 50 focused camera assertions and the
  complete repository check suite on Godot 4.6.1 with Jolt.

## Phase 7 — ROS 2 bridge

Status: Complete (2026-07-26)

- [x] Review Phase 7 scope, simulator control/state APIs, and local ROS tooling.
- [x] Define the versioned external bridge and coordinate-conversion architecture.
- [x] Add deterministic protocol, conversion, and command-dispatch tests.
- [x] Implement the loopback bridge server and dependency-free Python client.
- [x] Publish clock, transforms, joint state, odometry, LiDAR, and camera data.
- [x] Subscribe to differential-drive and supported joint-velocity commands.
- [x] Add reset, pause/resume, and single-step services.
- [x] Verify transport reset behavior and Python-driven robot motion.
- [x] Validate the optional ROS 2 package in a supported environment.
- [x] Document setup, APIs, ROS mappings, security, and actuator limitations.
- [x] Complete focused commits and the Phase 7 acceptance report.

Phase 8 must not begin until every Phase 7 acceptance criterion passes.

### Acceptance result

- ROS time: Passed with `/clock` sourced from completed simulator steps.
- Teleoperation: Passed with a standard ROS `Twist` publisher driving the
  native differential-drive robot.
- RViz data paths: Passed for TF, odometry, and physics-raycast LiDAR.
- State reset: Passed with zero time, restored pose, incremented epoch, no
  stale Python events, and preserved running/paused state.
- ROS independence: Passed; the complete Godot and Python bridge suite runs
  without ROS installed.
- Camera mapping: Passed through protocol and ROS conversion coverage; native
  headless mode intentionally publishes no fabricated RGB frames.
- ROS environment: The package built, tested, imported, and passed
  `ament_flake8`/`ament_pep257` in the official ROS 2 Lyrical base image.
- Live ROS smoke test: Passed for graph discovery, clock, odometry, TF, LiDAR,
  `/cmd_vel`, pause, single-step, and reset.
- Automated coverage: Passed with 55 bridge-protocol assertions, five Python
  client tests, four ROS mapping tests, and the complete Godot 4.6.1 suite.

## Phase 8 — Scenarios and reproducibility

Status: Complete (2026-07-27)

- [x] Review Phase 8 scope and existing kernel, sensor, CLI, and scene APIs.
- [x] Define versioned JSON scenarios, JSONL recordings, and process-isolated batches.
- [x] Add deterministic schema, validation, encoding, and CLI tests.
- [x] Implement world selection, robot placement, physics, seed, and sensor configuration.
- [x] Record normalized configuration, timestamped robot state, and sensor output.
- [x] Add exact-duration headless scenario execution.
- [x] Add process-isolated batch execution.
- [x] Add valid, invalid, and reproducibility fixtures.
- [x] Document usage, output, security, performance, and supported scope.
- [x] Complete focused commits and the Phase 8 acceptance report.

Phase 9 must not begin until every Phase 8 acceptance criterion passes.

### Acceptance result

- Editor-independent execution: Passed with a project-local JSON scenario and
  dedicated headless runner.
- World and robot composition: Passed with an obstacle world, native
  differential-drive scene, explicit entity ID, and configured placement.
- Exact duration: Passed with 50 real-time Jolt steps at 0.02 seconds and a
  final simulation timestamp of exactly 1.0 second.
- Sensor configuration: Passed for global seed derivation, scheduled rates,
  noise, LiDAR geometry/ranges, and disabled headless camera output.
- Recording: Passed with embedded normalized configuration, 50 timestamped
  robot states, 165 scheduled sensor records, and completion metadata.
- Seeded reproducibility: Passed with two fresh Godot processes producing
  byte-identical 129,526-byte JSONL recordings.
- Invalid configuration: Passed with unknown fields rejected at status 2
  before simulation initialization.
- Batch execution: Passed with two process-isolated runs, separate output
  directories, persisted manifest, and per-run result metadata.
- Automated coverage: Passed with 25 focused scenario assertions and the
  complete Godot, Python, ROS mapping, bridge, and scenario integration suite.
