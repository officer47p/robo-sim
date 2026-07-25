# Known limitations

Phase 2 provides deterministic simulation timing and one native
differential-drive robot.

- No sensors or sensor scheduling exist.
- No URDF import is available.
- No scenario format, recording, or batch execution is available.
- No camera output or rendering contract is defined.
- No ROS 2 or other external transport is implemented.
- Differential-drive wheels have visual and collision geometry, but they are
  not connected by physical hinge joints or torque motors. The controller
  applies the wheel-derived chassis velocity to a Jolt `RigidBody3D`.
- The differential-drive controller models velocity, acceleration, and
  first-order motor response; it does not model motor torque, wheel slip,
  battery voltage, drivetrain backlash, or encoder quantization.
- The current robot locks roll and pitch for stability and has no passive
  caster joint.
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

The next recommended milestone is Phase 3: simulation-timed encoders, joint
state, ground-truth pose, approximate IMU, and contact sensors.
