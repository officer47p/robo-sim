class_name RobotActuator
extends Node

@export var actuator_name := ""
@export var enabled := true

var current_velocity := 0.0
var target_velocity := 0.0


func set_velocity_command(command: float) -> void:
	target_velocity = command


func advance(_fixed_delta: float) -> void:
	current_velocity = target_velocity if enabled else 0.0


func reset_actuator() -> void:
	current_velocity = 0.0
	target_velocity = 0.0


func get_actuator_state() -> Dictionary:
	return {
		"current_velocity": current_velocity,
		"enabled": enabled,
		"name": actuator_name,
		"target_velocity": target_velocity,
	}
