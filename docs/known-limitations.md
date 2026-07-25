# Known limitations

Phase 1 provides deterministic simulation timing and lifecycle orchestration.
It intentionally has no robotics behavior.

- No robot, joint, actuator, or controller interfaces exist.
- No sensors or sensor scheduling exist.
- No URDF import is available.
- No scenario format, recording, or batch execution is available.
- No camera output or rendering contract is defined.
- No ROS 2 or other external transport is implemented.
- Reset automatically restores `Node3D` transforms and `RigidBody3D` linear
  velocity, angular velocity, and sleeping state only. Other mutable state must
  be restored by a `simulation_reset` participant callback.
- Fast mode advances the simulator clock and participant callbacks faster than
  real time. Multiple Jolt substeps per engine tick are not implemented yet.
- Pause is a simulator-clock and participant contract; Phase 1 has no dynamic
  robot bodies on which to validate a paused Jolt world.
- Stable generated entity IDs depend on deterministic scene-path ordering.
  Persisted/external identities should use explicit metadata IDs.
- CI currently validates Ubuntu only; macOS and Windows are supported targets
  but are manually verified.
- No exported application artifacts are produced.
- Jolt and Godot's real-time rigid-body pipeline are not intended to reproduce
  a high-fidelity engineering dynamics solver.

The next recommended milestone is Phase 2: reusable robot, joint, and actuator
interfaces plus a native differential-drive example.
