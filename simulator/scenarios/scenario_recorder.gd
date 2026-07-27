class_name ScenarioRecorder
extends Node

const RECORDING_SCHEMA_VERSION := 1

var error_message := ""
var record_count := 0

var _file: FileAccess
var _kernel: SimulationKernel
var _output_path := ""
var _robot: RobotBase
var _sensors: Array[SimulationSensor] = []


func configure(
	kernel: SimulationKernel,
	robot: RobotBase,
	sensors: Array[SimulationSensor],
	scenario: Dictionary,
	output_directory: String,
) -> Error:
	close()
	error_message = ""
	record_count = 0
	if not scenario["recording"]["enabled"]:
		return OK
	if not is_instance_valid(kernel) or not is_instance_valid(robot):
		return _fail("recorder dependencies are unavailable")
	if output_directory.begins_with("res://"):
		return _fail("recording output cannot write into project resources")

	var absolute_directory := ProjectSettings.globalize_path(output_directory)
	var directory_result := DirAccess.make_dir_recursive_absolute(absolute_directory)
	if directory_result != OK and directory_result != ERR_ALREADY_EXISTS:
		return _fail(
			"recording output directory could not be created: %s"
			% output_directory
		)

	_output_path = output_directory.path_join(scenario["recording"]["file"])
	_file = FileAccess.open(_output_path, FileAccess.WRITE)
	if _file == null:
		return _fail("recording file could not be opened: %s" % _output_path)

	_kernel = kernel
	_robot = robot
	_sensors.assign(sensors)
	_write_record(
		{
			"recording_schema_version": RECORDING_SCHEMA_VERSION,
			"scenario": scenario,
			"type": "metadata",
		}
	)
	for sensor in _sensors:
		sensor.measurement_published.connect(_on_sensor_measurement)
	_kernel.step_completed.connect(_on_step_completed)
	return OK


func complete() -> Error:
	if _file == null:
		return OK
	_write_record(
		{
			"record_count": record_count,
			"step_count": _kernel.clock.step_count,
			"timestamp": _kernel.clock.simulation_time,
			"type": "complete",
		}
	)
	var result := _file.get_error()
	close()
	return result


func close() -> void:
	if (
		is_instance_valid(_kernel)
		and _kernel.step_completed.is_connected(_on_step_completed)
	):
		_kernel.step_completed.disconnect(_on_step_completed)
	for sensor in _sensors:
		if (
			is_instance_valid(sensor)
			and sensor.measurement_published.is_connected(_on_sensor_measurement)
		):
			sensor.measurement_published.disconnect(_on_sensor_measurement)
	_sensors.clear()
	if _file != null:
		_file.close()
	_file = null
	_kernel = null
	_robot = null


func is_recording() -> bool:
	return _file != null


func get_output_path() -> String:
	if _output_path.is_empty():
		return ""
	return ProjectSettings.globalize_path(_output_path)


func _exit_tree() -> void:
	close()


func _on_step_completed(step_count: int, simulation_time: float) -> void:
	_write_record(
		{
			"robot": ScenarioValueEncoder.encode(_robot.get_robot_state()),
			"step_count": step_count,
			"timestamp": simulation_time,
			"type": "state",
		}
	)


func _on_sensor_measurement(measurement: Dictionary) -> void:
	_write_record(
		{
			"data": ScenarioValueEncoder.encode(measurement["data"]),
			"sensor": measurement["sensor"],
			"sequence": measurement["sequence"],
			"step_count": _kernel.clock.step_count,
			"timestamp": measurement["timestamp"],
			"type": "sensor",
		}
	)


func _write_record(record: Dictionary) -> void:
	if _file == null:
		return
	_file.store_line(JSON.stringify(record, "", true, true))
	_file.flush()
	record_count += 1


func _fail(message: String) -> Error:
	error_message = message
	close()
	return ERR_CANT_CREATE
