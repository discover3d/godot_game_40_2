class_name OptionalSerializer extends Serializer

var _backing_serializer: Serializer
var _default_value

func _init(backing_serializer: Serializer, default_value = null):
	_backing_serializer = backing_serializer
	_default_value = default_value

func serialize(data) -> ErrorReturn:
	if data == null:
		return ErrorReturn.new(_default_value, null)
	return _backing_serializer.serialize(data)

func unserialize(data) -> ErrorReturn:
	if data == null:
		return ErrorReturn.new(_default_value, null)
	return _backing_serializer.unserialize(data)

func is_equal(a, b) -> bool:
	if a == null and b == null:
		return true
	if a == null or b == null:
		return false
	return _backing_serializer.is_equal(a,b)

func get_type() -> Variant.Type:
	return _backing_serializer.get_type()

func is_optional() -> bool:
	return true

func to_jsonschema(defs: Dictionary) -> Dictionary:
	var schema = _backing_serializer.to_jsonschema(defs)
	schema["default"] = _default_value
	return schema
