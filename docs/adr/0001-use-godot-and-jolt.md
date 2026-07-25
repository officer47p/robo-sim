# ADR-0001: Use Godot 4.6 and Jolt

- Status: Accepted
- Date: 2026-07-25

## Context

Robo Sim needs a permissively licensed, cross-platform runtime with a capable
3D scene graph, editor, rigid-body physics, scripting, and headless execution.
It should remain approachable to contributors and should not require a native
toolchain for early simulator work.

The simulator needs collision queries and rigid-body behavior suitable for
lightweight mobile-robot experiments. It does not need an engineering-grade
multibody solver or photorealistic rendering.

## Decision

Use the standard Godot 4.6.1 build as the application runtime and editor. Use
GDScript for orchestration and prototypes. Use the Jolt module built into
Godot as the 3D physics engine.

The repository pins the supported engine patch version so local and CI
behavior do not silently drift. `project.godot` explicitly selects
`Jolt Physics`, even though Jolt is the default for new Godot 4.6 projects, so
the choice remains visible during future upgrades.

## Rationale

Godot provides the scene composition, rendering, input, scripting, resource
import, and headless runtime needed by the planned simulator in one
open-source dependency. GDScript keeps early iteration and test setup small.

Jolt is integrated into Godot 4.6 and emphasizes robust, performant rigid-body
simulation. Selecting the built-in module avoids maintaining a separate
physics extension.

## Alternatives considered

### Godot Physics

This would reduce reliance on Jolt-specific behavior but provides no compelling
Phase 0 advantage. Keeping the physics choice explicit makes later comparison
possible if profiling or correctness tests uncover a problem.

### A custom engine or renderer

This would provide tighter control at the cost of implementing editor tooling,
scene management, rendering, asset import, and platform support before any
robotics work. That cost conflicts with the lightweight project objective.

### A specialized robotics simulator

Existing robotics platforms offer broader model and middleware support, but
adopting one would not meet the objective of building a small Godot-native
simulator with an independently testable core.

## Consequences

- Simulator behavior is constrained by Godot's node lifecycle and physics API.
- Physics correctness must be measured against project-specific tolerances.
- Jolt-specific limitations, especially joint differences, must be tested
  before articulated robot behavior is considered supported.
- Fixed-step simulator time must be layered explicitly over the engine in
  Phase 1 rather than inferred from rendering.
- C++ GDExtension remains available for measured bottlenecks or a future native
  ROS 2 integration, but it is not a default dependency.

## References

- [Godot 4.6.1 maintenance release](https://godotengine.org/article/maintenance-release-godot-4-6-1/)
- [Godot 4.6: Using Jolt Physics](https://docs.godotengine.org/en/4.6/tutorials/physics/using_jolt_physics.html)
