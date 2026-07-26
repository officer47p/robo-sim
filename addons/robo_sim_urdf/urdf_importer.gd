class_name UrdfImporter
extends RefCounted

const ParserScript := preload("res://addons/robo_sim_urdf/urdf_parser.gd")
const SceneBuilderScript := preload("res://addons/robo_sim_urdf/urdf_scene_builder.gd")


func import_file(source_path: String, options: Dictionary = {}) -> Dictionary:
	var parser = ParserScript.new()
	var parsed: Dictionary = parser.parse_file(source_path)
	if not parsed["ok"]:
		return {
			"diagnostics": parsed["diagnostics"],
			"ok": false,
			"packed_scene": null,
		}

	var builder = SceneBuilderScript.new()
	var built: Dictionary = builder.build_scene(parsed["robot"], source_path, options)
	var diagnostics: Array = parsed["diagnostics"].duplicate(true)
	diagnostics.append_array(built["diagnostics"])
	if not built["ok"]:
		(built["root"] as Node).free()
		return {"diagnostics": diagnostics, "ok": false, "packed_scene": null}

	var packed_scene := PackedScene.new()
	var pack_result := packed_scene.pack(built["root"])
	(built["root"] as Node).free()
	if pack_result != OK:
		diagnostics.append(
			{
				"code": "URDF_SCENE_PACK_FAILED",
				"context": source_path,
				"message": "Generated URDF scene could not be packed: %s."
				% error_string(pack_result),
				"severity": "error",
			}
		)
		return {"diagnostics": diagnostics, "ok": false, "packed_scene": null}
	return {"diagnostics": diagnostics, "ok": true, "packed_scene": packed_scene}


func save_import(
	source_path: String,
	destination_path: String,
	options: Dictionary = {},
) -> Error:
	var result := import_file(source_path, options)
	if not result["ok"]:
		return ERR_PARSE_ERROR
	return ResourceSaver.save(result["packed_scene"], destination_path)
