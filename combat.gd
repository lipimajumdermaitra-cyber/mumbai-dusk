extends "res://play.gd"
# weapons, hitboxes, physics props, police and damage
# name, file, length, damage, delay, auto, pellets, spread
var guns := [["Pistol", "pistol", 0.3, 34.0, 0.4, false, 1, 0.006], ["Rifle", "rifle", 0.8, 22.0, 0.11, true, 1, 0.02], ["Shotgun", "shotgun", 0.85, 17.0, 0.85, false, 7, 0.06], ["RPG", "rpg", 0.95, 0.0, 1.2, false, 1, 0.0]]
var weapon := 0
var cooldown := 0.0
var gun_id := -1
var wanted := 0
var calm := 0.0
var models: Array = []
var holder: BoneAttachment3D

func _ready() -> void:
	super()
	player.collision_mask = 7
	_hitboxes()
	_props()
	var sk: Skeleton3D = body.find_child("Skeleton3D", true, false)
	holder = BoneAttachment3D.new()
	sk.add_child(holder)
	holder.bone_name = hand_bone(sk)
	for g in guns:
		var pivot := Node3D.new()
		var model: Node3D = load("res://assets/guns/%s.glb" % g[1]).instantiate()
		var box := AABB()
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var t: Transform3D = mi.transform
			var up: Node = mi.get_parent()
			while up != model:
				t = up.transform * t
				up = up.get_parent()
			box = t * mi.get_aabb() if box.size == Vector3.ZERO else box.merge(t * mi.get_aabb())
		var along_x := box.size.x > box.size.z
		var s: float = g[2] / maxf(box.size.x, box.size.z)
		model.basis = Basis(Vector3.UP, PI / 2 if along_x else PI).scaled(Vector3.ONE * s)
		model.position = -(model.basis * box.get_center()) + Vector3(0, 0.03, -g[2] * 0.3)
		pivot.add_child(model)
		pivot.visible = false
		add_child(pivot)
		models.append(pivot)

# solid shapes for the landmarks that were only drawn
func _hitboxes() -> void:
	for s in [-1.0, 1.0]:
		wall(Vector3(5, 11, 6), Vector3(17 + s * 5.5, 5.5, -46))
	wall(Vector3(20, 14, 6), Vector3(-19, 7, -38))
	for x in [-10.2, -6.8]:
		wall(Vector3(0.2, 3, 0.2), Vector3(x, 1.5, -5))
	wall(Vector3(1.6, 1.1, 1.0), Vector3(-8, 0.65, 0))
	for i in 7:
		wall(Vector3(0.45, 7, 0.45), Vector3(-9.5, 3.5, 6 - i * 6.5))
	for z in [-6.0, -20.0, -32.0]:
		wall(Vector3(0.2, 6, 0.2), Vector3(8, 3, z))

func put(kind: String, pos: Vector3, size: Vector3, col: Color) -> void:
	if kind == "leaf":
		_solid(Vector3(pos.x, height(pos.x, pos.z) + 1.5, pos.z), Vector3(0.5, 3, 0.5))
	elif kind == "detail" and size.y == 6.0:
		_solid(pos, Vector3(0.25, 6, 0.25))
	super(kind, pos, size, col)

func _prop(pos: Vector3, round_shape: bool) -> void:
	var r := RigidBody3D.new()
	r.mass = 8.0
	r.collision_layer = 4
	r.collision_mask = 7
	r.position = pos
	var mi := MeshInstance3D.new()
	var cs := CollisionShape3D.new()
	if round_shape:
		var c := CylinderMesh.new()
		c.top_radius = 0.32
		c.bottom_radius = 0.32
		c.height = 0.9
		mi.mesh = c
		mi.material_override = m(Color(0.1, 0.25, 0.55), 0.4)
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.32
		cyl.height = 0.9
		cs.shape = cyl
	else:
		var b := BoxMesh.new()
		b.size = Vector3.ONE * 0.7
		mi.mesh = b
		mi.material_override = m(Color(0.5, 0.32, 0.15), 0.8, true)
		var bs := BoxShape3D.new()
		bs.size = b.size
		cs.shape = bs
	r.add_child(mi)
	r.add_child(cs)
	add_child(r)

func _props() -> void:
	for i in 36:
		var x := (-8.6 if i % 2 == 0 else 8.6) - 60.0 * (i % 3)
		_prop(Vector3(x, 0.8, 8.0 + (i % 9) * 1.4 + (i / 9) * 22.0), i % 3 == 0)

func _npcs() -> void:
	super()
	for n in get_children():
		if n.has_method("hurt"):
			n.world = self

func shoot() -> void:
	var g: Array = guns[weapon]
	if not driving.is_empty() or not player.is_on_floor() or cooldown > 0.0 or hp <= 0.0:
		return
	if bag["Ammo"] <= 0:
		toast = "No ammo - buy in Shop"
		return
	bag["Ammo"] -= 1
	cooldown = g[4]
	lock = 0.6
	lock_anim = "aim"
	body.rotation.y = yaw
	var cam: Camera3D = cam_pivot.find_children("*", "Camera3D", true, false)[0]
	var space := get_world_3d().direct_space_state
	var shot := {}
	for i in g[6]:
		var dir: Vector3 = -cam.global_basis.z + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * g[7]
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + dir.normalized() * 90.0, 7, [player.get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var c: Object = hit.collider
		if c.has_meta("npc"):
			var n: Node3D = c.get_meta("npc")
			n.hurt(g[3] * (2.5 if hit.position.y - n.position.y > 1.5 else 1.0))
		elif c.has_meta("car"):
			shot[c] = true
		elif c is RigidBody3D:
			c.apply_impulse(dir.normalized() * 40.0, hit.position - c.global_position)
		var spark := _box(self, Vector3.ONE * 0.08, hit.position, _glow(Color(1, 0.7, 0.2), 3.0))
		get_tree().create_timer(0.08).timeout.connect(spark.queue_free)
	for c in shot:
		car_hit(c)

func car_hit(_c: Node) -> void:
	pass

func punch() -> void:
	if not driving.is_empty() or not player.is_on_floor():
		return
	lock = 0.55
	lock_anim = "punch"
	var fwd := -body.global_basis.z
	for n in get_children():
		var d: Vector3 = n.position - player.position if n.has_method("hurt") else Vector3.INF
		if d.length() < 1.8 and d.normalized().dot(fwd) > 0.3:
			n.hurt(35.0)

func crime(killed: bool) -> void:
	calm = 0.0
	wanted = mini(5, maxi(wanted, 1) + (1 if killed else 0))
	var cops := get_tree().get_nodes_in_group("cops").size()
	while cops < mini(wanted * 2, 6):
		var n := preload("res://npc.gd").new()
		n.model_path = "res://models/cop.glb"
		n.cop = true
		n.player = player
		n.world = self
		var off := Vector3(0, 0, 28.0 + cops * 3.0).rotated(Vector3.UP, yaw + randf_range(-0.8, 0.8))
		n.position = player.position + off
		n.add_to_group("cops")
		add_child.call_deferred(n)
		cops += 1

func can_see(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a + Vector3(0, 1.4, 0), b + Vector3(0, 1.2, 0), 1)
	q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func damage(amount: float) -> void:
	hp -= amount * (0.4 if not driving.is_empty() else 1.0)
	calm = minf(calm, 20.0)
	if hp <= 0.0:
		if not driving.is_empty():
			driving.speed = 0.0
			_toggle_car()
		player.position = Vector3(0, 0.3, 8)
		player.velocity = Vector3.ZERO
		money = maxi(0, money - 200)
		hp = 100.0
		wanted = 0
		get_tree().call_group("cops", "queue_free")
		toast = "WASTED  -₹200"

func _physics_process(dt: float) -> void:
	super(dt)
	cooldown -= dt
	if gun_id >= 0 and guns[weapon][5]:
		shoot()
	calm += dt
	if wanted > 0 and calm > 30.0:
		wanted = 0
		get_tree().call_group("cops", "queue_free")
		toast = "You lost the police"
	if calm > 6.0:
		hp = minf(100.0, hp + 4.0 * dt)
	if driving.is_empty():
		for i in player.get_slide_collision_count():
			var hit := player.get_slide_collision(i)
			if hit.get_collider() is RigidBody3D:
				hit.get_collider().apply_central_impulse(-hit.get_normal() * 2.0)
	elif absf(driving.speed) > 3.0:
		_ram(driving.node, driving.speed)

# moving cars knock over props and hurt people
func _ram(car: Node3D, speed: float) -> void:
	for n in get_children():
		if not (n is RigidBody3D or n.has_method("hurt")):
			continue
		var local: Vector3 = car.transform.affine_inverse() * n.position
		if absf(local.x) < 1.4 and absf(local.z) < 2.6:
			if n is RigidBody3D:
				n.apply_central_impulse(car.basis.z * speed * 6.0 + Vector3(0, 30, 0))
			elif absf(speed) > 6.0:
				n.hurt(absf(speed) * 9.0)

func _process(dt: float) -> void:
	super(dt)
	if holder == null or models.size() < guns.size():
		return
	var armed := driving.is_empty() and lock > 0.0 and lock_anim in ["aim", "shoot"]
	for i in models.size():
		models[i].visible = armed and i == weapon
	models[weapon].global_transform = Transform3D(body.global_basis, holder.global_position)

func _press(at: Vector2) -> bool:
	var s: Vector2 = get_viewport().get_visible_rect().size
	if panel == "" and at.distance_to(Vector2(s.x - 290, s.y - 75)) < 44:
		weapon = (weapon + 1) % guns.size()
		toast = guns[weapon][0]
		lock = 0.6
		lock_anim = "aim"
		return true
	return super(at)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		var s: Vector2 = get_viewport().get_visible_rect().size
		if ev.pressed and panel == "" and not show_map and ev.position.distance_to(Vector2(s.x - 70, s.y - 75)) < 44:
			gun_id = ev.index
		elif not ev.pressed and ev.index == gun_id:
			gun_id = -1
			return
	super(ev)

func _draw_hud(c: Control) -> void:
	super(c)
	var f := ThemeDB.fallback_font
	var at := Vector2(c.size.x - 290, c.size.y - 75)
	c.draw_circle(at, 36, Color(0.05, 0.05, 0.07, 0.7))
	c.draw_string(f, at + Vector2(-30, 6), guns[weapon][0], HORIZONTAL_ALIGNMENT_CENTER, 60, 15)
	if bag:
		c.draw_string(f, Vector2(c.size.x - 135, c.size.y - 14), "Ammo %d" % bag["Ammo"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	if wanted > 0:
		c.draw_string(f, Vector2(c.size.x - 290, 185), "★".repeat(wanted), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 0.8, 0.1))
	if lock > 0.0 and lock_anim in ["aim", "shoot"] and panel == "" and not show_map:
		var mid := c.size / 2
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			c.draw_line(mid + d * 5, mid + d * 13, Color.WHITE, 2)

func hand_bone(sk: Skeleton3D) -> String:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i).to_lower()
		if n.ends_with("r") and (n.begins_with("def-hand") or n.begins_with("wrist")):
			return sk.get_bone_name(i)
	return sk.get_bone_name(0)
