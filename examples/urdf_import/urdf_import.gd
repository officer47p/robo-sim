extends Node3D

@onready var imported_robot: Node3D = $fixture_diff_drive


func _ready() -> void:
	for child in imported_robot.get_node("Links").get_children():
		if child is RigidBody3D:
			(child as RigidBody3D).freeze = true
	$Camera3D.look_at(imported_robot.global_position + Vector3(0.0, 0.12, 0.0))
	if OS.get_cmdline_user_args().has("--urdf-smoke-test"):
		call_deferred("_run_smoke_test")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()


func _run_smoke_test() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var links := imported_robot.get_node("Links")
	var joints := imported_robot.get_node("Joints")
	var base := links.get_node("base_link")
	var passed := (
		links.get_child_count() == 3
		and joints.get_child_count() == 2
		and base.get_node("Visuals").get_child_count() == 1
		and base.get_node("Collisions").get_child_count() == 1
	)
	print(
		"URDF_EXAMPLE_SUMMARY robot=%s links=%d joints=%d"
		% [imported_robot.name, links.get_child_count(), joints.get_child_count()]
	)
	if passed:
		print("URDF_EXAMPLE_TEST_OK")
		get_tree().quit(0)
	else:
		printerr("URDF_EXAMPLE_TEST_FAILED: imported scene shape was invalid")
		get_tree().quit(1)
