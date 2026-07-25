# Differential-drive robot

## Model

`DifferentialDriveRobot` is a native Godot `RigidBody3D` controlled from the
fixed-step simulation lifecycle. Its two wheel actuators are updated before
each logical simulation step. Their measured velocities are converted to a
chassis linear and yaw velocity, which is applied to the Jolt body.

The robot has chassis and wheel collision shapes, so it participates in Jolt
collisions. Roll and pitch are locked for stable mobile-base behavior. The
wheel meshes rotate from measured actuator state.

## Configuration

All velocities use SI units except wheel angular quantities:

| Property | Unit | Default | Meaning |
| --- | --- | ---: | --- |
| `wheel_radius` | m | 0.10 | Driven wheel radius |
| `wheel_separation` | m | 0.50 | Distance between wheel centers |
| `maximum_wheel_velocity` | rad/s | 12.0 | Symmetric wheel-speed limit |
| `maximum_wheel_acceleration` | rad/s² | 30.0 | Symmetric per-step rate limit |
| `motor_response_time` | s | 0.12 | First-order velocity response constant |
| `maximum_linear_command` | m/s | 0.80 | Programmatic chassis command limit |
| `maximum_angular_command` | rad/s | 3.0 | Programmatic yaw command limit |

The controller uses:

```text
left  = (linear - angular * separation / 2) / radius
right = (linear + angular * separation / 2) / radius
```

Each wheel target is clamped independently. Acceleration and motor response are
applied to measured wheel velocity, so sudden and zero commands remain bounded.

## Control

Programmatic control accepts a forward linear velocity and positive-left yaw
velocity:

```gdscript
var robot: DifferentialDriveRobot = $DifferentialDriveRobot
robot.set_twist_command(0.5, 0.0)
robot.set_twist_command(0.0, 1.0)
robot.stop()
```

The example supports **W/S** or up/down for translation and **A/D** or
left/right for rotation. **Space** pauses or resumes, **N** single-steps while
paused, **R** resets, **Enter** starts after reset, and **Escape** exits.

## State

`get_robot_state()` returns:

- global pose
- world linear and angular velocity
- current command
- simulator entity identifier
- left and right joint position/velocity/effort
- left and right actuator target/measured velocity and limits

Zero commands decay through the configured motor response and snap to an exact
zero below a small threshold.

## Acceptance scenario

The automated scene runs the same fixed command sequence twice with a reset in
between:

1. Forward for 1.2 simulation seconds.
2. Reverse for 1.2 simulation seconds.
3. Rotate for 1.6 simulation seconds.
4. Stop for 1.6 simulation seconds.

It requires forward travel above 0.35 m, reverse travel above 0.20 m, rotation
above 1.0 rad, final chassis and wheel speed below 0.02, and repeated final pose
errors below 0.03 m and 0.03 rad.

These are regression tolerances for the supported Godot/Jolt version, not a
claim of engineering dynamics accuracy.
