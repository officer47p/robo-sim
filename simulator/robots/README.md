# Robots

This package contains the reusable native robot layer:

- `RobotBase`: registered `RigidBody3D` identity and robot-state interface
- `RobotLink`: named link state
- `RobotJoint`: named joint position, velocity, and effort state
- `RobotActuator`: common velocity-command and enable/reset contract
- `WheelVelocityActuator`: limited acceleration and first-order motor response
- `DifferentialDriveKinematics`: wheel/chassis velocity conversion
- `DifferentialDriveController`: simulation-timed control participant
- `DifferentialDriveRobot`: configurable native mobile robot

See [Differential drive](../../docs/differential-drive.md) for configuration and
usage.
