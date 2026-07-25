class_name RobotJoint
extends Node

enum JointType {
	FIXED,
	REVOLUTE,
	CONTINUOUS,
	PRISMATIC,
}

@export var joint_name := ""
@export var joint_type := JointType.CONTINUOUS

var effort := 0.0
var position := 0.0
var velocity := 0.0


func update_state(next_position: float, next_velocity: float, next_effort := 0.0) -> void:
	position = next_position
	velocity = next_velocity
	effort = next_effort


func reset_state() -> void:
	effort = 0.0
	position = 0.0
	velocity = 0.0


func get_joint_state() -> Dictionary:
	return {
		"effort": effort,
		"name": joint_name,
		"position": position,
		"velocity": velocity,
	}
