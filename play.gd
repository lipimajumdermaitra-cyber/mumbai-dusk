extends "res://gta.gd"
# driving, traffic, missions, money, save/load
const SAVE := "user://save.cfg"
var cars: Array = []        # {node, speed, heading, traffic}
var driving: Dictionary = {}
var mission := 0
var beacon: MeshInstance3D
var toast := ""
# title, text, goal (x, z), needs a car, reward
const MISSIONS := [
	["Welcome to Mumbai", "Walk to the Fort corner", Vector2(-60, -240), false, 300],
	["First Ride", "Take a car to Dadar market", Vector2(-240, 0), true, 800],
	["Delivery", "Drive the parcel to Dharavi", Vector2(-420, 240), true, 1500],
	["Sea Breeze", "Drive back to the Colaba coast", Vector2(0, 120), true, 2000]]

func _ready() -> void:
	super()
	var b := CylinderMesh.new()
	b.top_radius = 2.0
	b.bottom_radius = 2.0
	b.height = 30
	var glow := _glow(Color(1, 0.8, 0.1), 1.5)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color.a = 0.3
	beacon = _mesh(self, b, Vector3.ZERO, glow)
	_spawn("taxi", Vector3(-1.6, 0, 14), PI, false)
	_spawn("sedan-sports", Vector3(3.5, 0, 18), 0, false)
	var kinds := ["taxi", "sedan", "suv", "van", "truck", "police", "taxi", "hatchback-sports"]
	for i in 12:
		var north := i % 2 == 0
		_spawn(kinds[i % 8], Vector3(-60.0 * (i % 4) + (-3.0 if north else 3.0), 0, -90.0 + i * 17.0), PI if north else 0.0, true)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		money = cfg.get_value("p", "money", money)
		level = cfg.get_value("p", "level", level)
		mission = cfg.get_value("p", "mission", 0)
		bag = cfg.get_value("p", "bag", bag)
		gift_day = cfg.get_value("p", "gift", "")
		player.position = cfg.get_value("p", "pos", player.position)

func _spawn(kind: String, pos: Vector3, heading: float, traffic: bool) -> void:
	var body_node := AnimatableBody3D.new()
	body_node.sync_to_physics = false
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/cars/%s.obj" % kind)
	mi.scale = Vector3.ONE * 1.5
	body_node.add_child(mi)
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(2.1, 1.4, 4.0)
	cs.shape = s
	cs.position.y = 0.9
	body_node.add_child(cs)
	body_node.position = pos
	body_node.rotation.y = heading
	add_child(body_node)
	cars.append({"node": body_node, "speed": 0.0, "traffic": traffic})

func _physics_process(dt: float) -> void:
	if driving.is_empty():
		_foot(dt)
	else:
		_drive(dt)
	_traffic(dt)
	_mission()

func _drive(dt: float) -> void:
	var car: AnimatableBody3D = driving.node
	var input := move_vec
	if input == Vector2.ZERO:
		input = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var target := -input.y * (22.0 if input.y < 0 else 7.0)
	var rate := 18.0 if absf(target) < absf(driving.speed) else 9.0
	driving.speed = move_toward(driving.speed, target, rate * dt)
	car.rotation.y -= input.x * 1.8 * dt * clampf(driving.speed / 8.0, -1.0, 1.0)
	var step: Vector3 = car.basis.z * driving.speed * dt
	if _blocked(car, step):
		driving.speed = 0.0
	else:
		car.position += step
	car.position.x = clampf(car.position.x, -1955.0, 30.0)
	car.position.z = clampf(car.position.z, -995.0, 995.0)
	car.position.y = height(car.position.x, car.position.z)
	player.position = car.position
	yaw = lerp_angle(yaw, car.rotation.y + PI, 4.0 * dt)
	cam_pivot.position = car.position + Vector3(0, 2.4, 0)
	cam_pivot.rotation = Vector3(-0.3, yaw, 0)

# probe the car's footprint where it is about to be
func _blocked(car: AnimatableBody3D, step: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(1.9, 0.7, 3.8)
	q.shape = s
	q.transform = Transform3D(car.basis, car.position + step + Vector3(0, 1.3, 0))
	q.exclude = [car.get_rid(), player.get_rid()]
	q.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _traffic(dt: float) -> void:
	for c in cars:
		if not c.traffic:
			continue
		var n: AnimatableBody3D = c.node
		var fwd: Vector3 = n.basis.z
		var ahead := player.position - n.position
		var stop := ahead.dot(fwd) > 0 and ahead.dot(fwd) < 7 and absf(ahead.dot(n.basis.x)) < 2
		for o in cars:
			var d: Vector3 = o.node.position - n.position
			if o.node != n and d.dot(fwd) > 0 and d.dot(fwd) < 7 and absf(d.dot(n.basis.x)) < 2:
				stop = true
		c.speed = move_toward(c.speed, 0.0 if stop else 8.0, 14.0 * dt)
		n.position += fwd * c.speed * dt
		n.position.y = height(n.position.x, n.position.z)
		# recycle cars left far away onto a lane near the player
		if n.position.distance_to(player.position) > 160.0:
			var north := randf() < 0.5
			var road_x := clampf(roundf(player.position.x / 60.0) * 60.0 + randi_range(-1, 1) * 60.0, -900.0, 0.0)
			n.position = Vector3(road_x + (-3.0 if north else 3.0), 0, player.position.z + randf_range(70, 140) * (1.0 if north else -1.0))
			n.rotation.y = PI if north else 0.0

func _toggle_car() -> void:
	if driving.is_empty():
		for c in cars:
			if c.node.position.distance_to(player.position) < 4.5:
				driving = c
				c.traffic = false
				c.speed = 0.0
				body.visible = false
				player.process_mode = Node.PROCESS_MODE_DISABLED
				return
		toast = "Stand next to a car"
	elif absf(driving.speed) < 4.0:
		var car: Node3D = driving.node
		player.process_mode = Node.PROCESS_MODE_INHERIT
		player.position = car.position + car.basis.x * 2.4 + Vector3(0, 0.3, 0)
		player.velocity = Vector3.ZERO
		body.visible = true
		driving = {}

func _mission() -> void:
	if mission >= MISSIONS.size():
		mission_title = "All missions done"
		mission_text = "Explore the city"
		mission_dist = ""
		beacon.visible = false
		return
	var m_: Array = MISSIONS[mission]
	var goal: Vector2 = m_[2]
	var dist := Vector2(player.position.x, player.position.z).distance_to(goal)
	beacon.position = Vector3(goal.x, height(goal.x, goal.y) + 15, goal.y)
	mission_title = m_[0]
	mission_text = m_[1]
	mission_dist = "%d m" % dist
	if dist < 6.0 and (not m_[3] or not driving.is_empty()):
		money += m_[4]
		level += 1
		mission += 1
		toast = "+₹%d" % m_[4]
		save_game()

func save_game() -> void:
	var cfg := ConfigFile.new()
	for pair in [["money", money], ["level", level], ["mission", mission], ["pos", player.position + Vector3(0, 0.3, 0)], ["bag", bag], ["gift", gift_day]]:
		cfg.set_value("p", pair[0], pair[1])
	cfg.save(SAVE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if player:
			save_game()

# ---- on-screen buttons and menus ----
var panel := ""
var bag := {"Vada Pav": 1, "Chai": 1, "Ammo": 12}
var gift_day := ""
var gun: MeshInstance3D
var reset_armed := false
var traffic_on := true

func _press(at: Vector2) -> bool:
	var s: Vector2 = get_viewport().get_visible_rect().size
	if panel != "":
		var rows := _rows()
		for i in rows.size():
			if _row_rect(i, s).has_point(at):
				rows[i][1].call()
				return true
		panel = ""
		reset_armed = false
		return true
	var buttons := [
		[Vector2(45, 230), func(): panel = "Bag"],
		[Vector2(45, 304), func(): panel = "Shop"],
		[Vector2(45, 378), func(): panel = "Gift"],
		[Vector2(s.x - 45, 34), func(): panel = "Settings"],
		[Vector2(s.x - 70, s.y - 75), shoot],
		[Vector2(s.x - 190, s.y - 115), punch],
		[Vector2(s.x - 55, s.y - 250), _toggle_car],
		[Vector2(s.x - 125, s.y - 200), jump]]
	for b in buttons:
		if at.distance_to(b[0]) < 44:
			toast = ""
			b[1].call()
			return true
	return false

func jump() -> void:
	if driving.is_empty() and player.is_on_floor():
		player.velocity.y = 4.2
		lock = 0.0

func shoot() -> void:
	if not driving.is_empty() or not player.is_on_floor():
		return
	if bag["Ammo"] <= 0:
		toast = "No ammo - buy in Shop"
		return
	bag["Ammo"] -= 1
	toast = "Ammo %d" % bag["Ammo"]
	body.rotation.y = yaw
	lock = 0.45
	lock_anim = "shoot"
	if gun == null:
		var hand := BoneAttachment3D.new()
		var sk: Skeleton3D = body.find_child("Skeleton3D", true, false)
		sk.add_child(hand)
		hand.bone_name = sk.get_bone_name(maxi(0, sk.find_bone("DEF-hand_R")))
		gun = _box(hand, Vector3(0.04, 0.2, 0.07), Vector3(0, -0.1, 0.02), m(Color(0.03, 0.03, 0.03), 0.3))
	var fwd := Vector3(0, 0, -1).rotated(Vector3.UP, yaw)
	var tracer := _box(self, Vector3(0.03, 0.03, 14), player.position + Vector3(0, 1.4, 0) + fwd * 8.0, _glow(Color(1, 0.8, 0.3), 4.0))
	tracer.rotation.y = yaw
	get_tree().create_timer(0.06).timeout.connect(tracer.queue_free)
	for n in get_children():
		if n.has_method("panic") and n.position.distance_to(player.position) < 30.0:
			n.panic(player.position)

func _eat(item: String, gain: float) -> void:
	if bag[item] > 0 and sp < 100.0:
		bag[item] -= 1
		sp = minf(100.0, sp + gain)

func _buy(item: String, price: int, count: int) -> void:
	if money < price:
		toast = "Not enough money"
		return
	money -= price
	if item == "Taxi":
		var side := Vector3(3.5, 0, 0).rotated(Vector3.UP, yaw)
		_spawn("taxi", player.position + side, yaw + PI, false)
		panel = ""
	else:
		bag[item] += count
	save_game()

func _claim() -> void:
	var today := Time.get_date_string_from_system()
	if gift_day != today:
		gift_day = today
		money += 500
		save_game()

func _option(what: String) -> void:
	match what:
		"menu":
			set("menu", true)
			panel = ""
		"shadows":
			for l in find_children("*", "DirectionalLight3D", false, false):
				l.shadow_enabled = not l.shadow_enabled
		"quality":
			get_viewport().scaling_3d_scale = 0.6 if get_viewport().scaling_3d_scale > 0.7 else 0.85
		"traffic":
			traffic_on = not traffic_on
			for c in cars:
				if c.traffic:
					c.node.visible = traffic_on
					c.node.process_mode = Node.PROCESS_MODE_INHERIT if traffic_on else Node.PROCESS_MODE_DISABLED
		"save":
			save_game()
			panel = ""
		"reset":
			if not reset_armed:
				reset_armed = true
				return
			DirAccess.remove_absolute(SAVE)
			get_tree().reload_current_scene()

func _rows() -> Array:
	match panel:
		"Bag":
			return [["Eat Vada Pav (%d)" % bag["Vada Pav"], _eat.bind("Vada Pav", 50.0)],
				["Drink Chai (%d)" % bag["Chai"], _eat.bind("Chai", 25.0)],
				["Ammo: %d" % bag["Ammo"], func(): pass]]
		"Shop":
			return [["Vada Pav  ₹30", _buy.bind("Vada Pav", 30, 1)], ["Chai  ₹15", _buy.bind("Chai", 15, 1)],
				["12 Ammo  ₹100", _buy.bind("Ammo", 100, 12)], ["Call a Taxi  ₹200", _buy.bind("Taxi", 200, 1)]]
		"Gift":
			var done := gift_day == Time.get_date_string_from_system()
			return [["Come back tomorrow" if done else "Claim daily ₹500", _claim]]
		"Settings":
			return [["Shadows on / off", _option.bind("shadows")], ["Graphics low / high", _option.bind("quality")],
				["Traffic on / off", _option.bind("traffic")], ["Save game", _option.bind("save")], ["Main menu", _option.bind("menu")],
				["Tap again to erase save" if reset_armed else "New game", _option.bind("reset")]]
	return []

func _row_rect(i: int, s: Vector2) -> Rect2:
	return Rect2(s.x / 2 - 180, 130 + i * 62, 360, 52)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch and ev.pressed and not show_map and _press(ev.position):
		return
	if panel == "":
		super(ev)

func _draw_hud(c: Control) -> void:
	super(c)
	if toast != "":
		c.draw_string(ThemeDB.fallback_font, Vector2(c.size.x / 2 - 100, 100), toast, HORIZONTAL_ALIGNMENT_CENTER, 200, 22, Color(1, 0.85, 0.2))
	if panel != "":
		var rows := _rows()
		c.draw_rect(Rect2(c.size.x / 2 - 200, 70, 400, 80 + rows.size() * 62), Color(0.04, 0.04, 0.06, 0.93))
		c.draw_string(ThemeDB.fallback_font, Vector2(c.size.x / 2 - 180, 108), panel + "   (tap outside to close)", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 0.8, 0.1))
		for i in rows.size():
			var r := _row_rect(i, c.size)
			c.draw_rect(r, Color(0.3, 0.2, 0.55))
			c.draw_string(ThemeDB.fallback_font, r.position + Vector2(16, 33), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	if mission >= MISSIONS.size():
		return
	var goal: Vector2 = MISSIONS[mission][2]
	var off := ((goal - Vector2(player.position.x, player.position.z)) / 1.3).rotated(yaw).limit_length(76)
	if show_map:
		var side := c.size.y - 40.0
		c.draw_circle(Vector2((c.size.x - side) / 2, 20) + _uv(goal.x, goal.y) * side, 9, Color(1, 0.8, 0.1))
	else:
		c.draw_circle(Vector2(100, 100) + off, 7, Color(1, 0.8, 0.1))

# ---- Kenney CC0 buildings and trees (near), simple facades far away ----
var kit := {}   # [path, cell] -> [Transform3D]
const KIT_RANGE := 260.0

func _kit_put(path: String, pos: Vector3, size: Vector3) -> void:
	var key := [path, Vector2i(floori(pos.x / 180.0), floori(pos.z / 180.0))]
	if not kit.has(key):
		kit[key] = []
	var box: AABB = load(path).get_aabb()
	var s := size / box.size
	var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	kit[key].append(Transform3D(Basis.from_scale(s), pos - foot * s))

func _building(cx: float, cz: float, w: float, d: float, h: float, col: Color, glass: bool) -> void:
	if glass and height(cx, cz) <= 0.5:
		_kit_put("res://assets/sky/building-skyscraper-%s.obj" % "abcde"[rng.randi() % 5], Vector3(cx, 0, cz), Vector3(w, h, d))
		put("tower_far", Vector3(cx, h / 2, cz), Vector3(w, h, d), Color(col.r, col.g, col.b, 0.0))
		_solid(Vector3(cx, h / 2, cz), Vector3(w, h, d))
		lots.append(Rect2(cx - w / 2, cz - d / 2, w, d))
		return
	if district(cx, cz) == "Dharavi" or height(cx, cz) > 0.5:
		super(cx, cz, w, d, h, col, glass)
		return
	var area := district(cx, cz)
	var model := "kit/building-%s" % "abcdefgh"[rng.randi() % 8]
	if area == "Bandra" or (area == "Dadar" and rng.randf() < 0.3):
		model = "house/building-type-%s" % "abcdefghij"[rng.randi() % 10]
		h = rng.randf_range(6, 10)
	elif area == "Industrial Area":
		model = "factory/building-%s" % "abcdef"[rng.randi() % 6]
	_kit_put("res://assets/%s.obj" % model, Vector3(cx, 0, cz), Vector3(w, h, d))
	put("tower_far", Vector3(cx, h / 2, cz), Vector3(w, h, d), col)
	_solid(Vector3(cx, h / 2, cz), Vector3(w, h, d))
	lots.append(Rect2(cx - w / 2, cz - d / 2, w, d))

func put(kind: String, pos: Vector3, size: Vector3, col: Color) -> void:
	if kind == "trunk":
		return
	if kind == "leaf":
		var tree := "palmDetailedShort" if pos.x > -200 else "oak"
		_kit_put("res://assets/tree/tree_%s.obj" % tree, Vector3(pos.x, height(pos.x, pos.z), pos.z), Vector3(3.5, 6.0, 3.5))
		return
	super(kind, pos, size, col)

func _commit_batches() -> void:
	var far: Array = []
	for key in batches.keys():
		if key[0] == "tower_far":
			far.append([key, batches[key]])
			batches.erase(key)
	super()
	# same facade material as the other towers, shown only beyond KIT_RANGE
	for f in far:
		batches = {["tower", f[0][1]]: f[1]}
		super()
		var mi: MultiMeshInstance3D = get_child(get_child_count() - 1)
		mi.visibility_range_begin = KIT_RANGE
		mi.visibility_range_end = 700.0
	for key in kit:
		var centre := Vector3((key[1].x + 0.5) * 180.0, 0, (key[1].y + 0.5) * 180.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = load(key[0])
		mm.instance_count = kit[key].size()
		for i in kit[key].size():
			var t: Transform3D = kit[key][i]
			t.origin -= centre
			mm.set_instance_transform(i, t)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = centre
		mi.visibility_range_end = KIT_RANGE
		add_child(mi)

# ---- third-person controller ----
var lock := 0.0        # punch / landing time left
var lock_anim := ""
var was_air := false

func _foot(dt: float) -> void:
	var input := move_vec
	if input == Vector2.ZERO:
		input = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var push := input.length()
	var target := 0.0
	if push > 0.12:
		target = 1.6 if push < 0.55 else (3.6 if push < 0.95 else 6.0)
	if target > 4.8 and sp < 1.0:
		target = 3.6
	sp = clampf(sp + (-9.0 if target > 4.8 else 6.0) * dt, 0.0, 100.0)
	if lock > 0.0 and lock_anim == "punch":
		target = 0.0
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, yaw).normalized()
	var flat := Vector3(player.velocity.x, 0, player.velocity.z)
	flat = flat.move_toward(dir * target, (12.0 if target > 0.0 else 18.0) * dt)
	player.velocity = Vector3(flat.x, player.velocity.y - 11.0 * dt, flat.z)
	player.floor_snap_length = 0.4
	player.move_and_slide()
	player.position.x = clampf(player.position.x, -1955.0, 30.0)
	player.position.z = clampf(player.position.z, -995.0, 995.0)
	var speed := flat.length()
	if speed > 0.2:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-flat.x, -flat.z), 1.0 - exp(-12.0 * dt))
		if look_id < 0 and input.y < -0.3:
			yaw = lerp_angle(yaw, body.rotation.y, 1.2 * dt)
	var air := not player.is_on_floor()
	if was_air and not air and speed < 1.0:
		lock = 0.3
		lock_anim = "land"
	was_air = air
	lock -= dt
	var want := "idle"
	var rate := 1.0
	if air:
		want = "jump"
	elif lock > 0.0:
		want = lock_anim
	elif speed > 4.8:
		want = "sprint"
		rate = speed / 6.0
	elif speed > 2.4:
		want = "jog"
		rate = speed / 3.6
	elif speed > 0.2:
		want = "walk"
		rate = speed / 1.5
	if anim:
		if anim.current_animation != want:
			if not want in ["land", "punch", "shoot"]:
				anim.get_animation(want).loop_mode = Animation.LOOP_LINEAR
			anim.play(want, 0.2)
		anim.speed_scale = rate
	var cam: Camera3D = cam_pivot.find_children("*", "Camera3D", true, false)[0]
	cam.fov = lerpf(cam.fov, 64.0 if speed > 4.8 else 55.0, 4.0 * dt)
	cam_pivot.position = cam_pivot.position.lerp(player.position + Vector3(0, 1.55, 0), 1.0 - exp(-18.0 * dt))
	if cam_pivot.position.distance_to(player.position) > 6.0:
		cam_pivot.position = player.position + Vector3(0, 1.55, 0)
	cam_pivot.rotation = Vector3(pitch, yaw, 0)

func punch() -> void:
	if driving.is_empty() and player.is_on_floor():
		lock = 0.55
		lock_anim = "punch"
