# Simulator bridge protocol

## Scope

Protocol version 1 is the local control and telemetry contract shared by the
pure-Python client and the optional ROS 2 adapter. The first transport is one
UTF-8 JSON object per line over TCP.

The server binds to `127.0.0.1` by default and accepts multiple clients. A
message line is limited to 1 MiB. Requests are processed on Godot's main
thread; they cannot call arbitrary scene methods or mutate arbitrary
properties.

## Envelopes

Request:

```json
{"version":1,"id":7,"op":"set_twist","args":{"robot":"robot.base","linear":0.4,"angular":0.2}}
```

Successful response:

```json
{"version":1,"id":7,"ok":true,"result":{},"simulation_time":1.25,"step_count":125}
```

Failed response:

```json
{"version":1,"id":7,"ok":false,"error":{"code":"invalid_argument","message":"linear must be finite"},"simulation_time":1.25,"step_count":125}
```

Subscribed event:

```json
{"version":1,"event":"clock","data":{"simulation_time":1.26,"step_count":126}}
```

Request IDs are client-defined JSON strings or numbers. Responses echo the
request ID. Stable error codes are intended for programmatic handling.

## Operations

| Operation | Arguments | Result |
| --- | --- | --- |
| `hello` | none | Protocol version, server name, capabilities and channels |
| `snapshot` | optional robot ID | Clock, robot, joints, frames and latest sensors |
| `set_twist` | robot, linear, angular | Applied clamped command |
| `set_joint_velocities` | robot, target map | Applied native wheel targets |
| `pause` | none | Clock state |
| `resume` | none | Clock state |
| `reset` | none | Reset epoch and zero-time snapshot |
| `single_step` | none | Accepted step count; completion arrives on `clock` |
| `subscribe` | channel array | Complete subscription set |
| `unsubscribe` | channel array | Complete subscription set |

Version 1 channels are `clock`, `state`, `scan`, and `camera`. `clock` and
`state` are emitted after completed simulation steps. Sensor channels follow
their own simulation-time schedules.

## Coordinate and unit convention

Wire values use SI units and ROS axes:

```text
Godot +X right   -> ROS -Y
Godot +Y up      -> ROS +Z
Godot -Z forward -> ROS +X
```

Thus a Godot vector `(x, y, z)` becomes ROS `(-z, -x, y)`. Orientations are
converted by the same basis change and serialized as quaternion
`[x, y, z, w]`. Pose, twist, odometry, transforms, LiDAR points, and sensor
mounts all use this convention.

LiDAR angles remain numerically unchanged: zero is forward, and positive
angles rotate counterclockwise around ROS `+Z`.

## Snapshot schema

The snapshot contains:

```text
clock
  fixed_delta, simulation_time, state, step_count
robot
  entity_id, name, pose, twist, command
joints[]
  name, position, velocity, effort
frames[]
  parent, child, translation, rotation
sensors
  scan, camera (latest available values or null)
reset_epoch
```

Transforms use arrays of three translation values and four quaternion values.
RGB pixels use `rgb8` bytes encoded with base64. JSON/base64 is deliberately an
MVP transport and not a high-throughput synthetic-data interface.

## Lifecycle semantics

Reset increments `reset_epoch`, restores registered scene state, resets sensor
schedules, returns simulation time and step count to zero, and preserves the
previous running or paused lifecycle state. Clients must discard cached state
from older epochs.

`single_step` is accepted only while paused. Godot completes the physics step
on the next physics tick, then emits a `clock` event. Synchronous clients wait
for that event rather than treating request acknowledgement as step
completion.

Disabled or unavailable sensors do not publish fabricated data. The latest
sensor entry is `null` until a measurement exists.

## Security and limits

There is no TLS, authentication, authorization, rate limiting, or hostile-input
hardening beyond schema and size validation. Keep the default loopback bind.
Do not expose the server directly to other machines or untrusted processes.
