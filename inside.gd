extends "res://day.gd"
# every city building can be entered: its rooms are generated when you walk in
const BASE := Vector3(0, 200, 0)
# room type -> [furniture model, width in metres, x, z, turn] with x,z in -1..1 of the room
const ROOMS := {
	"Living Room": [["rugRectangle", 2.6, 0, 0, 0], ["loungeSofa", 2.2, 0, -0.75, 0], ["tableCoffee", 1.1, 0, -0.1, 0], ["cabinetTelevision", 1.6, 0, 0.8, 2], ["televisionModern", 1.1, 0, 0.8, 2], ["lampRoundFloor", 0.4, -0.8, -0.75, 0], ["pottedPlant", 0.5, 0.8, 0.75, 0]],
	"Bedroom": [["bedDouble", 1.9, -0.35, -0.55, 0], ["cabinetBed", 0.6, 0.35, -0.8, 0], ["bookcaseOpen", 1.0, 0.75, 0.75, 2], ["rugRectangle", 1.8, -0.2, 0.25, 0]],
	"Kitchen": [["kitchenFridge", 0.9, -0.75, -0.75, 0], ["kitchenStove", 0.9, -0.25, -0.8, 0], ["kitchenSink", 0.9, 0.2, -0.8, 0], ["kitchenCabinet", 0.9, 0.65, -0.8, 0], ["table", 1.4, 0, 0.25, 0], ["chair", 0.5, -0.5, 0.25, 1], ["chair", 0.5, 0.5, 0.25, 3]],
	"Bathroom": [["bathtub", 1.8, -0.4, -0.7, 0], ["toilet", 0.6, 0.6, -0.75, 0], ["bathroomSink", 0.7, 0.75, 0.2, 3], ["shower", 1.0, -0.7, 0.65, 0]],
	"Office": [["desk", 1.5, -0.45, -0.55, 0], ["computerScreen", 0.6, -0.45, -0.6, 0], ["chairDesk", 0.7, -0.45, -0.2, 2], ["desk", 1.5, 0.45, -0.55, 0], ["computerScreen", 0.6, 0.45, -0.6, 0], ["chairDesk", 0.7, 0.45, -0.2, 2], ["bookcaseOpen", 1.0, 0, 0.8, 2]],
	"Store Room": [["cardboardBoxClosed", 1.0, -0.6, -0.6, 0], ["cardboardBoxClosed", 1.0, -0.15, -0.65, 1], ["cardboardBoxClosed", 1.2, 0.6, -0.5, 0], ["cardboardBoxClosed", 0.8, 0.5, 0.6, 1], ["bookcaseOpen", 1.2, -0.7, 0.6, 1]]}
var cells := {}             # 60 m cell -> [[Rect2, height]]
var house: Node3D           # the interior currently built
var here: Array = []        # [Rect2, height] of that building
var level_no := 0
var door_out := Vector3.ZERO
var nearby: Array = []

func _building(cx: float, cz: float, w: float, d: float, h: float, col: Color, glass: bool) -> void:
	var before := lots.size()
	super(cx, cz, w, d, h, col, glass)
	if lots.size() > before:
		var key := Vector2i(floori(cx / 60.0), floori(cz / 60.0))
		if not cells.has(key):
			cells[key] = []
		cells[key].append([lots.back(), h])

func _find_door() -> Array:
	if floor_no >= 0 or not driving.is_empty() or player.position.y > 100.0:
		return []
	var p := Vector2(player.position.x, player.position.z)
	var k := Vector2i(floori(p.x / 60.0), floori(p.y / 60.0))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for b in cells.get(k + Vector2i(dx, dz), []):
				if b[0].grow(2.2).has_point(p):
					return b
	return []

func _floors() -> int:
	return clampi(roundi(here[1] / 3.2), 1, 7)

func _kind() -> String:
	var c: Vector2 = here[0].get_center()
	var area := district(c.x, c.y) if not house else district_of(c)
	if area == "Industrial Area":
		return "factory"
	if area == "Bandra Kurla" or (area == "Fort" and here[1] > 14.0):
		return "office"
	return "home"

func district_of(c: Vector2) -> String:
	var y := player.position.y
	player.position.y = 0.0
	var area := district(c.x, c.y)
	player.position.y = y
	return area

func _plan(floor_i: int) -> Array:
	match _kind():
		"factory": return ["Store Room", "Store Room", "Office", "Store Room"]
		"office": return ["Office", "Office", "Living Room" if floor_i == 0 else "Office", "Bathroom"]
	var plan := ["Living Room", "Kitchen", "Bedroom", "Bathroom"]
	var r := RandomNumberGenerator.new()
	r.seed = hash([here[0].position, floor_i])
	if r.randf() < 0.5:
		plan = ["Living Room", "Bedroom", "Bedroom", "Kitchen"] if r.randf() < 0.5 else ["Living Room", "Office", "Bedroom", "Bathroom"]
	return plan

func _furnish(id: String, width: float, at: Vector3, turn: int) -> void:
	var mesh: Mesh = load("res://assets/furniture/%s.obj" % id)
	var box := mesh.get_aabb()
	var k := width / maxf(box.size.x, 0.01)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var basis := Basis(Vector3.UP, turn * PI / 2).scaled(Vector3.ONE * k)
	var lift := 0.7 if id in ["televisionModern", "computerScreen"] else 0.0
	mi.transform = Transform3D(basis, at - basis * Vector3(box.get_center().x, box.position.y, box.get_center().z) + Vector3(0, lift, 0))
	house.add_child(mi)

func _slab(size: Vector3, pos: Vector3, mat: Material) -> void:
	_box(house, size, pos, mat, true)

func build(floor_i: int) -> void:
	if house:
		house.free()
	house = Node3D.new()
	add_child(house)
	level_no = floor_i
	var r: Rect2 = here[0]
	var w := clampf(r.size.x, 10.0, 18.0)
	var d := clampf(r.size.y, 10.0, 18.0)
	var seed_col := absf(fmod(r.position.x * 0.013 + r.position.y * 0.021 + floor_i * 0.17, 1.0))
	var wall_m := m(Color.from_hsv(seed_col, 0.18, 0.82), 0.9)
	var floor_m := m(Color(0.33, 0.2, 0.1) if _kind() == "home" else Color(0.32, 0.33, 0.35), 0.5)
	var o := BASE
	_slab(Vector3(w, 0.4, d), o + Vector3(0, -0.2, 0), floor_m)
	_slab(Vector3(w, 0.2, d), o + Vector3(0, 3.3, 0), m(Color(0.9, 0.9, 0.88), 0.9))
	for s in [-1.0, 1.0]:
		_slab(Vector3(0.3, 3.2, d), o + Vector3(s * w / 2, 1.6, 0), wall_m)
		_slab(Vector3(w, 3.2, 0.3), o + Vector3(0, 1.6, s * d / 2), wall_m)
		# inner walls with a 2 m doorway in each half
		for t in [-1.0, 1.0]:
			var long_x := w / 2 - 2.0
			var long_z := d / 2 - 2.0
			_slab(Vector3(long_x, 3.2, 0.15), o + Vector3(s * (w / 2 - long_x / 2), 1.6, 0), wall_m) if t > 0 else _slab(Vector3(0.15, 3.2, long_z), o + Vector3(0, 1.6, s * (d / 2 - long_z / 2)), wall_m)
	_box(house, Vector3(1.6, 2.4, 0.1), o + Vector3(0, 1.2, d / 2 - 0.2), m(Color(0.3, 0.15, 0.06), 0.5))
	var light := OmniLight3D.new()
	light.position = o + Vector3(0, 2.8, 0)
	light.omni_range = maxf(w, d)
	light.light_color = Color(1.0, 0.9, 0.75)
	house.add_child(light)
	var plan := _plan(floor_i)
	var spots := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	for i in 4:
		var c: Vector2 = spots[i]
		var mid := o + Vector3(c.x * w / 4, 0, c.y * d / 4)
		for f in ROOMS[plan[i]]:
			_furnish(f[0], f[1], mid + Vector3(f[2] * (w / 4 - 0.9), 0, f[3] * (d / 4 - 0.7)), f[4])
		var tag := Label3D.new()
		tag.text = plan[i]
		tag.font_size = 72
		tag.pixel_size = 0.004
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position = mid + Vector3(0, 2.6, 0)
		house.add_child(tag)

func _stand(floor_i: int) -> void:
	build(floor_i)
	var d := clampf(here[0].size.y, 10.0, 18.0)
	player.position = BASE + Vector3(0, 0.1, d / 2 - 1.6)
	player.velocity = Vector3.ZERO
	body.rotation.y = 0.0
	yaw = 0.0
	pitch = -0.35
	cam_pivot.position = player.position + Vector3(0, 1.55, 0)
	panel = ""

func enter(b: Array) -> void:
	here = b
	door_out = player.position
	wanted = 0
	get_tree().call_group("cops", "queue_free")
	_stand(0)

func leave() -> void:
	panel = ""
	player.position = door_out + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	cam_pivot.position = player.position + Vector3(0, 1.55, 0)
	house.queue_free()
	house = null

func save_game() -> void:
	if house == null:
		super()
		return
	var at := player.position
	player.position = door_out
	super()
	player.position = at

func district(x: float, z: float) -> String:
	if house and player.position.y > 150.0:
		return "Floor %d of %d" % [level_no + 1, _floors()]
	return super(x, z)

func _rows() -> Array:
	if panel != "Rooms":
		return super()
	var rows: Array = []
	for i in _floors():
		rows.append(["Floor %d" % (i + 1), _stand.bind(i)])
	rows.append(["Exit to street", leave])
	return rows

func _button(s: Vector2) -> Rect2:
	return Rect2(s.x / 2 - 90, s.y - 130, 180, 60)

func _press(at: Vector2) -> bool:
	var s: Vector2 = get_viewport().get_visible_rect().size
	if panel == "" and _button(s).has_point(at):
		if house:
			panel = "Rooms"
			return true
		if not nearby.is_empty():
			enter(nearby)
			return true
	return super(at)

func _physics_process(dt: float) -> void:
	super(dt)
	if house and player.position.y < 150.0:  # respawned outside
		house.queue_free()
		house = null
	nearby = [] if house else _find_door()
	if house:
		var arm: SpringArm3D = cam_pivot.find_children("*", "SpringArm3D", true, false)[0]
		arm.spring_length = minf(arm.spring_length, 2.0)

func _draw_hud(c: Control) -> void:
	super(c)
	if menu or panel != "" or (house == null and nearby.is_empty()):
		return
	var r := _button(c.size)
	c.draw_rect(r, Color(0.15, 0.45, 0.75))
	c.draw_string(ThemeDB.fallback_font, r.position + Vector2(0, 38), "FLOORS / EXIT" if house else "ENTER BUILDING", HORIZONTAL_ALIGNMENT_CENTER, 180, 19)
