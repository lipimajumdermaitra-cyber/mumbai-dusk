extends "res://resort.gd"
# day/night cycle, place checklist with waypoints, walk-in resort floors
const DAY_SECONDS := 480.0
const PLACES := [["Resort Lobby", Vector2(-1200, -28)], ["Resort Rooftop", Vector2(-1200, -28)], ["Gateway of India", Vector2(17, -38)],
	["Fort Corner", Vector2(-60, -240)], ["Dharavi", Vector2(-450, 300)], ["Bandra", Vector2(-1502, -502)], ["Industrial Area", Vector2(-1502, 598)]]
const FLOORS := ["Lobby", "Restaurant", "Game Lounge", "Guest Rooms", "Spa & Pool", "Rooftop", "Exit"]
const DOOR := Vector3(-1200, 0.3, -28)
const UP := 200.0
var hour := 16.0
var done: Array = []
var target := -1
var floor_no := -1          # -1 outside
var sun: DirectionalLight3D
var shaders: Array = []
var lamps: Array = []

func _ready() -> void:
	super()
	sun = find_children("*", "DirectionalLight3D", false, false)[0]
	for n in get_children():
		if n is MeshInstance3D or n is MultiMeshInstance3D:
			var mat: Material = n.material_override
			if mat is ShaderMaterial and not mat in shaders:
				shaders.append(mat)
	for i in 6:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.4)
		l.omni_range = 11.0
		add_child(l)
		lamps.append(l)
	_door()
	for i in 5:
		_floor(i)
	_rails()
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		done = cfg.get_value("p", "done", [])
		hour = cfg.get_value("p", "hour", hour)

func _door() -> void:
	var at := Vector3(-1200, 0, -32.2)
	_box(self, Vector3(6, 4.6, 0.3), at + Vector3(0, 2.3, 0), _glow(Color(1.0, 0.75, 0.4), 1.2))
	for x in [-3.3, 0.0, 3.3]:
		_box(self, Vector3(0.35, 5.0, 0.5), at + Vector3(x, 2.5, 0.1), m(Color(0.45, 0.3, 0.12), 0.3))
	text("GRAND ENTRANCE", at + Vector3(0, 5.6, 0.3), 220, Color(1, 0.8, 0.35))

# one furnished room per floor, stacked high above the hotel
func _floor(i: int) -> void:
	var o := Vector3(-1200, UP + i * 12.0, -54)
	var floors := [Color(0.55, 0.45, 0.32), Color(0.25, 0.12, 0.07), Color(0.12, 0.05, 0.14), Color(0.3, 0.22, 0.16), Color(0.5, 0.6, 0.62)]
	var wall_m := m(Color(0.75, 0.66, 0.5), 0.8)
	var wood := m(Color(0.3, 0.16, 0.07), 0.45)
	var white := m(Color(0.85, 0.85, 0.82), 0.6)
	var gold := m(Color(0.8, 0.6, 0.2), 0.25)
	_box(self, Vector3(36, 1, 26), o + Vector3(0, -0.5, 0), m(floors[i], 0.25), true)
	_box(self, Vector3(36, 0.5, 26), o + Vector3(0, 7.25, 0), wall_m, true)
	for s in [-1.0, 1.0]:
		_box(self, Vector3(1, 7, 26), o + Vector3(s * 18.5, 3.5, 0), wall_m, true)
		_box(self, Vector3(36, 7, 1), o + Vector3(0, 3.5, s * 13.5), wall_m, true)
	for x in [-12.0, 0.0, 12.0]:
		_box(self, Vector3(5, 0.1, 2), o + Vector3(x, 6.95, 0), _glow(Color(1, 0.9, 0.7), 1.6))
		for z in [-12.6, 12.6]:
			_cyl(self, 0.45, 0.45, 7, o + Vector3(x + 6, 3.5, z), gold)
	_box(self, Vector3(4, 4.5, 0.3), o + Vector3(0, 2.25, 12.9), gold)
	text("LIFT - " + FLOORS[i].to_upper(), o + Vector3(0, 5.4, 12.6), 200, Color(0.15, 0.08, 0.02), PI)
	for k in 8:
		var p := o + Vector3(-12 + (k % 4) * 8.0, 0, -7.0 + (k / 4) * 8.0)
		match i:
			0:  # sofas, reception, planters
				_box(self, Vector3(3, 0.6, 1.2), p + Vector3(0, 0.3, 0), m(Color(0.4, 0.05, 0.08), 0.7), true)
				_box(self, Vector3(3, 0.9, 0.3), p + Vector3(0, 0.9, -0.5), m(Color(0.4, 0.05, 0.08), 0.7))
				if k == 1:
					_box(self, Vector3(9, 1.2, 1.4), o + Vector3(0, 0.6, -11), wood, true)
			1:  # dining tables and chairs
				_cyl(self, 1.1, 1.1, 0.1, p + Vector3(0, 0.95, 0), white)
				_cyl(self, 0.12, 0.3, 0.9, p + Vector3(0, 0.45, 0), wood)
				for x in [-1.6, 1.6]:
					_box(self, Vector3(0.6, 0.5, 0.6), p + Vector3(x, 0.25, 0), wood, true)
					_box(self, Vector3(0.12, 0.9, 0.6), p + Vector3(x * 1.2, 0.9, 0), wood)
			2:  # arcade cabinets and pool tables
				if k < 4:
					_box(self, Vector3(1.2, 2.2, 1), p + Vector3(0, 1.1, -3), m(Color(0.08, 0.08, 0.12), 0.3), true)
					_box(self, Vector3(0.9, 0.7, 0.05), p + Vector3(0, 1.6, -2.47), _glow(Color.from_hsv(k * 0.23, 0.8, 1), 2.0))
				else:
					_box(self, Vector3(3.6, 0.9, 2), p + Vector3(0, 0.45, 0), wood, true)
					_box(self, Vector3(3.3, 0.06, 1.7), p + Vector3(0, 0.93, 0), m(Color(0.02, 0.3, 0.12), 0.9))
			3:  # beds with side lamps
				_box(self, Vector3(2.6, 0.7, 3.6), p + Vector3(0, 0.35, 0), white, true)
				_box(self, Vector3(2.8, 1.5, 0.25), p + Vector3(0, 0.75, -1.9), wood)
				_box(self, Vector3(2.62, 0.08, 1.8), p + Vector3(0, 0.73, 0.8), m(Color(0.1, 0.2, 0.45), 0.8))
				_box(self, Vector3(0.4, 0.5, 0.4), p + Vector3(1.9, 1.0, -1.5), _glow(Color(1, 0.7, 0.3), 1.5))
			4:  # pool and loungers
				if k == 0:
					_box(self, Vector3(20, 0.15, 9), o + Vector3(0, 0.08, -2), m(Color(0.02, 0.35, 0.5), 0.03))
				if k < 4:
					_box(self, Vector3(1, 0.4, 2.4), p + Vector3(0, 0.3, 15.5), white, true)

# open-air rooftop on top of a hotel wing, with a railing so nobody falls
func _roof_point() -> Vector3:
	return _arc(92, 33) + Vector3(0, 53.6, 0)

func _rails() -> void:
	var c := _roof_point()
	var turn := Basis(Vector3.UP, -deg_to_rad(33.0))
	for r in [[Vector3(0, 0, 8.6), Vector3(19, 1.3, 0.3)], [Vector3(0, 0, -8.6), Vector3(19, 1.3, 0.3)], [Vector3(9.6, 0, 0), Vector3(0.3, 1.3, 17)], [Vector3(-9.6, 0, 0), Vector3(0.3, 1.3, 17)]]:
		var at: Vector3 = c + turn * r[0] + Vector3(0, 1.0, 0)
		var mi := _box(self, r[1], at, m(Color(0.8, 0.6, 0.2), 0.3), true)
		mi.rotation.y = turn.get_euler().y

func go_floor(i: int) -> void:
	panel = ""
	wanted = 0
	get_tree().call_group("cops", "queue_free")
	floor_no = i if i < 6 else -1
	if i == 6:
		player.position = DOOR
	elif i == 5:
		player.position = _roof_point() + Vector3(0, 0.6, 0)
		_tick(1)
	else:
		player.position = Vector3(-1200, UP + i * 12.0 + 0.2, -46)
		_tick(0)
	player.velocity = Vector3.ZERO
	yaw = 0.0
	pitch = -0.15
	cam_pivot.position = player.position + Vector3(0, 1.55, 0)

func _near_lift() -> bool:
	if not driving.is_empty():
		return false
	if floor_no < 0:
		return player.position.distance_to(DOOR) < 7.0
	var p := _roof_point() if floor_no == 5 else Vector3(-1200, UP + floor_no * 12.0, -44)
	return player.position.distance_to(p) < 9.0

func _tick(i: int) -> void:
	if not i in done:
		done.append(i)
		money += 250
		toast = "%s done  +₹250" % PLACES[i][0]
		if target == i:
			target = -1
		save_game()

func _rows() -> Array:
	var rows: Array = []
	if panel == "Lift":
		for i in FLOORS.size():
			rows.append([FLOORS[i], go_floor.bind(i)])
		return rows
	if panel == "Checklist":
		for i in PLACES.size():
			var mark := "[x] " if i in done else ("> " if i == target else "[  ] ")
			rows.append([mark + PLACES[i][0], func():
				target = i
				panel = ""])
		return rows
	return super()

func _press(at: Vector2) -> bool:
	var s: Vector2 = get_viewport().get_visible_rect().size
	if panel == "":
		if at.distance_to(Vector2(230, 130)) < 40:
			panel = "Checklist"
			return true
		if _near_lift() and Rect2(s.x / 2 - 90, s.y - 130, 180, 60).has_point(at):
			panel = "Lift"
			return true
	return super(at)

func save_game() -> void:
	var at := player.position
	if floor_no >= 0:
		player.position = DOOR
	super()
	player.position = at
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	cfg.set_value("p", "done", done)
	cfg.set_value("p", "hour", hour)
	cfg.save(SAVE)

func district(x: float, z: float) -> String:
	if player and player.position.y > 150.0:
		return "Resort " + FLOORS[clampi(floor_no, 0, 5)]
	return super(x, z)

func _physics_process(dt: float) -> void:
	super(dt)
	if menu:
		return
	if floor_no >= 0 and floor_no < 5 and player.position.y < 150.0:
		floor_no = -1  # respawned outside
	if floor_no == 5 and player.position.y < 40.0:
		floor_no = -1
	var here := Vector2(player.position.x, player.position.z)
	for i in range(2, PLACES.size()):
		if here.distance_to(PLACES[i][1]) < 12.0:
			_tick(i)

func _process(dt: float) -> void:
	super(dt)
	if not menu:
		hour = fmod(hour + dt * 24.0 / DAY_SECONDS, 24.0)
	var elev := sin((hour - 6.0) / 12.0 * PI)          # -1 midnight, 1 noon
	var day := smoothstep(-0.08, 0.35, elev)
	var gold := 1.0 - smoothstep(0.05, 0.55, absf(elev - 0.12))
	var night := 1.0 - smoothstep(-0.1, 0.18, elev)
	sun.rotation_degrees = Vector3(-maxf(8.0, elev * 70.0) if elev > -0.1 else -45.0, 90.0 - (hour - 6.0) * 15.0, 0)
	sun.light_color = Color(1.0, 0.95, 0.88).lerp(Color(1.0, 0.55, 0.22), gold).lerp(Color(0.5, 0.62, 1.0), night)
	sun.light_energy = lerpf(0.16, 1.25, day)
	var sky: ProceduralSkyMaterial = env.sky.sky_material
	sky.sky_top_color = Color(0.015, 0.02, 0.07).lerp(Color(0.25, 0.47, 0.85), day).lerp(Color(0.28, 0.25, 0.5), gold)
	sky.sky_horizon_color = Color(0.04, 0.06, 0.13).lerp(Color(0.78, 0.83, 0.9), day).lerp(Color(1.0, 0.55, 0.25), gold)
	sky.ground_horizon_color = sky.sky_horizon_color.darkened(0.3)
	sky.sky_cover_modulate = Color(1, 1, 1).lerp(Color(1.0, 0.7, 0.5), gold).darkened(night * 0.9)
	env.fog_light_color = sky.sky_horizon_color
	env.ambient_light_energy = lerpf(0.55, 0.8, day)
	env.tonemap_exposure = 1.0
	if player.position.y > 150.0:
		env.ambient_light_energy = 1.1
		sun.light_energy = 0.2
	for mat in shaders:
		mat.set_shader_parameter("night", night * 1.4)
	# light only the street lamps closest to the player
	var cx := floorf(player.position.x / 60.0) * 60.0 + 7.8
	var cz := roundf(player.position.z / 60.0) * 60.0
	for i in lamps.size():
		var at := Vector3(cx - 0.6 + (i % 2) * 60.0, 0, cz - 60.0 + (i / 2) * 60.0 + 25.0)
		lamps[i].position = Vector3(at.x, height(at.x, at.z) + 5.6, at.z)
		lamps[i].light_energy = night * 3.0
		lamps[i].visible = night > 0.02

func _draw_hud(c: Control) -> void:
	super(c)
	if menu:
		return
	var f := ThemeDB.fallback_font
	c.draw_circle(Vector2(230, 130), 30, Color(0.05, 0.05, 0.07, 0.75))
	c.draw_string(f, Vector2(212, 136), "%d/%d" % [done.size(), PLACES.size()], HORIZONTAL_ALIGNMENT_CENTER, 36, 17, Color(1, 0.85, 0.2))
	c.draw_string(f, Vector2(c.size.x / 2 - 40, 32), "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60)], HORIZONTAL_ALIGNMENT_CENTER, 80, 22)
	if target >= 0:
		var goal: Vector2 = PLACES[target][1]
		var off := goal - Vector2(player.position.x, player.position.z)
		var side := c.size.y - 40.0
		if show_map:
			c.draw_circle(Vector2((c.size.x - side) / 2, 20) + _uv(goal.x, goal.y) * side, 9, Color(0.2, 1, 0.4))
		else:
			c.draw_circle(Vector2(100, 100) + (off / 1.3).rotated(yaw).limit_length(76), 7, Color(0.2, 1, 0.4))
		c.draw_string(f, Vector2(c.size.x / 2 - 150, 60), "%s  %d m" % [PLACES[target][0], off.length()], HORIZONTAL_ALIGNMENT_CENTER, 300, 17, Color(0.4, 1, 0.5))
	if _near_lift() and panel == "":
		var r := Rect2(c.size.x / 2 - 90, c.size.y - 130, 180, 60)
		c.draw_rect(r, Color(0.75, 0.55, 0.15))
		c.draw_string(f, r.position + Vector2(0, 38), "ENTER / LIFT", HORIZONTAL_ALIGNMENT_CENTER, 180, 22)
