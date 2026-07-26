# RGB camera

`RgbCameraSensor` renders perspective RGB frames through a dedicated
`SubViewport`. The viewport shares the target node's `World3D`, so it sees the
same visual scene while retaining an independent camera, resolution, and
update schedule.

## Configuration

| Property | Meaning |
| --- | --- |
| `resolution` | Output width and height, each from 2 through 4,096 pixels |
| `field_of_view_degrees` | Vertical perspective field of view between 0 and 180 degrees |
| `near_clip` | Positive near clipping distance in meters |
| `far_clip` | Far clipping distance in meters, greater than `near_clip` |
| `cull_mask` | Godot 3D render layers visible to this camera |
| `mount_transform` | Camera transform relative to the target node |
| `target_path` | `Node3D` whose world and transform mount the camera |
| `update_frequency_hz` | Scheduled frames per simulation second |
| `enabled` | Whether due frames request rendering and publish |

The camera follows Godot's `Camera3D` convention: local `-Z` is forward and
local `+Y` is up. `configure_camera()` validates and applies the render
configuration at runtime.

## Measurement

Every completed frame uses the shared sensor envelope. Its `data` dictionary
contains:

```text
available                 true for every published RGB frame
camera_transform          world transform used for the render
cull_mask                 configured 3D render-layer mask
far_clip                  configured far plane in meters
field_of_view_degrees     configured vertical field of view
format                    Godot Image.Format value
frame_id                  zero-based completed-render identifier
height                    captured pixel height
image                     independent CPU Image snapshot
near_clip                 configured near plane in meters
projection                "perspective"
resolution                captured Vector2i dimensions
width                     captured pixel width
```

The measurement envelope timestamp is the scheduled simulation time, not a
wall-clock render time. If several samples become due before one rendered
frame completes, they receive distinct timestamps and sequences but share that
frame's `frame_id` and pixel snapshot. This mirrors the shared sensor rule for
frequencies above the engine update rate.

## Delivery and resource lifecycle

A due simulation step queues a capture and sets the camera viewport to
`UPDATE_ONCE`. After Godot finishes rendering the viewports, image readback and
measurement publication are deferred outside the physics callback. The
viewport remains `UPDATE_DISABLED` between captures.

Setting `enabled` to `false` prevents new render requests. On the next sensor
lifecycle callback, pending captures are dropped and the viewport/camera nodes
are released. Reenabling resumes at the next scheduled timestamp without
backfilling the disabled interval.

`rendered_frame_count` counts completed viewport renders.
`dropped_frame_count` counts due frames that could not be rendered or pending
frames discarded during shutdown/disable.

## Headless and platform behavior

Godot's native `--headless` display driver disables rendering. In that mode,
the sensor allocates no viewport, publishes no dummy pixel frames, increments
`dropped_frame_count` for enabled due frames, and does not interfere with
physics or non-visual sensors. A machine without a visible window can only
produce camera frames when it provides a real supported rendering/display
driver, such as a virtual display on Linux.

RGB output depends on the selected renderer, GPU, lighting, materials,
post-processing, and driver. Pixel-identical output across operating systems
or GPUs is not guaranteed. `Texture2D.get_image()` performs a GPU-to-CPU
readback after rendering, so large images or high rates can still add
main-thread latency even though physics callbacks never wait for capture.

## Depth limitation

Approximate depth output is not implemented in Phase 6. The project's
Compatibility renderer does not expose a stable, renderer-neutral metric depth
readback, and `RenderingDevice` access is unavailable in Compatibility and
native headless modes. Physics ray grids are already represented by LiDAR and
would not correctly model visual-only geometry, so they are not labeled as
camera depth.
