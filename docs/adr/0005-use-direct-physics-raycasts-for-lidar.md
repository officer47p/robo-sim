# ADR-0005: Use direct physics raycasts for planar LiDAR

- Status: Accepted
- Date: 2026-07-26

## Context

The first perception sensor needs deterministic scan geometry, collision-layer
filtering, headless execution, and practical ray counts without requiring a
rendering pipeline. A scene could contain one `RayCast3D` node per beam, or the
sensor could issue queries directly through the current 3D physics space.

## Decision

Implement planar LiDAR as a simulation participant that batches
`PhysicsDirectSpaceState3D.intersect_ray()` queries when a scan is due.
Generate angles from field of view and angular resolution using a local `-Z`
forward convention. Include both endpoints for partial scans and omit the
duplicate endpoint for full rotations.

Use physics collision masks for filtering, exclude a collision target's own
RID, and keep visualization outside the measurement contract.

## Consequences

- Scans work without cameras, rendering, or a visible viewport.
- Ray count and angular positions are derivable from configuration alone.
- Collision filtering has the same semantics as the configured Godot physics
  world.
- Direct queries avoid hundreds of persistent scene nodes.
- Physics results still depend on the active Godot/Jolt world and its current
  collision state.
- The GDScript implementation remains until a recorded benchmark identifies a
  bottleneck worth optimizing.
