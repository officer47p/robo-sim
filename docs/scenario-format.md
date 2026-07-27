# Scenario and recording format

## Scenario version 1

A scenario is a UTF-8 JSON object:

```json
{
  "schema_version": 1,
  "name": "obstacle-recording",
  "seed": 1200,
  "world": {
    "scene": "res://examples/scenarios/worlds/obstacle_world.tscn"
  },
  "robot": {
    "scene": "res://simulator/robots/differential_drive_robot.tscn",
    "entity_id": "robot.base",
    "translation": [0.0, 0.24, 1.0],
    "rotation_degrees": [0.0, 0.0, 0.0]
  },
  "physics": {
    "fixed_delta": 0.02
  },
  "duration": 1.0,
  "sensors": {
    "lidar": {
      "enabled": true,
      "update_frequency_hz": 10.0,
      "noise_standard_deviation": 0.0,
      "field_of_view_degrees": 270.0,
      "angular_resolution_degrees": 5.0,
      "minimum_range": 0.1,
      "maximum_range": 8.0,
      "collision_mask": 1
    },
    "rgb_camera": {
      "enabled": false
    }
  },
  "recording": {
    "enabled": true,
    "file": "obstacle-recording.jsonl"
  }
}
```

Unknown top-level and nested fields are rejected. Required fields are
`schema_version`, `name`, `seed`, `world`, `robot`, `physics`, and `duration`.
Recording defaults to disabled and sensors omitted from `sensors` retain their
scene configuration except for their derived random seed.

`duration / fixed_delta` must be an integer, so every run has an exact bounded
step count. Placement uses Godot coordinates: `+X` right, `+Y` up, and `-Z`
forward. Translation is in meters and rotation is XYZ Euler degrees.

All sensor instances receive a deterministic seed derived from the scenario
seed and their sorted scene path. A sensor entry may set `seed_offset` to
change its derived stream. Common settings are:

- `enabled`
- `update_frequency_hz`
- `bias`
- `noise_standard_deviation`
- `history_capacity`
- `seed_offset`

LiDAR additionally supports field of view, angular resolution, range bounds,
collision mask, and visualization. RGB cameras additionally support
resolution, field of view, clip planes, and cull mask.

## Recording version 1

Recordings are UTF-8 JSON Lines files. Each line is an independent JSON object.
The order is:

1. One `metadata` record containing the normalized scenario.
2. Zero or more `state` and `sensor` records in simulation order.
3. One `complete` record with final step count and simulation time.

Every state and sensor record has `step_count` and `timestamp`. State records
contain the robot pose, velocities, commands, and native joint state available
from `RobotBase`. Sensor records contain the sensor name, sequence, and encoded
measurement data.

Version 1 records RGB frame dimensions and camera metadata but omits raw pixel
bytes. This keeps the deterministic state recorder bounded and avoids base64
inflation. The bridge camera API remains available for live image consumers.

## Batch manifest version 1

```json
{
  "schema_version": 1,
  "scenarios": [
    "res://examples/scenarios/obstacle_recording.json",
    "res://examples/scenarios/obstacle_recording.json"
  ]
}
```

The batch launcher starts a fresh headless Godot process for every entry and
places recordings in a caller-selected output directory.
