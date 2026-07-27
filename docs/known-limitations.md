# Known limitations

Phase 8 provides deterministic simulation timing, one native
differential-drive robot, core sensors, planar physics-raycast LiDAR, and a
scoped URDF scene importer with independently scheduled RGB cameras, Python
control, an optional external ROS 2 adapter, and reproducible recorded
scenarios.

- URDF import supports a single open link tree with fixed, revolute,
  continuous, and prismatic joints. Closed chains and soft bodies are rejected.
- Gazebo extensions, transmissions, mimic behavior, and complex material or
  texture definitions are diagnosed but not imported.
- Imported physical joints use `Generic6DOFJoint3D` constraints without
  actuator or motor behavior.
- Complete URDF inertia data is preserved as metadata, but Jolt receives the
  diagonal link-frame approximation. Off-diagonal inertia terms and rotated
  inertial frames produce warnings.
- `package://` mesh paths require explicit package-root mappings. External mesh
  paths that escape the project are rejected.
- Scenario version 1 supports one project-local `RobotBase` scene and one world
  scene. It does not instantiate passive URDF-generated roots as controllable
  runtime robots.
- Scenarios do not contain controller programs, command timelines, triggers,
  multi-robot composition, or dynamic spawning.
- JSONL recording flushes every state and sensor record. It favors
  inspectability and recovery over high-rate logging throughput.
- RGB pixel bytes are omitted from scenario recordings. Images remain
  available through live bridge consumers when graphical rendering is active.
- Batch execution starts one Godot process per run. This provides isolation but
  adds startup time.
- Native `--headless` mode disables Godot rendering, so RGB cameras allocate no
  viewport and publish no pixel frames in that mode.
- Approximate depth camera output is not implemented. The Compatibility
  renderer has no stable renderer-neutral metric depth readback.
- RGB output is not pixel-deterministic across renderers, GPUs, drivers, or
  operating systems.
- RGB frame delivery is deferred outside physics callbacks, but GPU-to-CPU
  image readback can still add main-thread latency at high resolutions or
  rates.
- Bridge version 1 is a local newline-delimited JSON protocol. Image base64
  encoding is not suitable for high-throughput synthetic data.
- The bridge has no authentication, encryption, authorization, rate limiting,
  reconnection, or hostile-network hardening. Its supported deployment is a
  trusted loopback interface only.
- The Python and ROS clients are synchronous and currently control one native
  robot per bridge connection.
- ROS 2 Lyrical is the primary validated distribution and Jazzy is supported
  by policy. Other distributions are untested.
- The ROS package consumes the separately installed `robo-sim-client`; it is
  not yet published to a package registry.
- Differential-drive wheels have visual and collision geometry, but they are
  not connected by physical hinge joints or torque motors. The controller
  applies the wheel-derived chassis velocity to a Jolt `RigidBody3D`.
- The differential-drive controller models velocity, acceleration, and
  first-order motor response; it does not model motor torque, wheel slip,
  battery voltage, drivetrain backlash, or encoder quantization.
- The current robot locks roll and pitch for stability and has no passive
  caster joint.
- Sensor bias is one scalar applied independently to every noisy component.
  Per-axis bias, random walk, covariance, drift, and calibration models are not
  implemented.
- The approximate IMU differentiates rigid-body velocity in the sensor body
  frame. It does not model gravity as specific force, vibration, coning,
  sculling, saturation, or temperature.
- The contact sensor reports colliding body identities and a scalar contact
  signal, not contact points, normals, impulses, or force.
- Sensor rates above the simulation tick rate emit multiple scheduled samples
  from the same physics state.
- LiDAR is a single planar scan with one return per ray. It does not model beam
  divergence, intensity, material response, multi-return echoes, rolling scan
  timing, or motion distortion.
- LiDAR rays execute sequentially in GDScript against the current physics
  space. The recorded benchmark is diagnostic and not a cross-platform
  throughput guarantee.
- LiDAR visualization is an unshaded debug-line mesh, not a stable rendering or
  synthetic-data interface.
- Reset automatically restores `Node3D` transforms and `RigidBody3D` linear
  velocity, angular velocity, and sleeping state only. Other mutable state must
  be restored by a `simulation_reset` participant callback.
- Fast mode advances the simulator clock and participant callbacks faster than
  real time. Multiple Jolt substeps per engine tick are not implemented yet.
- Stable generated entity IDs depend on deterministic scene-path ordering.
  Persisted/external identities should use explicit metadata IDs.
- CI currently validates Ubuntu only; macOS and Windows are supported targets
  but are manually verified.
- No exported application artifacts are produced.
- Jolt and Godot's real-time rigid-body pipeline are not intended to reproduce
  a high-fidelity engineering dynamics solver.

The next recommended milestone is generic runtime URDF actuation, followed by
Phase 9 profiling and release hardening.
