class_name RaycastLidarSensor
extends SimulationSensor

const ANGLE_EPSILON := 0.00001
const MAX_RAY_COUNT := 4096

@export_range(0.001, 360.0, 0.001) var angular_resolution_degrees := 1.0
@export_flags_3d_physics var collision_mask := 1
@export_range(0.001, 360.0, 0.001) var field_of_view_degrees := 270.0
@export var maximum_range := 30.0
@export var minimum_range := 0.05
@export var sensor_offset := Vector3.ZERO
@export var target_path: NodePath
@export var visualization_color := Color(0.1, 0.9, 0.35, 0.7)
@export var visualization_enabled := false

var _target: Node3D
var _visualization_instance: MeshInstance3D
var _visualization_material: StandardMaterial3D
var _visualization_mesh: ImmediateMesh


func configure_lidar(
	field_of_view: float,
	angular_resolution: float,
	minimum_distance: float,
	maximum_distance: float,
	mask: int,
) -> Error:
	if not _is_lidar_configuration_valid(
		field_of_view,
		angular_resolution,
		minimum_distance,
		maximum_distance,
		mask,
	):
		return ERR_INVALID_PARAMETER

	field_of_view_degrees = field_of_view
	angular_resolution_degrees = angular_resolution
	minimum_range = minimum_distance
	maximum_range = maximum_distance
	collision_mask = mask
	return OK


func set_target(value: Node3D) -> void:
	_target = value


func is_visualization_active() -> bool:
	return (
		is_instance_valid(_visualization_instance)
		and not _visualization_instance.is_queued_for_deletion()
	)


func get_ray_count() -> int:
	if not _has_integral_increment_count(field_of_view_degrees, angular_resolution_degrees):
		return 0

	var increment_count := roundi(field_of_view_degrees / angular_resolution_degrees)
	if is_equal_approx(field_of_view_degrees, 360.0):
		return increment_count
	return increment_count + 1


func get_scan_angles() -> PackedFloat32Array:
	var angles := PackedFloat32Array()
	var ray_count := get_ray_count()
	if ray_count == 0:
		return angles

	var first_angle := -deg_to_rad(field_of_view_degrees) * 0.5
	var increment := deg_to_rad(angular_resolution_degrees)
	angles.resize(ray_count)
	for index in ray_count:
		angles[index] = first_angle + increment * index
	return angles


func get_local_ray_direction(index: int) -> Vector3:
	var angles := get_scan_angles()
	if index < 0 or index >= angles.size():
		return Vector3.ZERO
	return Vector3.FORWARD.rotated(Vector3.UP, angles[index]).normalized()


func _capture_sensor_data(_timestamp: float, _context: Dictionary) -> Dictionary:
	var angles := get_scan_angles()
	var ranges := PackedFloat32Array()
	var hit_flags := PackedByteArray()
	var hit_points := PackedVector3Array()
	ranges.resize(angles.size())
	hit_flags.resize(angles.size())
	hit_points.resize(angles.size())

	var origin := Vector3.ZERO
	var can_query := is_instance_valid(_target) and _target.is_inside_tree()
	var space_state: PhysicsDirectSpaceState3D
	var excluded_rids: Array[RID] = []
	if can_query:
		origin = _target.to_global(sensor_offset)
		space_state = _target.get_world_3d().direct_space_state
		if _target is CollisionObject3D:
			excluded_rids.append((_target as CollisionObject3D).get_rid())

	for index in angles.size():
		var direction := Vector3.FORWARD.rotated(Vector3.UP, angles[index]).normalized()
		if can_query:
			direction = (_target.global_transform.basis * direction).normalized()
		var endpoint := origin + direction * maximum_range
		var measured_range := maximum_range
		var did_hit := false
		if can_query:
			var query := PhysicsRayQueryParameters3D.create(
				origin + direction * minimum_range,
				endpoint,
				collision_mask,
				excluded_rids,
			)
			var result := space_state.intersect_ray(query)
			if not result.is_empty():
				did_hit = true
				endpoint = result["position"]
				measured_range = clampf(
					apply_scalar_noise(origin.distance_to(endpoint)),
					minimum_range,
					maximum_range,
				)
		ranges[index] = measured_range
		hit_flags[index] = 1 if did_hit else 0
		hit_points[index] = endpoint

	var angle_increment := deg_to_rad(angular_resolution_degrees)
	var angle_min := angles[0] if not angles.is_empty() else 0.0
	var angle_max := angles[-1] if not angles.is_empty() else 0.0
	var scan_data := {
		"angle_increment": angle_increment,
		"angle_max": angle_max,
		"angle_min": angle_min,
		"collision_mask": collision_mask,
		"hit_flags": hit_flags,
		"hit_points": hit_points,
		"maximum_range": maximum_range,
		"minimum_range": minimum_range,
		"origin": origin,
		"ranges": ranges,
		"ray_count": angles.size(),
		"valid": can_query,
	}
	_update_visualization(origin, hit_points)
	return scan_data


func _on_sensor_initialize(_context: Dictionary) -> void:
	_remove_visualization()
	if not is_instance_valid(_target) and not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node3D


func simulation_shutdown(_context: Dictionary) -> void:
	_remove_visualization()


func _exit_tree() -> void:
	_remove_visualization()


func _validate_configuration() -> bool:
	return (
		super._validate_configuration()
		and _is_lidar_configuration_valid(
			field_of_view_degrees,
			angular_resolution_degrees,
			minimum_range,
			maximum_range,
			collision_mask,
		)
	)


func _is_lidar_configuration_valid(
	field_of_view: float,
	angular_resolution: float,
	minimum_distance: float,
	maximum_distance: float,
	mask: int,
) -> bool:
	if (
		field_of_view <= 0.0
		or field_of_view > 360.0
		or angular_resolution <= 0.0
		or minimum_distance < 0.0
		or maximum_distance <= minimum_distance
		or mask <= 0
		or is_nan(field_of_view)
		or is_inf(field_of_view)
		or is_nan(angular_resolution)
		or is_inf(angular_resolution)
		or is_nan(minimum_distance)
		or is_inf(minimum_distance)
		or is_nan(maximum_distance)
		or is_inf(maximum_distance)
		or not _has_integral_increment_count(field_of_view, angular_resolution)
	):
		return false

	var increment_count := roundi(field_of_view / angular_resolution)
	var ray_count := increment_count if is_equal_approx(field_of_view, 360.0) else increment_count + 1
	return ray_count > 0 and ray_count <= MAX_RAY_COUNT


func _has_integral_increment_count(field_of_view: float, angular_resolution: float) -> bool:
	if angular_resolution <= 0.0 or is_nan(angular_resolution) or is_inf(angular_resolution):
		return false
	var increment_count := field_of_view / angular_resolution
	return absf(increment_count - roundf(increment_count)) <= ANGLE_EPSILON


func _update_visualization(origin: Vector3, endpoints: PackedVector3Array) -> void:
	if not visualization_enabled or DisplayServer.get_name() == "headless":
		_remove_visualization()
		return
	if not is_instance_valid(_target) or not _target.is_inside_tree():
		_remove_visualization()
		return

	_ensure_visualization()
	_visualization_material.albedo_color = visualization_color
	_visualization_mesh.clear_surfaces()
	_visualization_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _visualization_material)
	for endpoint in endpoints:
		_visualization_mesh.surface_add_vertex(origin)
		_visualization_mesh.surface_add_vertex(endpoint)
	_visualization_mesh.surface_end()


func _ensure_visualization() -> void:
	if is_visualization_active():
		return

	_visualization_mesh = ImmediateMesh.new()
	_visualization_material = StandardMaterial3D.new()
	_visualization_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_visualization_material.no_depth_test = true
	_visualization_instance = MeshInstance3D.new()
	_visualization_instance.name = "%sVisualization" % sensor_name.to_pascal_case()
	_visualization_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visualization_instance.mesh = _visualization_mesh
	_target.add_child(_visualization_instance)
	_visualization_instance.top_level = true
	_visualization_instance.global_transform = Transform3D.IDENTITY


func _remove_visualization() -> void:
	if is_instance_valid(_visualization_instance):
		_visualization_instance.queue_free()
	_visualization_instance = null
	_visualization_material = null
	_visualization_mesh = null
