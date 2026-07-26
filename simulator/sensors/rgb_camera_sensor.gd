class_name RgbCameraSensor
extends SimulationSensor

const MAX_CAMERA_DIMENSION := 4096
const MIN_CAMERA_DIMENSION := 2

@export_flags_3d_render var cull_mask := 1048575
@export_range(0.001, 179.999, 0.001) var field_of_view_degrees := 75.0
@export var far_clip := 100.0
@export var mount_transform := Transform3D.IDENTITY
@export var near_clip := 0.05
@export var resolution := Vector2i(320, 240)
@export var target_path: NodePath

var dropped_frame_count := 0
var rendered_frame_count := 0

var _camera: Camera3D
var _capture_transform := Transform3D.IDENTITY
var _current_frame_id := -1
var _current_image: Image
var _initialized := false
var _pending_capture_timestamps: Array[float] = []
var _readback_scheduled := false
var _render_request_pending := false
var _target: Node3D
var _viewport: SubViewport


func configure_camera(
	requested_resolution: Vector2i,
	field_of_view: float,
	near_distance: float,
	far_distance: float,
	render_cull_mask: int,
) -> Error:
	if not _is_camera_configuration_valid(
		requested_resolution,
		field_of_view,
		near_distance,
		far_distance,
		render_cull_mask,
	):
		return ERR_INVALID_PARAMETER

	resolution = requested_resolution
	field_of_view_degrees = field_of_view
	near_clip = near_distance
	far_clip = far_distance
	cull_mask = render_cull_mask
	if has_render_resources():
		_apply_camera_configuration()
	return OK


func set_target(value: Node3D) -> void:
	_target = value
	_update_viewport_world()


func is_rendering_available() -> bool:
	return _can_render()


func has_render_resources() -> bool:
	return is_instance_valid(_viewport) and is_instance_valid(_camera)


func get_pending_capture_count() -> int:
	return _pending_capture_timestamps.size()


func get_viewport_texture() -> Texture2D:
	if not has_render_resources():
		return null
	return _viewport.get_texture()


func simulation_after_step(context: Dictionary) -> void:
	if not _configuration_valid:
		return

	var clock: SimulationClock = context["clock"]
	while _scheduled_sample_time() <= clock.simulation_time + SCHEDULE_EPSILON:
		var timestamp := _scheduled_sample_time()
		if enabled:
			if _can_render():
				_ensure_render_resources()
				_queue_capture(timestamp)
			else:
				dropped_frame_count += 1
		_next_sample_index += 1

	if not enabled:
		_discard_pending_captures()
		_destroy_render_resources()


func simulation_shutdown(_context: Dictionary) -> void:
	_initialized = false
	_discard_pending_captures()
	_destroy_render_resources()


func _exit_tree() -> void:
	_initialized = false
	_discard_pending_captures()
	_destroy_render_resources()


func _capture_sensor_data(_timestamp: float, _context: Dictionary) -> Dictionary:
	if not is_instance_valid(_current_image):
		return {
			"available": false,
			"resolution": resolution,
		}

	return {
		"available": true,
		"camera_transform": _capture_transform,
		"cull_mask": cull_mask,
		"far_clip": far_clip,
		"field_of_view_degrees": field_of_view_degrees,
		"format": _current_image.get_format(),
		"frame_id": _current_frame_id,
		"height": _current_image.get_height(),
		"image": _current_image,
		"near_clip": near_clip,
		"projection": "perspective",
		"resolution": _current_image.get_size(),
		"width": _current_image.get_width(),
	}


func _on_sensor_initialize(_context: Dictionary) -> void:
	_initialized = true
	dropped_frame_count = 0
	rendered_frame_count = 0
	_current_frame_id = -1
	_current_image = null
	_discard_pending_captures(false)
	if not is_instance_valid(_target) and not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D
	if enabled and _can_render():
		_ensure_render_resources()


func _validate_configuration() -> bool:
	return (
		super._validate_configuration()
		and _is_camera_configuration_valid(
			resolution,
			field_of_view_degrees,
			near_clip,
			far_clip,
			cull_mask,
		)
	)


func _is_camera_configuration_valid(
	requested_resolution: Vector2i,
	field_of_view: float,
	near_distance: float,
	far_distance: float,
	render_cull_mask: int,
) -> bool:
	return (
		requested_resolution.x >= MIN_CAMERA_DIMENSION
		and requested_resolution.y >= MIN_CAMERA_DIMENSION
		and requested_resolution.x <= MAX_CAMERA_DIMENSION
		and requested_resolution.y <= MAX_CAMERA_DIMENSION
		and field_of_view > 0.0
		and field_of_view < 180.0
		and near_distance > 0.0
		and far_distance > near_distance
		and render_cull_mask > 0
		and not is_nan(field_of_view)
		and not is_inf(field_of_view)
		and not is_nan(near_distance)
		and not is_inf(near_distance)
		and not is_nan(far_distance)
		and not is_inf(far_distance)
	)


func _can_render() -> bool:
	return DisplayServer.get_name() != "headless"


func _ensure_render_resources() -> void:
	if has_render_resources():
		_apply_camera_configuration()
		_update_viewport_world()
		return
	if not _initialized or not is_inside_tree() or not _can_render():
		return

	_viewport = SubViewport.new()
	_viewport.name = "%sViewport" % sensor_name.to_pascal_case()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.size = resolution
	add_child(_viewport)

	_camera = Camera3D.new()
	_camera.name = "%sCamera" % sensor_name.to_pascal_case()
	_viewport.add_child(_camera)
	_camera.current = true
	_apply_camera_configuration()
	_update_viewport_world()

	if not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		RenderingServer.frame_post_draw.connect(_on_frame_post_draw)


func _apply_camera_configuration() -> void:
	if is_instance_valid(_viewport):
		_viewport.size = resolution
	if is_instance_valid(_camera):
		_camera.cull_mask = cull_mask
		_camera.set_perspective(field_of_view_degrees, near_clip, far_clip)


func _update_viewport_world() -> void:
	if (
		is_instance_valid(_viewport)
		and is_instance_valid(_target)
		and _target.is_inside_tree()
	):
		_viewport.world_3d = _target.get_world_3d()


func _queue_capture(timestamp: float) -> void:
	_pending_capture_timestamps.append(timestamp)
	if _render_request_pending:
		return

	_render_request_pending = true
	_sync_camera_transform()
	_request_render()


func _sync_camera_transform() -> void:
	if (
		is_instance_valid(_camera)
		and is_instance_valid(_target)
		and _target.is_inside_tree()
	):
		_capture_transform = _target.global_transform * mount_transform
		_camera.global_transform = _capture_transform
	else:
		_capture_transform = mount_transform
		if is_instance_valid(_camera):
			_camera.global_transform = _capture_transform


func _request_render() -> void:
	if not has_render_resources():
		_discard_pending_captures()
		return
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _on_frame_post_draw() -> void:
	if (
		not _render_request_pending
		or _readback_scheduled
		or not has_render_resources()
	):
		return

	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_readback_scheduled = true
	call_deferred("_readback_and_deliver")


func _readback_and_deliver() -> void:
	if not _initialized or not enabled or not has_render_resources():
		_discard_pending_captures()
		return

	var texture := _viewport.get_texture()
	if texture == null:
		_discard_pending_captures()
		return
	_complete_rendered_frame(texture.get_image())


func _complete_rendered_frame(image: Image) -> void:
	_readback_scheduled = false
	_render_request_pending = false
	if _pending_capture_timestamps.is_empty():
		return
	if not is_instance_valid(image) or image.is_empty():
		_discard_pending_captures()
		return

	var timestamps := _pending_capture_timestamps.duplicate()
	_pending_capture_timestamps.clear()
	_current_image = image.duplicate() as Image
	_current_frame_id = rendered_frame_count
	rendered_frame_count += 1
	for timestamp: float in timestamps:
		_publish_measurement(timestamp, {})
	_current_image = null


func _discard_pending_captures(count_as_dropped := true) -> void:
	if count_as_dropped:
		dropped_frame_count += _pending_capture_timestamps.size()
	_pending_capture_timestamps.clear()
	_readback_scheduled = false
	_render_request_pending = false
	if is_instance_valid(_viewport):
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _destroy_render_resources() -> void:
	if RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		RenderingServer.frame_post_draw.disconnect(_on_frame_post_draw)

	var viewport_to_free := _viewport
	_viewport = null
	_camera = null
	if is_instance_valid(viewport_to_free):
		viewport_to_free.queue_free()
