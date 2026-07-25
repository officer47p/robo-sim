# Known limitations

Phase 0 is a repository and quality foundation. It intentionally has no
robotics behavior.

- No simulation clock or lifecycle controls exist.
- No robot, joint, actuator, or controller interfaces exist.
- No sensors or sensor scheduling exist.
- No URDF import is available.
- No scenario format, recording, or batch execution is available.
- No camera output or rendering contract is defined.
- No ROS 2 or other external transport is implemented.
- CI currently validates Ubuntu only; macOS and Windows are supported targets
  but are manually verified.
- No exported application artifacts are produced.
- Jolt and Godot's real-time rigid-body pipeline are not intended to reproduce
  a high-fidelity engineering dynamics solver.

The next recommended milestone is Phase 1: a fixed-step simulation kernel with
bounded headless execution, lifecycle controls, stable entity identifiers, and
deterministic clock tests.
