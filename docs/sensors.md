# Sensors

## Shared contract

Every sensor derives from `SimulationSensor` and publishes a dictionary through
the `measurement_published` signal:

```text
sensor       stable sensor name
sequence     zero-based published measurement sequence
timestamp    scheduled simulation time in seconds
data         sensor-specific fields
```

`last_measurement` always references the most recent output.
`measurement_count` counts outputs since initialization or reset.
`history_capacity` optionally retains a bounded recent history.

All sensors expose:

| Property | Meaning |
| --- | --- |
| `update_frequency_hz` | Scheduled samples per simulation second |
| `enabled` | Whether due samples publish |
| `bias` | Constant scalar added to each noisy component |
| `noise_standard_deviation` | Gaussian standard deviation |
| `random_seed` | Reproducible pseudo-random sequence seed |
| `history_capacity` | Maximum retained measurements; zero disables history |

The next sample timestamp is calculated as `sample_index / frequency`, avoiding
accumulated scheduling drift. Disabled sensors still advance their schedule, so
reenabling does not backfill measurements from the disabled interval. Reset
clears counts/history and rewinds the schedule and seeded random generator.

If a configured frequency exceeds the simulation tick rate, multiple
measurements can be emitted during one logical step. Those measurements have
distinct scheduled timestamps but share the current physics state.

## Wheel encoder

`WheelEncoderSensor` publishes:

- left/right wheel position in radians
- left/right wheel velocity in radians per second
- signed integer tick counts
- configured ticks per revolution

Tick counts are rounded from the noisy/bias-adjusted wheel position. The
default resolution is 2048 ticks per revolution.

## Joint state

`JointStateSensor` publishes a stable left-then-right array containing each
joint's name, position in radians, velocity in radians per second, and effort.
Effort is currently zero because the robot is velocity controlled.

## Ground-truth pose

`GroundTruthPoseSensor` publishes global position in meters, orientation as a
quaternion and Euler vector, and world linear/angular velocity. Optional noise
is applied independently to position, Euler orientation, and velocity
components.

## Approximate IMU

`ImuSensor` publishes body-frame angular velocity and body-frame linear
acceleration plus the global orientation quaternion. Linear acceleration is a
finite difference of world rigid-body velocity over sensor sample time,
transformed into the current body frame.

The model intentionally excludes gravity as accelerometer specific force. The
first sample uses velocity captured at sensor initialization or reset.

## Contact

`ContactSensor` requires a `RigidBody3D` with contact monitoring enabled. It
publishes the raw number of colliding bodies, sorted body names/entity IDs, and
a scalar `contact_signal` to which configured bias/noise is applied.

## Physics-raycast LiDAR

`RaycastLidarSensor` publishes planar ranges from direct Jolt physics queries.
It supports configurable field of view, angular resolution, range limits,
collision masks, local mounting offset, scan frequency, and seeded range
noise. See [Physics-raycast LiDAR](lidar.md) for scan geometry and the complete
measurement schema.

## RGB camera

`RgbCameraSensor` schedules dedicated-viewport captures from simulation time,
then delivers completed `Image` snapshots outside the physics callback. Each
camera has independent resolution, perspective field of view, clipping planes,
render cull mask, mounting transform, and frequency. See
[RGB camera](rgb-camera.md) for its frame schema, lifecycle, and platform
limitations.

Unlike scalar and vector sensors, the camera does not currently apply the
shared bias or Gaussian-noise fields to pixels.

## Default robot sensors

The native differential-drive robot includes:

| Sensor | Rate |
| --- | ---: |
| Wheel encoder | 50 Hz |
| Joint state | 25 Hz |
| Ground-truth pose | 20 Hz |
| IMU | 50 Hz |
| Contact | 10 Hz |
| LiDAR | 10 Hz |
| RGB camera | 10 Hz, disabled by default |

Each sensor is available below the robot's `Sensors` node and can be disabled
or reconfigured independently before simulation initialization.
