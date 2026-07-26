# Integration tests

Cross-component and scene-level tests are orchestrated by `tools/check.sh`.

- `sensor_smoke_test.tscn` validates the integrated robot's simulation-timed
  encoder, joint, pose, IMU, and contact output.
- `lidar_smoke_test.tscn` validates known Jolt obstacle ranges, collision-layer
  filtering, exact scan scheduling, reproducible seeded noise, and graphical
  versus headless visualization behavior.
- `urdf_editor_import_test.gd` loads fixture `.urdf` paths through Godot's
  enabled editor importer and validates their generated `PackedScene` shape.
