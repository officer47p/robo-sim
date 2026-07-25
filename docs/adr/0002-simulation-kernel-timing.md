# ADR-0002: Use a step-count-based simulation kernel

- Status: Accepted
- Date: 2026-07-25

## Context

Robotics state, control, and sensor data need a shared timestamp independent of
rendering. The simulator must support interactive real-time execution,
faster-than-real-time headless runs, pause, single-step, reset, and repeated
bounded runs with equivalent results.

Accumulating frame deltas introduces drift and makes the result depend on
render scheduling. Using wall-clock time would also make headless fast runs
nondeterministic.

## Decision

Use an integer completed-step count as the authoritative clock state. Derive
simulation time by multiplying that count by the configured fixed timestep.

Align real-time runs with Godot's integer physics tick rate. Restrict configured
timesteps to reciprocals of whole rates from 1 through 1000 Hz. Let fast runs
advance several logical simulation steps per engine tick, and execute bounded
fast CLI runs synchronously.

Discover lifecycle participants and simulator entities through explicit Godot
groups, then order both by scene path. Generate stable sequential entity IDs
from that order while permitting explicit unique IDs through node metadata.

## Consequences

- Render rate does not affect simulator timestamps or participant scheduling.
- Repeated inputs produce exactly equivalent clock and lifecycle results.
- Some arbitrary decimal timestep values are rejected.
- Scene hierarchy changes can change generated IDs; integrations should use
  explicit entity IDs.
- Components with state beyond supported transforms and rigid-body velocity
  must implement the reset callback.
- Fast logical steps do not yet represent multiple Jolt substeps within one
  Godot physics tick. That boundary must be addressed when native dynamic robot
  bodies are introduced.
