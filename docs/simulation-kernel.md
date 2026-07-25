# Simulation kernel

## Clock contract

`SimulationClock` has three states: stopped, running, and paused. Its configured
fixed timestep is immutable during an initialized kernel run.

- `start` transitions stopped to running.
- `pause` transitions running to paused.
- `resume` transitions paused to running.
- Normal advancement succeeds only while running.
- Single-step succeeds only while paused and leaves the clock paused.
- Reset clears step count and time, then returns the clock to stopped.

Simulation time is always calculated as `step_count * fixed_delta`; elapsed
wall-clock and render-frame deltas never change it.

The kernel deactivates `PhysicsServer3D` while stopped or paused. A requested
single-step temporarily activates the physics server for one physics frame,
advances the clock and participants once, then returns to the paused state.

## Run modes

Real-time mode advances once per Godot physics tick. The kernel configures
`Engine.physics_ticks_per_second` to the reciprocal of the fixed timestep and
restores the previous engine value at shutdown.

Fast mode advances several logical steps per physics tick for unbounded runs.
A bounded CLI run executes all requested steps synchronously and exits, which
makes it suitable for automated headless experiments.

Valid fixed timesteps are reciprocals of whole tick rates from 1 through
1000 Hz. Fast-mode steps per tick range from 1 through 1024.

## Lifecycle participants

Any node in the `simulation_participant` group may implement these methods:

```gdscript
func simulation_initialize(context: Dictionary) -> void
func simulation_before_step(context: Dictionary) -> void
func simulation_after_step(context: Dictionary) -> void
func simulation_reset(context: Dictionary) -> void
func simulation_shutdown(context: Dictionary) -> void
```

Callbacks are ordered by scene path. The context contains `clock`,
`entity_registry`, `kernel`, and `logger`. A participant may implement only the
callbacks it needs.

## Entity identifiers and reset

Nodes in the `simulator_entity` group are registered in sorted scene-path order.
The registry assigns `entity-000001`, `entity-000002`, and so on. Set
`simulator_entity_id` metadata to request an explicit identifier suitable for
external references. IDs allow ASCII letters, digits, `_`, `.`, `:`, and `-`
and must be unique.

At initialization the kernel captures:

- `Node3D.transform`
- `RigidBody3D.linear_velocity`
- `RigidBody3D.angular_velocity`
- `RigidBody3D.sleeping`

Reset restores those values, clears the clock, and calls participant reset
hooks for component-specific state.

## Structured logs

Lifecycle events are emitted as one JSON object per line. Every record includes
`level`, `event`, `step_count`, `simulation_time`, and an event-specific
`fields` object. Timestamps always use simulation time.

## Example controls

- **Space:** pause or resume
- **N:** advance one step while paused
- **R:** reset and stop
- **S:** start after reset
- **Escape:** exit
