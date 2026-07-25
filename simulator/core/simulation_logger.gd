class_name SimulationLogger
extends RefCounted

var emit_to_stdout := true
var records: Array[Dictionary] = []
var _clock: SimulationClock


func _init(simulation_clock: SimulationClock, should_emit_to_stdout := true) -> void:
	_clock = simulation_clock
	emit_to_stdout = should_emit_to_stdout


func debug(event: String, fields := {}) -> Dictionary:
	return log_record("debug", event, fields)


func info(event: String, fields := {}) -> Dictionary:
	return log_record("info", event, fields)


func warn(event: String, fields := {}) -> Dictionary:
	return log_record("warning", event, fields)


func error(event: String, fields := {}) -> Dictionary:
	return log_record("error", event, fields)


func log_record(level: String, event: String, fields := {}) -> Dictionary:
	var record := {
		"level": level,
		"event": event,
		"step_count": _clock.step_count,
		"simulation_time": _clock.simulation_time,
		"fields": fields.duplicate(true),
	}
	records.append(record)
	if emit_to_stdout:
		print(JSON.stringify(record))
	return record
