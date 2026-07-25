class_name EntityRegistry
extends RefCounted

const GENERATED_ID_PREFIX := "entity-"

var _entity_ids: Dictionary = {}
var _entities_by_id: Dictionary = {}
var _next_generated_id := 1


func register_entity(entity: Node, requested_id := "") -> String:
	if entity == null:
		return ""

	var instance_id := entity.get_instance_id()
	if _entity_ids.has(instance_id):
		return _entity_ids[instance_id]

	var entity_id := requested_id.strip_edges()
	if entity_id.is_empty():
		entity_id = _next_available_generated_id()
	elif not _is_valid_identifier(entity_id) or _entities_by_id.has(entity_id):
		return ""

	_entity_ids[instance_id] = entity_id
	_entities_by_id[entity_id] = entity
	return entity_id


func get_entity_id(entity: Node) -> String:
	if entity == null:
		return ""

	return _entity_ids.get(entity.get_instance_id(), "")


func get_entity(entity_id: String) -> Node:
	var entity: Node = _entities_by_id.get(entity_id)
	if not is_instance_valid(entity):
		return null

	return entity


func get_registered_ids() -> Array[String]:
	var identifiers: Array[String] = []
	identifiers.assign(_entities_by_id.keys())
	identifiers.sort()
	return identifiers


func clear() -> void:
	_entity_ids.clear()
	_entities_by_id.clear()
	_next_generated_id = 1


func _next_available_generated_id() -> String:
	var candidate := "%s%06d" % [GENERATED_ID_PREFIX, _next_generated_id]
	while _entities_by_id.has(candidate):
		_next_generated_id += 1
		candidate = "%s%06d" % [GENERATED_ID_PREFIX, _next_generated_id]
	_next_generated_id += 1
	return candidate


func _is_valid_identifier(candidate: String) -> bool:
	if candidate.is_empty():
		return false

	for character in candidate:
		var code := character.unicode_at(0)
		var is_digit := code >= 48 and code <= 57
		var is_uppercase := code >= 65 and code <= 90
		var is_lowercase := code >= 97 and code <= 122
		if not is_digit and not is_uppercase and not is_lowercase and character not in "_.:-":
			return false

	return true
