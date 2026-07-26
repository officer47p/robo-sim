# ADR-0004: Schedule sensors from simulation time

- Status: Accepted
- Date: 2026-07-26

## Context

Sensor output must remain independent from rendering, use monotonic simulator
timestamps, support rates that differ from the physics tick rate, stop cleanly
when disabled, and reproduce noise after reset when configured with the same
seed.

Adding a per-sensor timer node would couple output to scene-tree timing and make
fast/headless behavior harder to reason about. Incrementing a next timestamp by
a floating period would accumulate drift over long runs.

## Decision

Implement one `SimulationSensor` lifecycle participant base. Derive every due
sample timestamp as `sample_index / update_frequency_hz` and evaluate the
schedule after each logical simulation step.

Advance the sample index while disabled without publishing, preventing
reenable-time backfill. Reset the index, output sequence, bounded history, and
Godot `RandomNumberGenerator` seed during simulation reset.

Use a common measurement envelope and scalar constant-bias/Gaussian-noise model.
Vector sensors apply the scalar model independently to each component.

## Consequences

- Render frames and wall-clock speed cannot change measurement counts or
  timestamps.
- Scheduled timestamps do not accumulate period-addition drift.
- Equal seeds and inputs reproduce identical noise sequences, including after
  reset.
- Sensor frequencies above the fixed simulation rate can produce multiple
  timestamped samples from one physics state.
- The common scalar noise model is intentionally simple and will need extension
  for covariance, per-axis bias, drift, and calibration behavior.
