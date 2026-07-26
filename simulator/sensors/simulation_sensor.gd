class_name SimulationSensor
extends Node

signal measurement_published(measurement: Dictionary)

const SCHEDULE_EPSILON := 0.000000001

@export var bias := 0.0
@export var enabled := true
@export_range(0, 4096, 1) var history_capacity := 1
@export var noise_standard_deviation := 0.0
@export var random_seed := 1
@export var sensor_name := "sensor"
@export var update_frequency_hz := 10.0

var last_measurement: Dictionary = {}
var measurement_count := 0
var measurement_history: Array[Dictionary] = []

var _configuration_valid := true
var _next_sample_index := 1
var _random := RandomNumberGenerator.new()


func _enter_tree() -> void:
	add_to_group(SimulationKernel.PARTICIPANT_GROUP)


func configure(
	frequency_hz: float,
	constant_bias: float,
	noise_deviation: float,
	seed_value: int,
) -> Error:
	if (
		frequency_hz <= 0.0
		or noise_deviation < 0.0
		or is_nan(frequency_hz)
		or is_inf(frequency_hz)
		or is_nan(constant_bias)
		or is_inf(constant_bias)
		or is_nan(noise_deviation)
		or is_inf(noise_deviation)
	):
		return ERR_INVALID_PARAMETER

	update_frequency_hz = frequency_hz
	bias = constant_bias
	noise_standard_deviation = noise_deviation
	random_seed = seed_value
	_configuration_valid = true
	return OK


func simulation_initialize(context: Dictionary) -> void:
	_configuration_valid = _validate_configuration()
	_reset_sensor_state()
	_on_sensor_initialize(context)


func simulation_after_step(context: Dictionary) -> void:
	if not _configuration_valid:
		return

	var clock: SimulationClock = context["clock"]
	while _scheduled_sample_time() <= clock.simulation_time + SCHEDULE_EPSILON:
		var timestamp := _scheduled_sample_time()
		if enabled:
			_publish_measurement(timestamp, context)
		_next_sample_index += 1


func simulation_reset(context: Dictionary) -> void:
	_configuration_valid = _validate_configuration()
	_reset_sensor_state()
	_on_sensor_initialize(context)


func simulation_shutdown(_context: Dictionary) -> void:
	pass


func apply_scalar_noise(value: float) -> float:
	var noisy_value := value + bias
	if noise_standard_deviation > 0.0:
		noisy_value += _random.randfn(0.0, noise_standard_deviation)
	return noisy_value


func apply_vector_noise(value: Vector3) -> Vector3:
	return Vector3(
		apply_scalar_noise(value.x),
		apply_scalar_noise(value.y),
		apply_scalar_noise(value.z),
	)


func _capture_sensor_data(_timestamp: float, _context: Dictionary) -> Dictionary:
	return {}


func _on_sensor_initialize(_context: Dictionary) -> void:
	pass


func _publish_measurement(timestamp: float, context: Dictionary) -> void:
	var measurement := {
		"data": _capture_sensor_data(timestamp, context),
		"sensor": sensor_name,
		"sequence": measurement_count,
		"timestamp": timestamp,
	}
	measurement_count += 1
	last_measurement = measurement
	if history_capacity > 0:
		measurement_history.append(measurement)
		while measurement_history.size() > history_capacity:
			measurement_history.pop_front()
	measurement_published.emit(measurement)


func _reset_sensor_state() -> void:
	_next_sample_index = 1
	measurement_count = 0
	last_measurement = {}
	measurement_history.clear()
	_random.seed = random_seed


func _scheduled_sample_time() -> float:
	return float(_next_sample_index) / update_frequency_hz


func _validate_configuration() -> bool:
	return (
		update_frequency_hz > 0.0
		and noise_standard_deviation >= 0.0
		and not is_nan(update_frequency_hz)
		and not is_inf(update_frequency_hz)
		and not is_nan(bias)
		and not is_inf(bias)
		and not is_nan(noise_standard_deviation)
		and not is_inf(noise_standard_deviation)
	)
