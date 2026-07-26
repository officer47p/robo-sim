# ADR-0007: Use on-demand SubViewports for RGB cameras

- Status: Accepted
- Date: 2026-07-26

## Context

Camera sensors must follow simulation-time schedules without coupling physics
steps to the render loop. Each camera needs independent resolution, field of
view, clipping planes, and enable state. Native Godot headless mode disables
rendering, while the project intentionally uses the Compatibility renderer for
its broad platform support.

The root viewport is tied to the interactive window and cannot provide
independent sensor dimensions or schedules. A dedicated `SubViewport` can
share the scene's `World3D`, own one `Camera3D`, and update only when requested.

Godot exposes color output through `ViewportTexture`. It does not expose a
portable metric depth-buffer readback for the Compatibility renderer.
`RenderingDevice` depth access is unavailable in Compatibility and native
headless modes, and replacement-material rendering would require maintaining a
second representation of arbitrary imported scenes.

## Decision

Give every RGB camera sensor one dedicated, shared-world `SubViewport` and one
`Camera3D`. Keep the viewport in `UPDATE_DISABLED` except when a scheduled
simulation timestamp requests a frame.

Queue due simulation timestamps during the sensor lifecycle callback. Complete
the render after `RenderingServer.frame_post_draw`, then defer CPU image
readback and measurement publication outside the physics callback. Preserve
scheduled simulation time in the measurement envelope rather than substituting
wall-clock or render time.

When rendering is unavailable, continue advancing the camera schedule without
allocating a viewport or publishing pixel frames. Disabling a camera also
disables its viewport and discards pending capture work.

Defer approximate depth output until a renderer-neutral, maintainable depth
source is available. Do not switch the whole project away from Compatibility
or label physics-raycast grids as rendered depth merely to satisfy this phase.

## Consequences

- Cameras have independent schedules and render targets.
- Physics callbacks only request frames; they do not wait for rendering or GPU
  readback.
- A published `Image` is an independent CPU snapshot suitable for later
  transport.
- Multiple due timestamps before one render may share the same pixel snapshot,
  matching the existing high-rate sensor rule that multiple samples in one
  engine tick share current state.
- CPU readback still has a cost after rendering; high resolutions and rates
  are not a hard-real-time path.
- Native `--headless` execution produces no RGB frames, but all non-visual
  simulation continues.
- Depth cameras remain an explicit limitation rather than a renderer-specific
  maintenance burden.

## References

- [Godot `SubViewport` documentation](https://docs.godotengine.org/en/stable/classes/class_subviewport.html)
- [Godot `RenderingServer.frame_post_draw` documentation](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html)
- [Godot `Texture2D.get_image` documentation](https://docs.godotengine.org/en/stable/classes/class_texture2d.html)
