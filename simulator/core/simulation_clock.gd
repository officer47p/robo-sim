class_name SimulationClock
extends RefCounted

signal state_changed(previous_state: State, current_state: State)
signal step_completed(step_count: int, simulation_time: float)
signal reset_completed

enum State {
	STOPPED,
	RUNNING,
	PAUSED,
}

const DEFAULT_FIXED_DELTA := 1.0 / 60.0

var fixed_delta := DEFAULT_FIXED_DELTA
var simulation_time := 0.0
var state := State.STOPPED
var step_count := 0


func configure_fixed_delta(value: float) -> Error:
	if value <= 0.0 or is_nan(value) or is_inf(value):
		return ERR_INVALID_PARAMETER
	if state != State.STOPPED or step_count != 0:
		return ERR_BUSY

	fixed_delta = value
	simulation_time = step_count * fixed_delta
	return OK


func start() -> bool:
	if state != State.STOPPED:
		return false

	_set_state(State.RUNNING)
	return true


func pause() -> bool:
	if state != State.RUNNING:
		return false

	_set_state(State.PAUSED)
	return true


func resume() -> bool:
	if state != State.PAUSED:
		return false

	_set_state(State.RUNNING)
	return true


func stop() -> bool:
	if state == State.STOPPED:
		return false

	_set_state(State.STOPPED)
	return true


func advance() -> bool:
	if state != State.RUNNING:
		return false

	_complete_step()
	return true


func single_step() -> bool:
	if state != State.PAUSED:
		return false

	_complete_step()
	return true


func reset() -> void:
	var previous_state := state
	step_count = 0
	simulation_time = 0.0
	state = State.STOPPED
	if previous_state != state:
		state_changed.emit(previous_state, state)
	reset_completed.emit()


func snapshot() -> Dictionary:
	return {
		"fixed_delta": fixed_delta,
		"simulation_time": simulation_time,
		"state": state,
		"step_count": step_count,
	}


func _complete_step() -> void:
	step_count += 1
	simulation_time = step_count * fixed_delta
	step_completed.emit(step_count, simulation_time)


func _set_state(next_state: State) -> void:
	var previous_state := state
	state = next_state
	state_changed.emit(previous_state, state)
