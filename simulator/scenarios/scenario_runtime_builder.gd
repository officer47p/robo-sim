class_name ScenarioRuntimeBuilder
extends RefCounted

var error_message := ""
var robot: RobotBase
var sensors: Array[SimulationSensor] = []
var world: Node


func build(configuration: Dictionary, parent: Node) -> Error:
	_reset()
	if not is_instance_valid(parent):
		return _fail("scenario content parent is unavailable")

	var world_scene := load(configuration["world"]["scene"]) as PackedScene
	if world_scene == null:
		return _fail("world scene could not be loaded")
	world = world_scene.instantiate()
	if world == null:
		return _fail("world scene could not be instantiated")
	if _contains_kernel(world):
		world.free()
		world = null
		return _fail("world scenes must not contain a SimulationKernel")
	world.name = "World"
	parent.add_child(world)

	var robot_scene := load(configuration["robot"]["scene"]) as PackedScene
	if robot_scene == null:
		return _fail("robot scene could not be loaded")
	robot = robot_scene.instantiate() as RobotBase
	if robot == null:
		return _fail("robot scene root must extend RobotBase")
	var robot_configuration: Dictionary = configuration["robot"]
	robot.simulator_entity_id = robot_configuration["entity_id"]
	robot.position = _vector3(robot_configuration["translation"])
	robot.rotation_degrees = _vector3(robot_configuration["rotation_degrees"])
	robot.name = "Robot"
	parent.add_child(robot)

	_collect_sensors(robot)
	return _configure_sensors(configuration)


func _collect_sensors(root: Node) -> void:
	var nodes: Array[Node] = []
	_collect_nodes(root, nodes)
	nodes.sort_custom(
		func(first: Node, second: Node) -> bool:
			return String(first.get_path()) < String(second.get_path())
	)
	for node in nodes:
		if node is SimulationSensor:
			sensors.append(node as SimulationSensor)


func _configure_sensors(configuration: Dictionary) -> Error:
	var sensors_by_name := {}
	for sensor in sensors:
		if sensors_by_name.has(sensor.sensor_name):
			return _fail("robot contains duplicate sensor name: %s" % sensor.sensor_name)
		sensors_by_name[sensor.sensor_name] = sensor

	var requested_sensors: Dictionary = configuration["sensors"]
	for sensor_name: Variant in requested_sensors:
		if not sensors_by_name.has(sensor_name):
			return _fail("robot does not contain configured sensor: %s" % sensor_name)

	for index in sensors.size():
		var sensor := sensors[index]
		var sensor_configuration: Dictionary = requested_sensors.get(sensor.sensor_name, {})
		sensor.random_seed = (
			int(configuration["seed"])
			+ index
			+ int(sensor_configuration.get("seed_offset", 0))
		)
		if sensor_configuration.has("enabled"):
			sensor.enabled = sensor_configuration["enabled"]
		if sensor_configuration.has("update_frequency_hz"):
			sensor.update_frequency_hz = sensor_configuration["update_frequency_hz"]
		if sensor_configuration.has("bias"):
			sensor.bias = sensor_configuration["bias"]
		if sensor_configuration.has("noise_standard_deviation"):
			sensor.noise_standard_deviation = sensor_configuration["noise_standard_deviation"]
		if sensor_configuration.has("history_capacity"):
			sensor.history_capacity = sensor_configuration["history_capacity"]
		if sensor is RaycastLidarSensor:
			_apply_lidar_configuration(sensor, sensor_configuration)
		elif sensor is RgbCameraSensor:
			_apply_camera_configuration(sensor, sensor_configuration)
	return OK


func _apply_lidar_configuration(
	sensor: RaycastLidarSensor,
	configuration: Dictionary,
) -> void:
	if configuration.has("field_of_view_degrees"):
		sensor.field_of_view_degrees = configuration["field_of_view_degrees"]
	if configuration.has("angular_resolution_degrees"):
		sensor.angular_resolution_degrees = configuration["angular_resolution_degrees"]
	if configuration.has("minimum_range"):
		sensor.minimum_range = configuration["minimum_range"]
	if configuration.has("maximum_range"):
		sensor.maximum_range = configuration["maximum_range"]
	if configuration.has("collision_mask"):
		sensor.collision_mask = configuration["collision_mask"]
	if configuration.has("visualization_enabled"):
		sensor.visualization_enabled = configuration["visualization_enabled"]


func _apply_camera_configuration(
	sensor: RgbCameraSensor,
	configuration: Dictionary,
) -> void:
	if configuration.has("resolution"):
		var resolution: Array = configuration["resolution"]
		sensor.resolution = Vector2i(resolution[0], resolution[1])
	if configuration.has("field_of_view_degrees"):
		sensor.field_of_view_degrees = configuration["field_of_view_degrees"]
	if configuration.has("near_clip"):
		sensor.near_clip = configuration["near_clip"]
	if configuration.has("far_clip"):
		sensor.far_clip = configuration["far_clip"]
	if configuration.has("cull_mask"):
		sensor.cull_mask = configuration["cull_mask"]


func _contains_kernel(root: Node) -> bool:
	if root is SimulationKernel:
		return true
	for child in root.get_children():
		if _contains_kernel(child):
			return true
	return false


func _collect_nodes(root: Node, destination: Array[Node]) -> void:
	destination.append(root)
	for child in root.get_children():
		_collect_nodes(child, destination)


func _vector3(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _fail(message: String) -> Error:
	error_message = message
	return ERR_CANT_CREATE


func _reset() -> void:
	error_message = ""
	robot = null
	sensors.clear()
	world = null
