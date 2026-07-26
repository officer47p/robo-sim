# ADR-0006: Maintain a scoped internal URDF importer

- Status: Accepted
- Date: 2026-07-26

## Context

Phase 5 needs a deliberately limited URDF importer with explicit coordinate
conversion, stable diagnostics, separated visual/collision geometry,
fixture-based tests, and deterministic reimport behavior.

The current Godot Asset Store offers
[Godot URDF](https://store.godotengine.org/asset/brean/godot-urdf/), a
BSD-3-Clause Godot 4 addon based on
[`askarkg12/godot_urdf`](https://github.com/askarkg12/godot_urdf). Its
published design generates flattened `RigidBody3D`, `CollisionShape3D`, and
`Generic6DOFJoint3D` nodes and includes a differential-drive controller. The
upstream repository has a small code and release surface, no tagged releases,
and minimal public format/diagnostic documentation.

Adopting that implementation would still require substantial project-specific
work around strict subset validation, actionable diagnostics, coordinate
conversion, import-resource replacement, and the exact scene contract used by
Robo Sim.

## Decision

Implement and maintain a small internal GDScript importer under
`addons/robo_sim_urdf/`.

Split it into:

1. A render-independent XML parser and semantic validator.
2. An explicit URDF-to-Godot coordinate conversion layer.
3. A scene builder that creates separate link, visual, collision, and joint
   nodes.
4. A thin `EditorImportPlugin` that saves one `PackedScene` at Godot's stable
   import destination.

Support only the Phase 5 subset and reject structures that cannot be
represented faithfully. Preserve stable machine-readable diagnostic codes in
addition to actionable messages.

Do not copy or vendor community importer code in this phase.

## Consequences

- Parser, conversion, diagnostics, and scene shape can be tested headlessly
  without loading the editor UI.
- Reimport replaces one generated `PackedScene`; it does not append nodes to an
  existing scene.
- The importer has no ROS, package-manager, or third-party addon dependency.
- The supported subset remains intentionally smaller than community tools.
- New URDF elements require explicit validation, tests, documentation, and a
  deliberate scene representation.
- A future adoption decision can be revisited if a community importer develops
  a compatible diagnostic and scene contract.
