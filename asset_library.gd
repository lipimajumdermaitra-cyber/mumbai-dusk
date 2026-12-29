class_name AssetLibrary
extends RefCounted
# AssetLibrary.spawn(self, "vehicle_taxi", Vector3(2, 0, -5))
static var _manifest := {}

static func manifest() -> Dictionary:
	if _manifest.is_empty():
		_manifest = JSON.parse_string(FileAccess.get_file_as_string("res://assets/manifest.json"))
	return _manifest

static func spawn(parent: Node, id: String, pos: Vector3, rot_y := 0.0) -> Node3D:
	var node: Node3D = load(manifest()[id]["file"]).instantiate()
	node.position = pos
	node.rotation.y = rot_y
	parent.add_child(node)
	return node
