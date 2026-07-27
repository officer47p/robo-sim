# Transport

This directory contains the ROS-independent simulator bridge:

- `bridge_coordinates.gd` converts Godot vectors, orientations, transforms,
  and camera optical frames to ROS REP-103 conventions.
- `bridge_protocol.gd` validates version 1 requests, dispatches supported
  commands, and serializes snapshots and sensor measurements.
- `simulator_bridge_server.gd` polls loopback TCP peers and routes bounded
  newline-delimited JSON requests and subscribed events.

The optional Python and ROS 2 clients live outside the simulator runtime.

See [Simulator bridge protocol](../../docs/bridge-protocol.md) for the wire
schema and lifecycle behavior, [Python client](../../docs/python-client.md) for
scripting, and [ROS 2 bridge](../../docs/ros2-bridge.md) for ROS mappings.
