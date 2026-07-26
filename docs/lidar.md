# Physics-raycast LiDAR

`RaycastLidarSensor` is a planar range sensor backed by Godot/Jolt physics
raycasts. It uses the shared `SimulationSensor` scheduler, so scan timestamps,
enable/disable behavior, reset, seeded noise, and history follow the same
simulation-time contract as the other sensors.

## Scan geometry

The scan plane is the target node's local XZ plane. Zero radians points along
Godot's local forward axis (`-Z`), and positive angles rotate around local
`+Y`. `sensor_offset` moves the ray origin in the target's local coordinates.

A partial field of view includes both endpoints. For example, 180 degrees at
45-degree resolution produces `[-90, -45, 0, 45, 90]`. A 360-degree scan omits
the duplicate positive endpoint, so 360 degrees at 90-degree resolution
produces `[-180, -90, 0, 90]`.

The field of view must contain an integral number of angular increments.
Configurations are limited to 4096 rays per scan.

## Configuration

| Property | Meaning |
| --- | --- |
| `field_of_view_degrees` | Angular extent in `(0, 360]` degrees |
| `angular_resolution_degrees` | Positive angle between adjacent rays |
| `minimum_range` | Nonnegative ray start distance in meters |
| `maximum_range` | Ray end distance in meters, greater than the minimum |
| `update_frequency_hz` | Scans per simulated second |
| `collision_mask` | Physics layers that can return a hit |
| `sensor_offset` | Local mounting offset from the target |
| `bias` | Constant range offset applied to hits |
| `noise_standard_deviation` | Gaussian range noise applied to hits |
| `random_seed` | Reproducible noise sequence seed |
| `visualization_enabled` | Draw scan rays when a graphical display exists |
| `visualization_color` | Unshaded debug-line color |

The target can be assigned with `target_path` or `set_target()`. When the target
is a `CollisionObject3D`, its own RID is excluded from ray queries. Rays begin
at `minimum_range`, so nearer geometry is not reported.

## Measurement data

Each measurement envelope contains these `data` fields:

| Field | Type | Meaning |
| --- | --- | --- |
| `angle_min`, `angle_max` | `float` | First and last ray angle in radians |
| `angle_increment` | `float` | Angular spacing in radians |
| `minimum_range`, `maximum_range` | `float` | Configured limits in meters |
| `collision_mask` | `int` | Physics mask used for the scan |
| `origin` | `Vector3` | Global scan origin |
| `ray_count` | `int` | Number of ranges |
| `ranges` | `PackedFloat32Array` | Range per ray in meters |
| `hit_flags` | `PackedByteArray` | One for a hit, zero for no hit |
| `hit_points` | `PackedVector3Array` | Global hit or maximum-range endpoints |
| `valid` | `bool` | Whether a target/world was available for queries |

A miss reports exactly `maximum_range` and is not perturbed by bias or noise.
A hit is measured from the true origin, then bias/noise is applied and the
range is clamped to the configured limits. `hit_points` retain the physical
query endpoints rather than noise-adjusted synthetic points.

## Optional visualization

When `visualization_enabled` is true, the sensor builds one transient
`ImmediateMesh` of unshaded lines and refreshes it after each scan. The mesh is
debug output only and never feeds back into measurements.

The sensor detects Godot's headless display driver and does not create a mesh
in that environment, even when the property is enabled. Disabling
visualization or shutting down the simulation removes the mesh. The default
differential-drive robot enables visualization for graphical runs.

## Default robot

The differential-drive robot mounts a 270-degree, 5-degree-resolution LiDAR at
10 Hz. It uses collision layer 1, ranges from 0.1 to 8 meters, and exposes the
sensor at `Sensors/Lidar`.

## Performance benchmark

Run the repeatable headless benchmark directly:

```bash
godot --headless --path . res://tools/lidar_benchmark.tscn
```

The scene performs ten scans inside a four-wall Jolt collision world with
visualization and history disabled. It checks the output shape and reports
elapsed wall time, but it intentionally enforces no platform-specific timing
threshold.

The following single-run measurements were recorded on 2026-07-26 with Godot
4.6.1, Jolt, headless Compatibility rendering, macOS 26.5.2 arm64, and an Apple
M3:

| Case | Rays/scan | Total rays | Baseline rays/s | Final rays/s |
| --- | ---: | ---: | ---: | ---: |
| Coarse (4°) | 90 | 900 | 254,094 | 690,184 |
| Standard (1°) | 360 | 3,600 | 110,565 | 695,115 |
| Dense (0.25°) | 1,440 | 14,400 | 32,389 | 684,476 |

Profiling showed that the baseline regenerated the entire angle array for each
ray, producing quadratic preparation work. Reusing the per-scan angle array
removed that defect. These values are diagnostic local results, not portable
performance guarantees.
