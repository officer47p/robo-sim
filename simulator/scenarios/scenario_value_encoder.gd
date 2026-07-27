class_name ScenarioValueEncoder
extends RefCounted


static func encode(value: Variant) -> Variant:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return value
		TYPE_VECTOR2:
			return [value.x, value.y]
		TYPE_VECTOR2I:
			return [value.x, value.y]
		TYPE_VECTOR3:
			return [value.x, value.y, value.z]
		TYPE_VECTOR3I:
			return [value.x, value.y, value.z]
		TYPE_QUATERNION:
			return [value.x, value.y, value.z, value.w]
		TYPE_COLOR:
			return [value.r, value.g, value.b, value.a]
		TYPE_TRANSFORM3D:
			return {
				"rotation": encode(value.basis.get_rotation_quaternion()),
				"translation": encode(value.origin),
			}
		TYPE_BASIS:
			return [
				encode(value.x),
				encode(value.y),
				encode(value.z),
			]
		TYPE_ARRAY:
			var encoded_array: Array = []
			for element: Variant in value:
				encoded_array.append(encode(element))
			return encoded_array
		TYPE_DICTIONARY:
			var encoded_dictionary := {}
			for key: Variant in value:
				encoded_dictionary[String(key)] = encode(value[key])
			return encoded_dictionary
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, \
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, \
		TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY:
			var packed_array: Array = []
			for element: Variant in value:
				packed_array.append(encode(element))
			return packed_array
		TYPE_OBJECT:
			if value is Image:
				var image := value as Image
				return {
					"format": image.get_format(),
					"height": image.get_height(),
					"pixels_omitted": true,
					"width": image.get_width(),
				}
			return String(value)
		_:
			return String(value)
