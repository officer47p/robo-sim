@tool
extends EditorPlugin

const ImportPluginScript := preload(
	"res://addons/robo_sim_urdf/urdf_editor_import_plugin.gd"
)

var _import_plugin: EditorImportPlugin


func _enter_tree() -> void:
	_import_plugin = ImportPluginScript.new()
	add_import_plugin(_import_plugin)


func _exit_tree() -> void:
	if _import_plugin != null:
		remove_import_plugin(_import_plugin)
		_import_plugin = null
