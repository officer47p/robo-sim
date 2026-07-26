# Sensors

This package contains simulation-timed sensors. Every sensor uses
the shared `SimulationSensor` scheduler and supports update frequency,
enable/disable state, constant scalar bias, Gaussian noise, seeded
reproducibility, reset, and simulation timestamps.

Implemented sensors:

- wheel encoders
- joint state
- ground-truth pose
- approximate IMU
- rigid-body contact
- planar physics-raycast LiDAR
- asynchronously delivered RGB camera

See [Sensors](../../docs/sensors.md) for scheduling, measurement fields, units,
and fidelity limitations. See [Physics-raycast LiDAR](../../docs/lidar.md) for
the LiDAR scan convention and output schema, and [RGB camera](../../docs/rgb-camera.md)
for viewport rendering and platform behavior.
