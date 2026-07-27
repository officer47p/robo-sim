class_name ScenarioCli
extends RefCounted

var error_message := ""
var output_directory := "user://recordings"
var scenario_path := ""
var show_help := false
var validate_only := false


func parse(arguments: Array[String]) -> Error:
	_reset()
	var index := 0
	while index < arguments.size():
		var argument := arguments[index]
		match argument:
			"--help", "-h":
				show_help = true
				index += 1
			"--scenario":
				var result := _require_value(arguments, index, argument)
				if result != OK:
					return result
				scenario_path = arguments[index + 1]
				index += 2
			"--output":
				var result := _require_value(arguments, index, argument)
				if result != OK:
					return result
				output_directory = arguments[index + 1]
				if output_directory.is_empty():
					return _fail("--output must not be empty")
				index += 2
			"--validate-only":
				validate_only = true
				index += 1
			_:
				return _fail("unknown scenario argument: %s" % argument)

	if not show_help and scenario_path.is_empty():
		return _fail("--scenario is required")
	return OK


func usage() -> String:
	return "\n".join(
		[
			"Robo Sim scenario options:",
			"  --scenario PATH     Run a versioned scenario JSON file.",
			"  --output DIRECTORY  Override the recording output directory.",
			"  --validate-only     Validate without loading scenes or running physics.",
			"  --help              Show this help and exit.",
		]
	)


func _require_value(arguments: Array[String], index: int, option: String) -> Error:
	if index + 1 < arguments.size():
		return OK
	return _fail("%s requires a value" % option)


func _fail(message: String) -> Error:
	error_message = message
	return ERR_INVALID_PARAMETER


func _reset() -> void:
	error_message = ""
	output_directory = "user://recordings"
	scenario_path = ""
	show_help = false
	validate_only = false
