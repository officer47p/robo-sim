# Transport

This directory contains the ROS-independent simulator bridge:

- `bridge_coordinates.gd` converts Godot vectors, orientations, transforms,
  and camera optical frames to ROS REP-103 conventions.
- `bridge_protocol.gd` validates version 1 requests, dispatches supported
  commands, and serializes snapshots and sensor measurements.

Socket polling is kept separate from these deterministic protocol components.
The optional Python and ROS 2 clients live outside the simulator runtime.

See [Simulator bridge protocol](../../docs/bridge-protocol.md) for the wire
schema and lifecycle behavior.
