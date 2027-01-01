extends "res://boom.gd"
# drop-in GLB models from assets/custom, and 20 hidden parcels to collect
var custom := {"car": [], "bike": [], "prop": []}
var parcels: Array = []   # [node, id]
var found: Array = []

func _ready() -> void:
	super()
	for f in DirAccess.get_files_at("res://assets/custom"):
		var name := f.trim_suffix(".import").trim_suffix(".remap")
		var kind := name.get_slice("_", 0)
		var path := "res://assets/custom/" + name
		if name.ends_with(".glb") and custom.has(kind) and not path in custom[kind]:
			custom[kind].append(path)
	for i in cars.size():
		var c: Dictionary = cars[i]
		if c.kind == "bike" and not custom.bike.is_empty():
			_swap(c.node, custom.bike[i % custom.bike.size()], 1.8, c.get("rider"))
		elif c.kind != "bike" and c.kind != "bus" and not custom.car.is_empty():
			_swap(c.node, custom.car[i % custom.car.size()], 4.2, null)
	for i in custom.prop.size():
		var holder := Node3D.new()
		holder.position = Vector3(-14.0 - i * 7.0, 0, 16)
		add_child(holder)
		_fit(holder, custom.prop[i], 4.0)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		found = cfg.get_value("p", "parcels", [])
	var spots := RandomNumberGenerator.new()
	spots.seed = 99
	for i in 20:
		# on a pavement, so always reachable
		var x := -60.0 * spots.randi_range(1, 30) + 7.6
		var z := 60.0 * spots.randi_range(-15, 14) + spots.randf_range(12, 48)
		if SITE.grow(8).has_point(Vector2(x, z)) or i in found:
			continue
		var box := _box(self, Vector3.ONE * 0.6, Vector3(x, height(x, z) + 0.9, z), _glow(Color(0.2, 1.0, 0.5), 2.5))
		parcels.append([box, i])

# scale a model so its longest side is `length`, standing on the ground
func _fit(parent: Node3D, path: String, length: float) -> void:
	var model: Node3D = load(path).instantiate()
	parent.add_child(model)
	var bounds := AABB()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = parent.global_transform.affine_inverse() * mi.global_transform
		var part: AABB = t * mi.get_aabb()
		bounds = part if bounds.size == Vector3.ZERO else bounds.merge(part)
	var k := length / maxf(0.001, maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z)))
	model.scale *= k
	model.position = (model.position - Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)) * k

func _swap(node: Node3D, path: String, length: float, keep: Variant) -> void:
	for child in node.get_children():
		if child != keep and not child is CollisionShape3D:
			child.visible = false
	_fit(node, path, length)

func _process(dt: float) -> void:
	super(dt)
	for p in parcels.duplicate():
		p[0].rotation.y += dt * 2.0
		if not menu and p[0].position.distance_to(player.position) < 2.2:
			found.append(p[1])
			parcels.erase(p)
			p[0].queue_free()
			money += 500
			toast = "Parcel %d/20  +₹500" % found.size()
			save_game()

func save_game() -> void:
	super()
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	cfg.set_value("p", "parcels", found)
	cfg.save(SAVE)

func _draw_hud(c: Control) -> void:
	super(c)
	if menu:
		return
	var best := Vector2.INF
	var here_at := Vector2(player.position.x, player.position.z)
	for p in parcels:
		var at := Vector2(p[0].position.x, p[0].position.z)
		if best == Vector2.INF or here_at.distance_to(at) < here_at.distance_to(best):
			best = at
	if best != Vector2.INF and not show_map:
		c.draw_rect(Rect2(Vector2(100, 100) + ((best - here_at) / 1.3).rotated(yaw).limit_length(76) - Vector2(4, 4), Vector2(8, 8)), Color(0.2, 1, 0.5))
