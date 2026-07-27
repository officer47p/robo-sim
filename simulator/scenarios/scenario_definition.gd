class_name ScenarioDefinition
extends RefCounted

const SCHEMA_VERSION := 1
const MAX_DURATION_SECONDS := 86400.0
const MAX_STEP_COUNT := 100000000
const SUPPORTED_SENSORS: Array[String] = [
	"contact",
	"ground_truth_pose",
	"imu",
	"joint_state",
	"lidar",
	"rgb_camera",
	"wheel_encoder",
]
const TOP_LEVEL_FIELDS: Array[String] = [
	"duration",
	"name",
	"physics",
	"recording",
	"robot",
	"schema_version",
	"seed",
	"sensors",
	"world",
]
const WORLD_FIELDS: Array[String] = ["scene"]
const ROBOT_FIELDS: Array[String] = [
	"entity_id",
	"rotation_degrees",
	"scene",
	"translation",
]
const PHYSICS_FIELDS: Array[String] = ["fixed_delta"]
const RECORDING_FIELDS: Array[String] = ["enabled", "file"]
const COMMON_SENSOR_FIELDS: Array[String] = [
	"bias",
	"enabled",
	"history_capacity",
	"noise_standard_deviation",
	"seed_offset",
	"update_frequency_hz",
]
const LIDAR_FIELDS: Array[String] = [
	"angular_resolution_degrees",
	"collision_mask",
	"field_of_view_degrees",
	"maximum_range",
	"minimum_range",
	"visualization_enabled",
]
const CAMERA_FIELDS: Array[String] = [
	"cull_mask",
	"far_clip",
	"field_of_view_degrees",
	"near_clip",
	"resolution",
]

var configuration: Dictionary = {}
var error_message := ""


func load_file(path: String) -> Error:
	_reset()
	if not path.begins_with("res://") or path.get_extension().to_lower() != "json":
		return _fail("scenario path must be a project-local .json file")
	if not FileAccess.file_exists(path):
		return _fail("scenario file does not exist: %s" % path)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _fail("scenario file could not be opened: %s" % path)
	return parse_json(file.get_as_text())


func parse_json(text: String) -> Error:
	_reset()
	var parser := JSON.new()
	var parse_result := parser.parse(text)
	if parse_result != OK:
		return _fail(
			"invalid JSON at line %d: %s"
			% [parser.get_error_line(), parser.get_error_message()]
		)
	if typeof(parser.data) != TYPE_DICTIONARY:
		return _fail("scenario root must be an object")
	return parse_dictionary(parser.data)


func parse_dictionary(value: Dictionary) -> Error:
	_reset()
	var result := _validate_unknown_fields(value, TOP_LEVEL_FIELDS, "scenario")
	if result != OK:
		return result
	for required_field in [
		"schema_version",
		"name",
		"seed",
		"world",
		"robot",
		"physics",
		"duration",
	]:
		if not value.has(required_field):
			return _fail("scenario.%s is required" % required_field)

	if not _is_integral_number(value["schema_version"]):
		return _fail("scenario.schema_version must be an integer")
	if int(value["schema_version"]) != SCHEMA_VERSION:
		return _fail("unsupported scenario schema_version: %s" % value["schema_version"])

	var name_result := _validate_name(value["name"])
	if name_result != OK:
		return name_result
	if not _is_integral_number(value["seed"]):
		return _fail("scenario.seed must be an integer")
	if not _is_finite_number(value["duration"]):
		return _fail("scenario.duration must be a finite number")
	var duration := float(value["duration"])
	if duration <= 0.0 or duration > MAX_DURATION_SECONDS:
		return _fail("scenario.duration must be greater than zero and at most 86400 seconds")

	var world_result := _validate_world(value["world"])
	if world_result != OK:
		return world_result
	var robot_result := _validate_robot(value["robot"])
	if robot_result != OK:
		return robot_result
	var physics_result := _validate_physics(value["physics"], duration)
	if physics_result != OK:
		return physics_result
	var sensors_result := _validate_sensors(value.get("sensors", {}))
	if sensors_result != OK:
		return sensors_result
	var recording_result := _validate_recording(value.get("recording", {}), String(value["name"]))
	if recording_result != OK:
		return recording_result

	configuration = _normalize(value)
	return OK


func step_count() -> int:
	if configuration.is_empty():
		return 0
	return roundi(
		float(configuration["duration"])
		/ float(configuration["physics"]["fixed_delta"])
	)


func to_dictionary() -> Dictionary:
	return configuration.duplicate(true)


func _validate_name(value: Variant) -> Error:
	if typeof(value) != TYPE_STRING or String(value).is_empty():
		return _fail("scenario.name must be a non-empty string")
	var name := String(value)
	if name.length() > 128:
		return _fail("scenario.name must be at most 128 characters")
	var pattern := RegEx.new()
	pattern.compile("^[A-Za-z0-9][A-Za-z0-9._-]*$")
	if pattern.search(name) == null:
		return _fail("scenario.name may contain only letters, numbers, dot, underscore, and dash")
	return OK


func _validate_world(value: Variant) -> Error:
	if typeof(value) != TYPE_DICTIONARY:
		return _fail("scenario.world must be an object")
	var world := value as Dictionary
	var result := _validate_unknown_fields(world, WORLD_FIELDS, "scenario.world")
	if result != OK:
		return result
	if not world.has("scene"):
		return _fail("scenario.world.scene is required")
	return _validate_scene_path(world["scene"], "scenario.world.scene")


func _validate_robot(value: Variant) -> Error:
	if typeof(value) != TYPE_DICTIONARY:
		return _fail("scenario.robot must be an object")
	var robot := value as Dictionary
	var result := _validate_unknown_fields(robot, ROBOT_FIELDS, "scenario.robot")
	if result != OK:
		return result
	for field in ["scene", "entity_id", "translation", "rotation_degrees"]:
		if not robot.has(field):
			return _fail("scenario.robot.%s is required" % field)
	result = _validate_scene_path(robot["scene"], "scenario.robot.scene")
	if result != OK:
		return result
	if typeof(robot["entity_id"]) != TYPE_STRING or String(robot["entity_id"]).is_empty():
		return _fail("scenario.robot.entity_id must be a non-empty string")
	result = _validate_number_array(robot["translation"], 3, "scenario.robot.translation")
	if result != OK:
		return result
	return _validate_number_array(
		robot["rotation_degrees"],
		3,
		"scenario.robot.rotation_degrees",
	)


func _validate_physics(value: Variant, duration: float) -> Error:
	if typeof(value) != TYPE_DICTIONARY:
		return _fail("scenario.physics must be an object")
	var physics := value as Dictionary
	var result := _validate_unknown_fields(physics, PHYSICS_FIELDS, "scenario.physics")
	if result != OK:
		return result
	if not physics.has("fixed_delta") or not _is_finite_number(physics["fixed_delta"]):
		return _fail("scenario.physics.fixed_delta must be a finite number")
	var fixed_delta := float(physics["fixed_delta"])
	if fixed_delta <= 0.0:
		return _fail("scenario.physics.fixed_delta must be positive")
	var tick_rate := 1.0 / fixed_delta
	if (
		roundi(tick_rate) < 1
		or roundi(tick_rate) > 1000
		or not is_equal_approx(tick_rate, float(roundi(tick_rate)))
	):
		return _fail(
			"scenario.physics.fixed_delta must be the reciprocal of a whole tick rate from 1 to 1000"
		)
	var requested_steps := duration / fixed_delta
	if (
		not is_equal_approx(requested_steps, float(roundi(requested_steps)))
		or roundi(requested_steps) < 1
		or roundi(requested_steps) > MAX_STEP_COUNT
	):
		return _fail("scenario.duration must contain an exact supported number of fixed steps")
	return OK


func _validate_sensors(value: Variant) -> Error:
	if typeof(value) != TYPE_DICTIONARY:
		return _fail("scenario.sensors must be an object")
	for sensor_name: Variant in value:
		if typeof(sensor_name) != TYPE_STRING or sensor_name not in SUPPORTED_SENSORS:
			return _fail("scenario.sensors contains unsupported sensor: %s" % sensor_name)
		var sensor_value: Variant = value[sensor_name]
		if typeof(sensor_value) != TYPE_DICTIONARY:
			return _fail("scenario.sensors.%s must be an object" % sensor_name)
		var allowed_fields := COMMON_SENSOR_FIELDS.duplicate()
		if sensor_name == "lidar":
			allowed_fields.append_array(LIDAR_FIELDS)
		elif sensor_name == "rgb_camera":
			allowed_fields.append_array(CAMERA_FIELDS)
		var result := _validate_unknown_fields(
			sensor_value,
			allowed_fields,
			"scenario.sensors.%s" % sensor_name,
		)
		if result != OK:
			return result
		result = _validate_common_sensor(sensor_name, sensor_value)
		if result != OK:
			return result
		if sensor_name == "lidar":
			result = _validate_lidar(sensor_value)
		elif sensor_name == "rgb_camera":
			result = _validate_camera(sensor_value)
		if result != OK:
			return result
	return OK


func _validate_common_sensor(sensor_name: String, value: Dictionary) -> Error:
	var path := "scenario.sensors.%s" % sensor_name
	for boolean_field in ["enabled"]:
		if value.has(boolean_field) and typeof(value[boolean_field]) != TYPE_BOOL:
			return _fail("%s.%s must be a boolean" % [path, boolean_field])
	for number_field in ["bias", "noise_standard_deviation", "update_frequency_hz"]:
		if value.has(number_field) and not _is_finite_number(value[number_field]):
			return _fail("%s.%s must be a finite number" % [path, number_field])
	if value.has("update_frequency_hz") and float(value["update_frequency_hz"]) <= 0.0:
		return _fail("%s.update_frequency_hz must be positive" % path)
	if (
		value.has("noise_standard_deviation")
		and float(value["noise_standard_deviation"]) < 0.0
	):
		return _fail("%s.noise_standard_deviation cannot be negative" % path)
	for integer_field in ["history_capacity", "seed_offset"]:
		if value.has(integer_field) and not _is_integral_number(value[integer_field]):
			return _fail("%s.%s must be an integer" % [path, integer_field])
	if (
		value.has("history_capacity")
		and (
			int(value["history_capacity"]) < 0
			or int(value["history_capacity"]) > 4096
		)
	):
		return _fail("%s.history_capacity must be from 0 through 4096" % path)
	return OK


func _validate_lidar(value: Dictionary) -> Error:
	var path := "scenario.sensors.lidar"
	for number_field in [
		"angular_resolution_degrees",
		"field_of_view_degrees",
		"maximum_range",
		"minimum_range",
	]:
		if value.has(number_field) and not _is_finite_number(value[number_field]):
			return _fail("%s.%s must be a finite number" % [path, number_field])
	if (
		value.has("collision_mask")
		and (
			not _is_integral_number(value["collision_mask"])
			or int(value["collision_mask"]) <= 0
		)
	):
		return _fail("%s.collision_mask must be a positive integer" % path)
	if (
		value.has("visualization_enabled")
		and typeof(value["visualization_enabled"]) != TYPE_BOOL
	):
		return _fail("%s.visualization_enabled must be a boolean" % path)

	var field_of_view := float(value.get("field_of_view_degrees", 270.0))
	var resolution := float(value.get("angular_resolution_degrees", 1.0))
	var minimum_range := float(value.get("minimum_range", 0.05))
	var maximum_range := float(value.get("maximum_range", 30.0))
	if field_of_view <= 0.0 or field_of_view > 360.0:
		return _fail("%s.field_of_view_degrees must be in (0, 360]" % path)
	if resolution <= 0.0:
		return _fail("%s.angular_resolution_degrees must be positive" % path)
	var increments := field_of_view / resolution
	if not is_equal_approx(increments, float(roundi(increments))):
		return _fail("%s field of view must contain an integral number of increments" % path)
	var ray_count := roundi(increments) if is_equal_approx(field_of_view, 360.0) else roundi(increments) + 1
	if ray_count < 1 or ray_count > RaycastLidarSensor.MAX_RAY_COUNT:
		return _fail("%s configuration exceeds the supported ray count" % path)
	if minimum_range < 0.0 or maximum_range <= minimum_range:
		return _fail("%s range bounds are invalid" % path)
	return OK


func _validate_camera(value: Dictionary) -> Error:
	var path := "scenario.sensors.rgb_camera"
	if value.has("resolution"):
		var result := _validate_integer_array(value["resolution"], 2, "%s.resolution" % path)
		if result != OK:
			return result
		var resolution := value["resolution"] as Array
		for dimension: Variant in resolution:
			if int(dimension) < 2 or int(dimension) > 4096:
				return _fail("%s.resolution dimensions must be from 2 through 4096" % path)
	for number_field in ["field_of_view_degrees", "near_clip", "far_clip"]:
		if value.has(number_field) and not _is_finite_number(value[number_field]):
			return _fail("%s.%s must be a finite number" % [path, number_field])
	var field_of_view := float(value.get("field_of_view_degrees", 75.0))
	var near_clip := float(value.get("near_clip", 0.05))
	var far_clip := float(value.get("far_clip", 100.0))
	if field_of_view <= 0.0 or field_of_view >= 180.0:
		return _fail("%s.field_of_view_degrees must be in (0, 180)" % path)
	if near_clip <= 0.0 or far_clip <= near_clip:
		return _fail("%s clip bounds are invalid" % path)
	if (
		value.has("cull_mask")
		and (
			not _is_integral_number(value["cull_mask"])
			or int(value["cull_mask"]) <= 0
		)
	):
		return _fail("%s.cull_mask must be a positive integer" % path)
	return OK


func _validate_recording(value: Variant, scenario_name: String) -> Error:
	if typeof(value) != TYPE_DICTIONARY:
		return _fail("scenario.recording must be an object")
	var recording := value as Dictionary
	var result := _validate_unknown_fields(recording, RECORDING_FIELDS, "scenario.recording")
	if result != OK:
		return result
	if recording.has("enabled") and typeof(recording["enabled"]) != TYPE_BOOL:
		return _fail("scenario.recording.enabled must be a boolean")
	var is_enabled := bool(recording.get("enabled", false))
	var file_name: Variant = recording.get("file", "%s.jsonl" % scenario_name)
	if typeof(file_name) != TYPE_STRING:
		return _fail("scenario.recording.file must be a string")
	if (
		is_enabled
		and (
			String(file_name).get_file() != String(file_name)
			or String(file_name).get_extension().to_lower() != "jsonl"
		)
	):
		return _fail("scenario.recording.file must be a .jsonl base name")
	return OK


func _validate_scene_path(value: Variant, path: String) -> Error:
	if typeof(value) != TYPE_STRING:
		return _fail("%s must be a project-local scene path" % path)
	var scene_path := String(value)
	if (
		not scene_path.begins_with("res://")
		or scene_path.get_extension().to_lower() not in ["tscn", "scn"]
	):
		return _fail("%s must be a project-local .tscn or .scn path" % path)
	if not ResourceLoader.exists(scene_path, "PackedScene"):
		return _fail("%s does not exist or is not a PackedScene: %s" % [path, scene_path])
	return OK


func _validate_number_array(value: Variant, size: int, path: String) -> Error:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != size:
		return _fail("%s must be an array of %d numbers" % [path, size])
	for element: Variant in value:
		if not _is_finite_number(element):
			return _fail("%s must contain only finite numbers" % path)
	return OK


func _validate_integer_array(value: Variant, size: int, path: String) -> Error:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != size:
		return _fail("%s must be an array of %d integers" % [path, size])
	for element: Variant in value:
		if not _is_integral_number(element):
			return _fail("%s must contain only integers" % path)
	return OK


func _validate_unknown_fields(
	value: Dictionary,
	allowed_fields: Array[String],
	path: String,
) -> Error:
	for field: Variant in value:
		if typeof(field) != TYPE_STRING or field not in allowed_fields:
			return _fail("%s contains unknown field: %s" % [path, field])
	return OK


func _normalize(value: Dictionary) -> Dictionary:
	var robot: Dictionary = value["robot"]
	var recording: Dictionary = value.get("recording", {})
	var normalized_sensors := {}
	var sensor_dictionary: Dictionary = value.get("sensors", {})
	var sensor_names: Array[String] = []
	for sensor_name: Variant in sensor_dictionary:
		sensor_names.append(String(sensor_name))
	sensor_names.sort()
	for sensor_name in sensor_names:
		normalized_sensors[sensor_name] = _normalize_numbers(sensor_dictionary[sensor_name])
	return {
		"duration": float(value["duration"]),
		"name": String(value["name"]),
		"physics": {
			"fixed_delta": float(value["physics"]["fixed_delta"]),
		},
		"recording": {
			"enabled": bool(recording.get("enabled", false)),
			"file": String(recording.get("file", "%s.jsonl" % value["name"])),
		},
		"robot": {
			"entity_id": String(robot["entity_id"]),
			"rotation_degrees": _float_array(robot["rotation_degrees"]),
			"scene": String(robot["scene"]),
			"translation": _float_array(robot["translation"]),
		},
		"schema_version": SCHEMA_VERSION,
		"seed": int(value["seed"]),
		"sensors": normalized_sensors,
		"world": {
			"scene": String(value["world"]["scene"]),
		},
	}


func _normalize_numbers(value: Dictionary) -> Dictionary:
	var normalized := {}
	var fields: Array[String] = []
	for field: Variant in value:
		fields.append(String(field))
	fields.sort()
	for field in fields:
		var field_value: Variant = value[field]
		if field in ["history_capacity", "seed_offset", "collision_mask", "cull_mask"]:
			normalized[field] = int(field_value)
		elif field == "resolution":
			normalized[field] = [int(field_value[0]), int(field_value[1])]
		elif typeof(field_value) in [TYPE_INT, TYPE_FLOAT]:
			normalized[field] = float(field_value)
		else:
			normalized[field] = field_value
	return normalized


func _float_array(value: Array) -> Array[float]:
	var result: Array[float] = []
	for element: Variant in value:
		result.append(float(element))
	return result


func _is_integral_number(value: Variant) -> bool:
	return (
		_is_finite_number(value)
		and is_equal_approx(float(value), float(roundi(float(value))))
	)


func _is_finite_number(value: Variant) -> bool:
	return (
		typeof(value) in [TYPE_INT, TYPE_FLOAT]
		and not is_nan(float(value))
		and not is_inf(float(value))
	)


func _fail(message: String) -> Error:
	error_message = message
	configuration.clear()
	return ERR_INVALID_DATA


func _reset() -> void:
	error_message = ""
	configuration.clear()
