@tool
extends EditorImportPlugin

const ImporterScript := preload("res://addons/robo_sim_urdf/urdf_importer.gd")


func _get_importer_name() -> String:
	return "robo_sim.urdf"


func _get_visible_name() -> String:
	return "Robo Sim URDF Scene"


func _get_recognized_extensions() -> PackedStringArray:
	return PackedStringArray(["urdf"])


func _get_save_extension() -> String:
	return "scn"


func _get_resource_type() -> String:
	return "PackedScene"


func _get_preset_count() -> int:
	return 1


func _get_preset_name(preset_index: int) -> String:
	return "Default" if preset_index == 0 else "Unknown"


func _get_import_options(_path: String, _preset_index: int) -> Array[Dictionary]:
	return [
		{"default_value": "", "name": "package/name"},
		{
			"default_value": "",
			"hint_string": "",
			"name": "package/root",
			"property_hint": PROPERTY_HINT_DIR,
		},
	]


func _get_option_visibility(
	_path: String,
	_option_name: StringName,
	_options: Dictionary,
) -> bool:
	return true


func _import(
	source_file: String,
	save_path: String,
	options: Dictionary,
	_platform_variants: Array[String],
	_gen_files: Array[String],
) -> Error:
	var importer_options := {}
	var package_name := String(options.get("package/name", "")).strip_edges()
	var package_root := String(options.get("package/root", "")).strip_edges()
	if not package_name.is_empty() and not package_root.is_empty():
		importer_options["package_roots"] = {package_name: package_root}

	var importer = ImporterScript.new()
	var result: Dictionary = importer.import_file(source_file, importer_options)
	for diagnostic in result["diagnostics"]:
		var text := "URDF [%s] %s: %s" % [
			diagnostic["code"],
			diagnostic["context"],
			diagnostic["message"],
		]
		if diagnostic["severity"] == "warning":
			push_warning(text)
		else:
			printerr(text)
	if not result["ok"]:
		return ERR_PARSE_ERROR
	return ResourceSaver.save(result["packed_scene"], "%s.%s" % [save_path, _get_save_extension()])
