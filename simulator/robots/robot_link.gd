class_name RobotLink
extends Node3D

@export var link_name := ""


func get_link_state() -> Dictionary:
	return {
		"name": link_name,
		"transform": transform,
	}
