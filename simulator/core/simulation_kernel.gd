class_name SimulationKernel
extends Node

signal initialized
signal step_completed(step_count: int, simulation_time: float)
signal reset_completed
signal shutdown_completed

enum RunMode {
	REAL_TIME,
	FAST_FORWARD,
}

const DEFAULT_FIXED_DELTA := 1.0 / 60.0
const DEFAULT_FAST_FORWARD_STEPS_PER_TICK := 4
const ENTITY_GROUP := "simulator_entity"
const PARTICIPANT_GROUP := "simulation_participant"
const ENTITY_ID_METADATA := "simulator_entity_id"

@export var auto_initialize := true
@export var fixed_delta := DEFAULT_FIXED_DELTA
@export var run_mode := RunMode.REAL_TIME
@export_range(1, 1024, 1) var fast_forward_steps_per_tick := DEFAULT_FAST_FORWARD_STEPS_PER_TICK

var clock := SimulationClock.new()
var entity_registry := EntityRegistry.new()
var logger := SimulationLogger.new(clock)

var _entity_initial_states: Dictionary = {}
var _initialized := false
var _participants: Array[Node] = []
var _previous_physics_ticks_per_second := -1
var _registered_entities: Array[Node] = []
var _single_step_pending := false


func _ready() -> void:
	if auto_initialize:
		initialize_simulation()
		start_simulation()


func _physics_process(_delta: float) -> void:
	if not _initialized:
		return
	if _single_step_pending:
		_complete_pending_single_step()
		return
	if clock.state != SimulationClock.State.RUNNING:
		return

	var steps_this_tick := 1
	if run_mode == RunMode.FAST_FORWARD:
		steps_this_tick = fast_forward_steps_per_tick

	for _step in steps_this_tick:
		_advance_running_step()


func _exit_tree() -> void:
	shutdown_simulation()


func configure(delta: float, mode: RunMode, steps_per_tick: int) -> Error:
	if steps_per_tick < 1 or steps_per_tick > 1024:
		return ERR_INVALID_PARAMETER

	if delta <= 0.0 or is_nan(delta) or is_inf(delta):
		return ERR_INVALID_PARAMETER
	var requested_tick_rate := 1.0 / delta
	var integral_tick_rate := roundi(requested_tick_rate)
	if integral_tick_rate < 1 or integral_tick_rate > 1000:
		return ERR_INVALID_PARAMETER
	if not is_equal_approx(requested_tick_rate, float(integral_tick_rate)):
		return ERR_INVALID_PARAMETER
	var result := clock.configure_fixed_delta(delta)
	if result != OK:
		return result

	fixed_delta = delta
	run_mode = mode
	fast_forward_steps_per_tick = steps_per_tick
	return OK


func initialize_simulation() -> bool:
	if _initialized:
		return false

	if fixed_delta <= 0.0 or is_nan(fixed_delta) or is_inf(fixed_delta):
		logger.error("simulation_initialize_failed", {"error": "invalid fixed timestep"})
		return false
	var requested_tick_rate := 1.0 / fixed_delta
	var integral_tick_rate := roundi(requested_tick_rate)
	if (
		integral_tick_rate < 1
		or integral_tick_rate > 1000
		or not is_equal_approx(requested_tick_rate, float(integral_tick_rate))
	):
		logger.error("simulation_initialize_failed", {"error": "invalid fixed timestep"})
		return false
	var result := clock.configure_fixed_delta(fixed_delta)
	if result != OK:
		logger.error("simulation_initialize_failed", {"error": error_string(result)})
		return false

	clock.reset()
	PhysicsServer3D.set_active(false)
	if run_mode == RunMode.REAL_TIME:
		_previous_physics_ticks_per_second = Engine.physics_ticks_per_second
		Engine.physics_ticks_per_second = roundi(1.0 / fixed_delta)
	entity_registry.clear()
	_participants = _sorted_group_nodes(PARTICIPANT_GROUP)
	_registered_entities = _sorted_group_nodes(ENTITY_GROUP)
	_entity_initial_states.clear()

	for entity in _registered_entities:
		var requested_id := String(entity.get_meta(ENTITY_ID_METADATA, ""))
		if requested_id.is_empty():
			continue
		var entity_id := entity_registry.register_entity(entity, requested_id)
		if entity_id.is_empty():
			logger.error(
				"entity_registration_failed",
				{"node_path": String(entity.get_path()), "requested_id": requested_id},
			)
			_restore_engine_tick_rate()
			return false

	for entity in _registered_entities:
		var entity_id := entity_registry.get_entity_id(entity)
		if entity_id.is_empty():
			entity_id = entity_registry.register_entity(entity)
			if entity_id.is_empty():
				logger.error(
					"entity_registration_failed",
					{"node_path": String(entity.get_path()), "requested_id": ""},
				)
				_restore_engine_tick_rate()
				return false
		entity.set_meta(ENTITY_ID_METADATA, entity_id)
		_entity_initial_states[entity.get_instance_id()] = _capture_entity_state(entity)

	_initialized = true
	for participant in _participants:
		_call_participant(participant, "simulation_initialize")

	logger.info(
		"simulation_initialized",
		{
			"entity_count": _registered_entities.size(),
			"fixed_delta": fixed_delta,
			"participant_count": _participants.size(),
			"run_mode": run_mode_name(),
		},
	)
	initialized.emit()
	return true


func shutdown_simulation() -> bool:
	if not _initialized:
		return false

	for participant in _participants:
		_call_participant(participant, "simulation_shutdown")
	_single_step_pending = false
	clock.stop()
	logger.info("simulation_shutdown")
	PhysicsServer3D.set_active(true)
	_restore_engine_tick_rate()
	_initialized = false
	shutdown_completed.emit()
	return true


func start_simulation() -> bool:
	if not _initialized and not initialize_simulation():
		return false
	var did_start := clock.start()
	if did_start:
		PhysicsServer3D.set_active(true)
		logger.info("simulation_started")
	return did_start


func pause_simulation() -> bool:
	var did_pause := clock.pause()
	if did_pause:
		PhysicsServer3D.set_active(false)
		logger.info("simulation_paused")
	return did_pause


func resume_simulation() -> bool:
	var did_resume := clock.resume()
	if did_resume:
		PhysicsServer3D.set_active(true)
		logger.info("simulation_resumed")
	return did_resume


func single_step_simulation() -> bool:
	if not _initialized or clock.state != SimulationClock.State.PAUSED:
		return false

	_call_before_step()
	_single_step_pending = true
	PhysicsServer3D.set_active(true)
	return true


func reset_simulation() -> bool:
	if not _initialized:
		return false

	_single_step_pending = false
	PhysicsServer3D.set_active(false)
	for entity in _registered_entities:
		if not is_instance_valid(entity):
			continue
		var initial_state: Dictionary = _entity_initial_states.get(entity.get_instance_id(), {})
		_restore_entity_state(entity, initial_state)

	clock.reset()
	for participant in _participants:
		_call_participant(participant, "simulation_reset")
	logger.info("simulation_reset")
	reset_completed.emit()
	return true


func run_steps(requested_steps: int) -> int:
	if requested_steps < 0:
		return 0
	if not _initialized and not initialize_simulation():
		return 0
	if requested_steps == 0:
		return 0
	if clock.state == SimulationClock.State.STOPPED:
		if not start_simulation():
			return 0
	elif clock.state == SimulationClock.State.PAUSED:
		return 0

	var completed_steps := 0
	for _step in requested_steps:
		if not _advance_running_step():
			break
		completed_steps += 1
	return completed_steps


func get_entity_id(entity: Node) -> String:
	return entity_registry.get_entity_id(entity)


func is_initialized() -> bool:
	return _initialized


func run_mode_name() -> String:
	match run_mode:
		RunMode.REAL_TIME:
			return "real-time"
		RunMode.FAST_FORWARD:
			return "fast"
		_:
			return "unknown"


func _advance_running_step() -> bool:
	_call_before_step()
	if not clock.advance():
		return false
	_call_after_step()
	step_completed.emit(clock.step_count, clock.simulation_time)
	return true


func _complete_pending_single_step() -> void:
	_single_step_pending = false
	if not clock.single_step():
		PhysicsServer3D.set_active(false)
		return
	_call_after_step()
	step_completed.emit(clock.step_count, clock.simulation_time)
	logger.debug("simulation_single_step")
	call_deferred("_deactivate_physics_after_single_step")


func _deactivate_physics_after_single_step() -> void:
	if _initialized and clock.state == SimulationClock.State.PAUSED and not _single_step_pending:
		PhysicsServer3D.set_active(false)


func _call_before_step() -> void:
	for participant in _participants:
		_call_participant(participant, "simulation_before_step")


func _call_after_step() -> void:
	for participant in _participants:
		_call_participant(participant, "simulation_after_step")


func _call_participant(participant: Node, method: StringName) -> void:
	if participant.has_method(method):
		participant.call(method, _context())


func _context() -> Dictionary:
	return {
		"clock": clock,
		"entity_registry": entity_registry,
		"kernel": self,
		"logger": logger,
	}


func _sorted_group_nodes(group_name: StringName) -> Array[Node]:
	var nodes: Array[Node] = []
	nodes.assign(get_tree().get_nodes_in_group(group_name))
	nodes.sort_custom(
		func(first: Node, second: Node) -> bool:
			return String(first.get_path()) < String(second.get_path())
	)
	return nodes


func _capture_entity_state(entity: Node) -> Dictionary:
	var state_snapshot := {}
	if entity is Node3D:
		state_snapshot["transform"] = entity.transform
	if entity is RigidBody3D:
		state_snapshot["angular_velocity"] = entity.angular_velocity
		state_snapshot["linear_velocity"] = entity.linear_velocity
		state_snapshot["sleeping"] = entity.sleeping
	return state_snapshot


func _restore_entity_state(entity: Node, state_snapshot: Dictionary) -> void:
	if entity is Node3D and state_snapshot.has("transform"):
		entity.transform = state_snapshot["transform"]
		entity.reset_physics_interpolation()
	if entity is RigidBody3D:
		entity.angular_velocity = state_snapshot.get("angular_velocity", Vector3.ZERO)
		entity.linear_velocity = state_snapshot.get("linear_velocity", Vector3.ZERO)
		entity.sleeping = state_snapshot.get("sleeping", false)


func _restore_engine_tick_rate() -> void:
	if _previous_physics_ticks_per_second > 0:
		Engine.physics_ticks_per_second = _previous_physics_ticks_per_second
		_previous_physics_ticks_per_second = -1
