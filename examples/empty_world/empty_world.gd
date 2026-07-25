extends Node3D

const SMOKE_TEST_ARGUMENT := "--smoke-test"
const SMOKE_TEST_FRAMES := 2

var _smoke_frames_remaining := -1


func _ready() -> void:
	if SMOKE_TEST_ARGUMENT in OS.get_cmdline_user_args():
		_smoke_frames_remaining = SMOKE_TEST_FRAMES


func _process(_delta: float) -> void:
	if _smoke_frames_remaining < 0:
		return

	_smoke_frames_remaining -= 1
	if _smoke_frames_remaining == 0:
		print("ROBO_SIM_SMOKE_TEST_OK")
		get_tree().quit(0)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()
