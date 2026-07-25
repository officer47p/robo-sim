# ADR-0003: Use velocity-controlled native robot bodies

- Status: Accepted
- Date: 2026-07-25

## Context

The first robot must demonstrate reusable robot, link, joint, and actuator
contracts; deterministic wheel control; Jolt collision participation; and
graphical and headless operation. Building physically constrained wheel joints
and torque motors immediately would couple the public control interfaces to
Jolt solver details before sensor and URDF requirements are known.

## Decision

Represent the mobile base as a native Godot `RigidBody3D` with chassis and wheel
collision geometry. Model wheel targets, velocity limits, acceleration limits,
and first-order motor response deterministically in GDScript. Convert measured
wheel velocities through differential-drive kinematics and apply the resulting
linear and yaw velocity to the body before each simulation step.

Represent links, joints, and actuators as named nodes with state dictionaries
that can later feed sensors and transport interfaces.

## Consequences

- The robot collides through Jolt and can be composed as a normal Godot scene.
- Wheel-control logic is deterministic and inexpensive to unit test.
- Pose, chassis velocity, commands, joints, and actuator state have stable
  programmatic interfaces.
- The implementation is velocity controlled rather than torque controlled.
- Wheel meshes and collision shapes are not articulated with hinge joints.
- Slip, torque saturation, drivetrain dynamics, and suspension fidelity are
  deferred until requirements and measurements justify them.
