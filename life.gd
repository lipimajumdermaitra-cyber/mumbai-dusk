extends "res://combat.gd"
# main menu, living traffic (lights, turns, bikes, buses), exploding cars, effects
var menu := true
var clock := 0.0
var signals: Array = []
var sounds := {}
var cloth: Array = []
var on_target := false

func _ready() -> void:
	super()
	for i in 6:
		_spawn("bike", Vector3(-60.0 * (i % 3) - 3.0, 0, -70.0 + i * 31.0), PI, true)
	for i in 2:
		_spawn("bus", Vector3(-60.0 * i + 3.0, 0, 50.0 + i * 40.0), 0, true)
	for c in cars:
		_setup(c)
	var people := get_tree().get_nodes_in_group("people")
	for i in range(1, people.size(), 4):
		people[i].partner = people[i - 1]
	for i in 4:
		var pole := Node3D.new()
		add_child(pole)
		_box(pole, Vector3(0.15, 4, 0.15), Vector3(0, 2, 0), m(Color(0.1, 0.1, 0.1)))
		var lamp := _box(pole, Vector3(0.45, 0.45, 0.45), Vector3(0, 4.2, 0), _glow(Color.RED, 2.0))
		signals.append([pole, lamp])
	sounds = {"shot": _sound(0.18, 0.0), "boom": _sound(1.2, 0.0), "horn": _sound(0.35, 420.0)}
	_cloth()
	_realism()

func _sound(length: float, tone: float) -> AudioStreamPlayer:
	var data := PackedByteArray()
	var n := int(22050 * length)
	data.resize(n * 2)
	for i in n:
		var v := signf(sin(i * TAU * tone / 22050.0)) * 0.25 if tone > 0 else randf_range(-1, 1) * pow(1.0 - float(i) / n, 3.0)
		data.encode_s16(i * 2, int(v * 24000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	var p := AudioStreamPlayer.new()
	p.stream = w
	add_child(p)
	return p

# light cloth-like flutter on the hero's clothes while moving
func _cloth() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform float wind = 0.0;
void vertex(){ VERTEX += NORMAL * sin(TIME*13.0 + VERTEX.y*28.0 + VERTEX.x*19.0) * 0.012 * wind; }
void fragment(){ ALBEDO = COLOR.rgb; ROUGHNESS = 0.82; SPECULAR = 0.3; }"""
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		if not mi.mesh is ArrayMesh:
			continue
		for i in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(i)
			if mat and mat.resource_name in ["hoodie", "hood", "pants"]:
				var sm := ShaderMaterial.new()
				sm.shader = sh
				mi.set_surface_override_material(i, sm)
				cloth.append(sm)

func _spawn(kind: String, pos: Vector3, heading: float, traffic: bool) -> void:
	if kind != "bike" and kind != "bus":
		super(kind, pos, heading, traffic)
	else:
		var v := AnimatableBody3D.new()
		v.sync_to_physics = false
		var size := Vector3(0.6, 1.1, 1.8)
		if kind == "bike":
			var model: Node3D = load("res://assets/bike/vehicle-motorcycle.glb").instantiate()
			v.add_child(model)
			var box := AABB()
			for mi in model.find_children("*", "MeshInstance3D", true, false):
				var part: AABB = mi.transform * mi.get_aabb()
				box = part if box.size == Vector3.ZERO else box.merge(part)
			var k := 1.8 / maxf(box.size.x, box.size.z)
			model.scale = Vector3.ONE * k
			model.position.y = -box.position.y * k
		else:
			size = Vector3(2.6, 3.0, 8.5)
			_box(v, Vector3(2.6, 2.6, 8.5), Vector3(0, 1.85, 0), m(Color(0.7, 0.04, 0.03), 0.25))
			_box(v, Vector3(2.65, 0.9, 7.8), Vector3(0, 2.4, 0), m(Color(0.07, 0.1, 0.14), 0.05))
			for x in [-1.2, 1.2]:
				for z in [-2.8, 2.8]:
					_cyl(v, 0.55, 0.55, 0.35, Vector3(x, 0.55, z), m(Color(0.02, 0.02, 0.02), 0.8)).rotation.z = PI / 2
			text("BEST  CST", Vector3(0, 3.0, 4.3), 90, Color(1, 0.75, 0.1), 0.0, v)
		var cs := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = size
		cs.shape = s
		cs.position.y = size.y / 2 + 0.2
		v.add_child(cs)
		v.position = pos
		v.rotation.y = heading
		add_child(v)
		cars.append({"node": v, "speed": 0.0, "traffic": traffic})
	var c: Dictionary = cars.back()
	c.kind = kind
	if kind == "bike":
		var rider: Node3D = load("res://models/npc%d.glb" % (randi() % 6)).instantiate()
		rider.position = Vector3(0, 0.12, -0.15)
		c.node.add_child(rider)
		var a: AnimationPlayer = rider.find_child("AnimationPlayer", true, false)
		a.get_animation("drive").loop_mode = Animation.LOOP_LINEAR
		a.play("drive")
		c.rider = rider
	if sounds:
		_setup(c)

func _setup(c: Dictionary) -> void:
	var n: Node3D = c.node
	n.set_meta("car", c)
	c.merge({"kind": "car", "hits": 0, "wreck": 0.0, "turn": null, "decided": Vector2.INF, "horn": 0.0})
	c.cruise = randf_range(6.0, 11.0)
	var f: Vector3 = n.basis.z
	c.dir = Vector3(roundf(f.x), 0, roundf(f.z))
	# glossy painted metal instead of flat colour
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is ArrayMesh and not n.has_node("Skeleton3D"):
			for i in mi.mesh.get_surface_count():
				var mat: Material = mi.mesh.surface_get_material(i)
				if mat is StandardMaterial3D:
					mat.roughness = 0.28
					mat.metallic = 0.3

func _left(d: Vector3) -> Vector3:
	return Vector3(d.z, 0, -d.x) * 3.0  # India drives on the left

func _green(d: Vector3) -> bool:
	return (int(clock / 9.0) % 2 == 0) == (absf(d.z) > 0.5)

func _traffic(dt: float) -> void:
	if player.position.y > 150.0:
		return
	for c in cars.duplicate():
		if c.wreck > 0.0:
			c.wreck -= dt
			if c.wreck <= 0.0:
				cars.erase(c)
				c.node.queue_free()
				_spawn(c.kind, _road_spot(), 0, true)
				_place(cars.back())
			continue
		if not c.traffic:
			continue
		var n: AnimatableBody3D = c.node
		var d: Vector3 = c.dir
		var want: float = c.cruise
		c.horn -= dt
		for o in cars:
			var gap: Vector3 = o.node.position - n.position
			var front := gap.dot(n.basis.z)
			if o != c and front > 0 and front < 15 and absf(gap.dot(n.basis.x)) < 2.2:
				want = minf(want, maxf(0.0, (front - 6.5) * 0.9))
		var to_player := player.position - n.position
		var front_p := to_player.dot(n.basis.z)
		if front_p > 0 and front_p < 12 and absf(to_player.dot(n.basis.x)) < 2.0:
			want = minf(want, maxf(0.0, (front_p - 4.0) * 0.9))
			if c.speed < 0.5 and c.horn <= 0.0:
				c.horn = randf_range(3, 6)
				sounds.horn.play()
		if c.turn != null:
			var t: Dictionary = c.turn
			t.u = minf(1.0, t.u + c.speed * dt / t.len)
			var a: Vector3 = t.a.lerp(t.b, t.u)
			var b: Vector3 = t.b.lerp(t.c, t.u)
			var tangent := b - a
			n.position = a.lerp(b, t.u)
			n.rotation.y = atan2(tangent.x, tangent.z)
			want = minf(want, 5.0)
			if t.u >= 1.0:
				c.turn = null
		else:
			var s := n.position.dot(d)
			var gap := ceilf(s / 60.0) * 60.0 - s
			if not _green(d) and gap > 8.5 and gap < 22.0:
				want = minf(want, (gap - 9.0) * 0.8)
			var centre := Vector3(roundf((n.position.x + d.x * gap) / 60.0) * 60.0, 0, roundf((n.position.z + d.z * gap) / 60.0) * 60.0)
			var key := Vector2(centre.x, centre.z)
			if gap < 7.0 and gap > 4.0 and c.decided != key:
				c.decided = key
				if randf() < 0.3:
					var nd := Vector3(d.z, 0, -d.x) * (1.0 if randf() < 0.5 else -1.0)
					c.turn = {"a": n.position, "b": centre + _left(d) + _left(nd), "c": centre + _left(nd) + nd * 7.0, "u": 0.0}
					c.turn.len = n.position.distance_to(c.turn.b) + c.turn.b.distance_to(c.turn.c)
					c.dir = nd
			if c.turn == null:
				n.position += d * c.speed * dt
				n.rotation.y = atan2(d.x, d.z)
		c.speed = move_toward(c.speed, maxf(0.0, want), (9.0 if want < c.speed else 3.0) * dt)
		n.position.y = height(n.position.x, n.position.z)
		var out := n.position.x > 4.0 or n.position.x < -1950.0 or absf(n.position.z) > 990.0
		if out or n.position.distance_to(player.position) > 170.0:
			_place(c)

func _road_spot() -> Vector3:
	return Vector3(clampf(roundf(player.position.x / 60.0) * 60.0 + randi_range(-1, 1) * 60.0, -1900.0, 0.0), 0, clampf(player.position.z + randf_range(60, 130) * (1.0 if randf() < 0.5 else -1.0), -970.0, 970.0))

func _place(c: Dictionary) -> void:
	var d := Vector3(0, 0, 1.0 if randf() < 0.5 else -1.0)
	c.dir = d
	c.turn = null
	c.node.position = _road_spot() + _left(d)
	c.node.rotation.y = atan2(d.x, d.z)

func car_hit(node: Node) -> void:
	var c: Dictionary = node.get_meta("car")
	if c.wreck > 0.0:
		return
	c.hits += 1
	toast = "Vehicle damage %d/10" % c.hits
	crime(false)
	if c.hits >= 10:
		_explode(c)

func _explode(c: Dictionary) -> void:
	var at: Vector3 = c.node.position
	c.wreck = 12.0
	c.traffic = false
	c.speed = 0.0
	if driving.get("node") == c.node:
		_toggle_car()
	sounds.boom.play()
	for mi in c.node.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = m(Color(0.02, 0.018, 0.015), 0.95)
	if c.has("rider"):
		c.rider.visible = false
	var fire := CPUParticles3D.new()
	fire.amount = 40
	fire.lifetime = 1.1
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.35
	cube.material = _glow(Color(1, 0.4, 0.05), 3.0)
	fire.mesh = cube
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.9
	fire.gravity = Vector3(0, 4, 0)
	fire.scale_amount_min = 0.3
	fire.position.y = 1.0
	c.node.add_child(fire)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1, 0.5, 0.1)
	flash.light_energy = 8.0
	flash.omni_range = 14.0
	flash.position = at + Vector3(0, 2, 0)
	add_child(flash)
	get_tree().create_timer(0.35).timeout.connect(flash.queue_free)
	for p in get_tree().get_nodes_in_group("people"):
		if p.position.distance_to(at) < 7.0:
			p.hurt(120.0)
	if player.position.distance_to(at) < 8.0:
		damage(55.0)

func shoot() -> void:
	var before := cooldown
	super()
	if cooldown <= before:
		return
	lock_anim = "shoot"
	anim.stop()
	anim.play("shoot", 0.03)
	sounds.shot.play()
	pitch = minf(0.3, pitch + (0.012 if weapon == 1 else 0.035))
	var flash := _box(self, Vector3.ONE * 0.16, holder.global_position - body.global_basis.z * guns[weapon][2], _glow(Color(1, 0.8, 0.3), 6.0))
	get_tree().create_timer(0.05).timeout.connect(flash.queue_free)

func _physics_process(dt: float) -> void:
	clock += dt
	var centre := Vector3(roundf(player.position.x / 60.0) * 60.0, 0, roundf(player.position.z / 60.0) * 60.0)
	for i in signals.size():
		var d: Vector3 = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)][i]
		var p := centre - d * 7.5 + _left(d) * 2.4
		signals[i][0].position = Vector3(p.x, height(p.x, p.z), p.z)
		signals[i][1].material_override = _glow(Color.GREEN if _green(d) else Color.RED, 2.0)
	if menu:
		_traffic(dt)
		cam_pivot.position = player.position + Vector3(0, 4.0, 0)
		cam_pivot.rotation = Vector3(-0.2, clock * 0.15, 0)
		return
	super(dt)
	if not driving.is_empty() and driving.kind == "bike":
		body.global_position = driving.node.global_position + Vector3(0, 0.12, 0)
		body.rotation.y = driving.node.rotation.y + PI
	var arm: SpringArm3D = cam_pivot.find_children("*", "SpringArm3D", true, false)[0]
	var aiming := lock > 0.0 and lock_anim in ["aim", "shoot"]
	arm.spring_length = lerpf(arm.spring_length, 1.7 if aiming else (5.0 if not driving.is_empty() else 2.8), 8.0 * dt)
	for sm in cloth:
		sm.set_shader_parameter("wind", clampf(Vector2(player.velocity.x, player.velocity.z).length() / 6.0, 0.08, 1.0))
	on_target = false
	if aiming:
		var cam: Camera3D = cam_pivot.find_children("*", "Camera3D", true, false)[0]
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 90.0, 7, [player.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		on_target = not hit.is_empty() and (hit.collider.has_meta("npc") or hit.collider.has_meta("car"))

func _toggle_car() -> void:
	super()
	if not driving.is_empty() and driving.kind == "bike":
		if driving.has("rider"):
			driving.rider.visible = false
		body.visible = true
		body.process_mode = Node.PROCESS_MODE_ALWAYS
		anim.get_animation("drive").loop_mode = Animation.LOOP_LINEAR
		anim.play("drive")
	elif driving.is_empty():
		body.process_mode = Node.PROCESS_MODE_INHERIT
		body.position = Vector3.ZERO

# ---- main menu ----
func _menu_items() -> Array:
	return ["CONTINUE", "NEW GAME", "GRAPHICS: LOW / HIGH", "QUIT"]

func _unhandled_input(ev: InputEvent) -> void:
	if not menu:
		super(ev)
		return
	if ev is InputEventScreenTouch and ev.pressed:
		for i in 4:
			if Rect2(70, 250 + i * 70, 340, 56).has_point(ev.position):
				match i:
					0: menu = false
					1:
						DirAccess.remove_absolute(SAVE)
						money = 500
						level = 1
						mission = 0
						hp = 100.0
						player.position = Vector3(0, 0.3, 8)
						menu = false
					2: _option("quality")
					3:
						save_game()
						get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		menu = true

func _draw_hud(c: Control) -> void:
	var f := ThemeDB.fallback_font
	if menu:
		c.draw_rect(Rect2(0, 0, 480, c.size.y), Color(0.02, 0.02, 0.04, 0.78))
		c.draw_string(f, Vector2(70, 130), "MUMBAI", HORIZONTAL_ALIGNMENT_LEFT, -1, 84, Color.WHITE)
		c.draw_string(f, Vector2(72, 180), "THE LIVING CITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.7, 0.4, 1.0))
		for i in 4:
			var r := Rect2(70, 250 + i * 70, 340, 56)
			c.draw_rect(r, Color(0.35, 0.18, 0.65) if i == 0 else Color(1, 1, 1, 0.1))
			c.draw_string(f, r.position + Vector2(18, 36), _menu_items()[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
		return
	super(c)
	if on_target and panel == "" and not show_map:
		c.draw_arc(c.size / 2, 16, 0, TAU, 24, Color(1, 0.15, 0.1), 3)
		c.draw_circle(c.size / 2, 3, Color(1, 0.15, 0.1))

# realism pass: warm low sun (4), moving clouds (16), clear coat (40), road wear (45),
# different heights (74), bike lean (78), hit shake (80), filmic glow (14)
var env: Environment
var shake := 0.0
var last_heading := 0.0

func _realism() -> void:
	env = find_children("*", "WorldEnvironment", false, false)[0].environment
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_bloom = 0.05
	for l in find_children("*", "DirectionalLight3D", false, false):
		l.rotation_degrees = Vector3(-28, 40, 0)
		l.light_color = Color(1.0, 0.82, 0.6)
		l.light_energy = 1.35
	for c in cars:
		for mi in c.node.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh is ArrayMesh and c.kind != "bike":
				for i in mi.mesh.get_surface_count():
					var mat: Material = mi.mesh.surface_get_material(i)
					if mat is StandardMaterial3D:
						mat.clearcoat_enabled = true
						mat.clearcoat = 0.6
	for p in get_tree().get_nodes_in_group("people"):
		p.scale = Vector3.ONE * randf_range(0.91, 1.05)

func damage(amount: float) -> void:
	shake = 0.3
	super(amount)

func _process(dt: float) -> void:
	super(dt)
	if env:
		env.sky_rotation.y += dt * 0.004
	var cam: Camera3D = cam_pivot.find_children("*", "Camera3D", true, false)[0]
	shake = maxf(0.0, shake - dt)
	cam.h_offset = randf_range(-1, 1) * shake * 0.25
	cam.v_offset = randf_range(-1, 1) * shake * 0.25
	if not driving.is_empty() and driving.kind == "bike":
		var n: Node3D = driving.node
		var turn := wrapf(n.rotation.y - last_heading, -PI, PI) / maxf(dt, 0.001)
		last_heading = n.rotation.y
		n.rotation.z = lerpf(n.rotation.z, clampf(-turn * driving.speed * 0.02, -0.4, 0.4), 6.0 * dt)
