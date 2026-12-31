extends "res://main.gd"

var tools := {}
var money := 500
var level := 1
var hp := 100.0
var sp := 100.0
var mission_title := "Mission"
var mission_text := ""
var mission_dist := ""
var mats := {}

func _ready() -> void:
	rng.seed = 11
	Engine.max_fps = 60
	_environment()
	_ground()
	_city()
	for m in tools:
		var mi := MeshInstance3D.new()
		mi.mesh = tools[m].commit()
		mi.material_override = m
		add_child(mi)
	_player()
	_hoodie()
	_hud()
	_npcs()
	_hill_houses()

# main.gd moves rain every frame
func _physics_process(dt: float) -> void:
	if rain == null:
		rain = GPUParticles3D.new()
		add_child(rain)
		rain.emitting = false
	super(dt)
	player.position.x = clamp(player.position.x, -955.0, 30.0)
	player.position.z = clamp(player.position.z, -495.0, 495.0)

func _environment() -> void:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.3, 0.5, 0.85)
	sky.sky_horizon_color = Color(0.85, 0.85, 0.88)
	sky.ground_horizon_color = Color(0.6, 0.6, 0.62)
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true
	e.fog_light_color = Color(0.75, 0.78, 0.85)
	e.fog_density = 0.0012
	e.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	sun.light_color = Color(1, 0.88, 0.7)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 30
	add_child(sun)

func m(c: Color, rough := 0.8, textured := false) -> StandardMaterial3D:
	var key := "%s%s%s" % [c, rough, textured]
	if not mats.has(key):
		if textured:
			mats[key] = _pbr(c, rough - 0.2, rough + 0.1, 0.3)
		else:
			var s := StandardMaterial3D.new()
			s.albedo_color = c
			s.roughness = rough
			mats[key] = s
	return mats[key]

func add(mesh: Mesh, pos: Vector3, mat: Material, basis := Basis.IDENTITY) -> void:
	if not tools.has(mat):
		tools[mat] = SurfaceTool.new()
	tools[mat].append_from(mesh, 0, Transform3D(basis, pos))

func b(size: Vector3, pos: Vector3, mat: Material, rz := 0.0) -> void:
	var x := BoxMesh.new()
	x.size = size
	add(x, pos, mat, Basis(Vector3.BACK, rz))

func cy(r: float, h: float, pos: Vector3, mat: Material, top := -1.0, basis := Basis.IDENTITY) -> void:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0 else top
	c.height = h
	c.radial_segments = 10
	c.rings = 1
	add(c, pos, mat, basis)

func ball(r: float, pos: Vector3, mat: Material, stretch := Vector3.ONE) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = 10
	s.rings = 5
	add(s, pos, mat, Basis.from_scale(stretch))

func wall(size: Vector3, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.position = pos
	sb.add_child(cs)
	add_child(sb)

func text(t: String, pos: Vector3, size: int, col: Color, ry := 0.0, parent: Node = self) -> void:
	var l := Label3D.new()
	l.text = t
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = col
	l.position = pos
	l.rotation.y = ry
	parent.add_child(l)

func car(p: Vector3, paint: Color, top: Color, plate: String, low := 1.0) -> void:
	var body_m := m(paint, 0.15)
	b(Vector3(1.8, 0.55 * low, 4.2), p + Vector3(0, 0.65, 0), body_m)
	b(Vector3(1.55, 0.55 * low, 2.0), p + Vector3(0, 1.15 * low + 0.05, 0.1), m(Color(0.06, 0.08, 0.1), 0.05))
	b(Vector3(1.6, 0.1, 1.7), p + Vector3(0, 1.45 * low + 0.05, 0.1), m(top, 0.15))
	for x in [-0.85, 0.85]:
		for z in [-1.35, 1.35]:
			cy(0.38, 0.28, p + Vector3(x, 0.38, z), m(Color(0.03, 0.03, 0.03), 0.7), -1.0, Basis(Vector3.BACK, PI / 2))
	for x in [-0.6, 0.6]:
		b(Vector3(0.4, 0.14, 0.05), p + Vector3(x, 0.78, 2.11), m(Color(0.8, 0.02, 0.02), 0.2))
	b(Vector3(0.75, 0.2, 0.03), p + Vector3(0, 0.62, 2.12), m(Color(0.95, 0.75, 0.1)))
	text(plate, p + Vector3(0, 0.62, 2.15), 32, Color.BLACK)
	wall(Vector3(1.8, 1.4, 4.2), p + Vector3(0, 0.7, 0))

func palm(p: Vector3) -> void:
	cy(0.22, 7.0, p + Vector3(0, 3.5, 0), m(Color(0.35, 0.27, 0.18), 0.9, true), 0.14)
	for i in 9:
		var basis := Basis(Vector3.UP, i * TAU / 9) * Basis(Vector3.RIGHT, 0.35)
		var leaf := PrismMesh.new()
		leaf.size = Vector3(0.8, 3.0, 0.04)
		add(leaf, p + Vector3(0, 7, 0) + basis * Vector3(0, -0.1, -1.5), m(Color(0.12, 0.3, 0.07)), basis * Basis(Vector3.RIGHT, -PI / 2))

func window_grid(x0: float, y0: float, z: float, cols: int, rows: int, dx: float, dy: float) -> void:
	for i in cols:
		for j in rows:
			var p := Vector3(x0 + i * dx, y0 + j * dy, z)
			b(Vector3(0.85, 1.3, 0.1), p, m(Color(0.09, 0.11, 0.16), 0.1))
			b(Vector3(1.1, 0.18, 0.3), p + Vector3(0, 0.8, 0), m(Color(0.9, 0.87, 0.8)))

func _city() -> void:
	var stone := m(Color(0.68, 0.56, 0.4), 0.85, true)
	var cream := m(Color(0.72, 0.68, 0.62), 0.8, true)
	var dome := m(Color(0.55, 0.12, 0.1), 0.5)
	var dark := m(Color(0.12, 0.09, 0.07))
	# Gateway of India
	var gx := 17.0
	var gz := -46.0
	for s in [-1.0, 1.0]:
		b(Vector3(5, 11, 6), Vector3(gx + s * 5.5, 5.5, gz), stone)
		b(Vector3(2.2, 5, 0.1), Vector3(gx + s * 5.5, 2.8, gz + 3.05), dark)
		b(Vector3(3.6, 1.0, 1), Vector3(gx + s * 2.1, 8.3, gz + 2.4), stone, -s * 0.65)
		for o in [3.4, 7.6]:
			cy(0.6, 4, Vector3(gx + s * o, 13.5, gz + 2.3), stone)
			ball(0.75, Vector3(gx + s * o, 15.7, gz + 2.3), stone, Vector3(1, 1.2, 1))
	b(Vector3(16.6, 2.6, 6.4), Vector3(gx, 10.2, gz), stone)
	b(Vector3(17, 0.4, 6.8), Vector3(gx, 11.6, gz), cream)
	# Taj hotel
	b(Vector3(20, 14, 6), Vector3(-19, 7, -38), cream)
	b(Vector3(20.4, 0.5, 6.4), Vector3(-19, 14.2, -38), dome)
	window_grid(-28.0, 2.0, -34.95, 13, 5, 1.5, 2.5)
	for x in [-29.0, -9.0, -19.0]:
		var big := 2.0 if x == -19.0 else 1.0
		cy(1.2 * big, 2.0 * big, Vector3(x, 14 + big, -38), cream)
		ball(1.4 * big, Vector3(x, 14 + 2.2 * big, -38), dome, Vector3(1, 1.25, 1))
		cy(0.1, 1.5, Vector3(x, 14 + 4.2 * big, -38), dark)
	# footpaths, lane marks, kerbs
	for s in [-1.0, 1.0]:
		b(Vector3(4, 0.2, 70), Vector3(s * 9.2, 0.1, -8), m(Color(0.45, 0.4, 0.37), 0.8, true))
		for i in 45:
			b(Vector3(0.25, 0.25, 1.0), Vector3(s * 7.1, 0.12, 20 - i * 1.2), m(Color(0.95, 0.75, 0.05)) if i % 2 == 0 else dark)
	for i in 20:
		b(Vector3(0.14, 0.01, 1.8), Vector3(-0.9, 0.01, 18 - i * 3.0), m(Color(0.85, 0.85, 0.82), 0.3))
	for i in 7:
		palm(Vector3(-9.5, 0, 6 - i * 6.5))
		ball(1.8, Vector3(-13, 3.5, 3 - i * 6.0), m(Color(0.1, 0.24, 0.06), 0.9, true))
	for z in [-6.0, -20.0, -32.0]:
		cy(0.1, 6, Vector3(8, 3, z), dark)
		b(Vector3(1.4, 0.1, 0.1), Vector3(8, 5.8, z), dark)
		for x in [7.3, 8.7]:
			ball(0.25, Vector3(x, 5.6, z), m(Color(1, 0.9, 0.65), 0.2))
	# billboard and umbrella stall
	for x in [-10.2, -6.8]:
		cy(0.08, 3, Vector3(x, 1.5, -5), dark)
	b(Vector3(4.4, 2.2, 0.15), Vector3(-8.5, 3.8, -5), m(Color(0.88, 0.9, 0.94)))
	text("MUMBAI\nCity of Dreams", Vector3(-8.5, 3.8, -4.9), 120, Color(0.15, 0.2, 0.45))
	cy(1.4, 0.6, Vector3(-8, 2.4, 0), m(Color(0.95, 0.4, 0.05)), 0.05)
	cy(0.05, 2.2, Vector3(-8, 1.1, 0), dark)
	b(Vector3(1.6, 0.9, 1.0), Vector3(-8, 0.65, 0), m(Color(0.4, 0.22, 0.1), 0.8, true))
	# vehicles
	car(Vector3(-4.2, 0, 1.5), Color(0.02, 0.02, 0.02), Color(0.95, 0.72, 0.03), "MH 01 BT 2406")
	car(Vector3(2.8, 0, -1), Color(0.65, 0.02, 0.02), Color(0.65, 0.02, 0.02), "MH 01 AR 7777", 0.85)
	car(Vector3(0.6, 0, -12), Color(0.85, 0.86, 0.88), Color(0.85, 0.86, 0.88), "MH 02 CD 1180")
	var red := m(Color(0.7, 0.04, 0.03), 0.3)
	b(Vector3(2.6, 2.7, 8), Vector3(5.5, 1.9, -17), red)
	b(Vector3(2.65, 1.0, 7.4), Vector3(5.5, 2.3, -17), m(Color(0.07, 0.09, 0.12), 0.05))
	for z in [-19.5, -14.5]:
		cy(0.55, 2.7, Vector3(5.5, 0.55, z), dark, -1.0, Basis(Vector3.BACK, PI / 2))
	text("Mumbai CST", Vector3(5.5, 3.0, -12.95), 80, Color(1, 0.7, 0.1))
	wall(Vector3(2.6, 3, 8), Vector3(5.5, 1.5, -17))

func _hoodie() -> void:
	if anim:
		return
	var black := m(Color(0.025, 0.025, 0.03), 0.9)
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		if not (mi.mesh is CapsuleMesh and mi.position.y > 1.6):
			mi.material_override = black
	text("♛\nMUMBAI", Vector3(0, 1.3, 0.225), 34, Color(0.65, 0.3, 1.0), 0.0, body)

func _hud() -> void:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(c)
	c.draw.connect(_draw_hud.bind(c))
	c.resized.connect(c.queue_redraw)

func _draw_hud(c: Control) -> void:
	var f := ThemeDB.fallback_font
	var s := c.size
	var bg := Color(0.05, 0.05, 0.07, 0.65)
	var write := func(p: Vector2, t: String, n := 20, col := Color.WHITE): c.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, n, col)
	var button := func(p: Vector2, r: float, t: String):
		c.draw_circle(p, r, bg)
		c.draw_arc(p, r, 0, TAU, 32, Color(1, 1, 1, 0.4), 2)
		write.call(p + Vector2(-r * 0.7, 6), t, 17)
	c.draw_circle(Vector2(100, 100), 82, Color(0.25, 0.27, 0.3, 0.85))
	c.draw_line(Vector2(100, 25), Vector2(100, 175), Color(0.75, 0.75, 0.75), 14)
	c.draw_line(Vector2(30, 70), Vector2(170, 130), Color(0.6, 0.6, 0.6), 8)
	c.draw_arc(Vector2(100, 100), 82, 0, TAU, 48, Color(0.55, 0.3, 0.95), 5)
	c.draw_colored_polygon(PackedVector2Array([Vector2(100, 86), Vector2(110, 112), Vector2(90, 112)]), Color(0.2, 0.7, 1))
	write.call(Vector2(200, 36), "Lv. %d" % level, 24)
	for i in 2:
		c.draw_rect(Rect2(200, 44 + i * 28, 180, 22), Color(0.8, 0.1, 0.15) if i == 0 else Color(0.1, 0.45, 0.8))
		write.call(Vector2(208, 62 + i * 28), "%s  %d / 100" % [["HP", "SP"][i], [hp, sp][i]], 17)
	c.draw_rect(Rect2(s.x - 400, 14, 180, 40), bg)
	write.call(Vector2(s.x - 385, 42), "₹ %d" % money)
	c.draw_rect(Rect2(s.x - 205, 14, 110, 40), bg)
	write.call(Vector2(s.x - 190, 42), "◆ 250", 20, Color(0.3, 0.8, 1))
	button.call(Vector2(s.x - 45, 34), 25, "SET")
	c.draw_rect(Rect2(s.x - 290, 74, 275, 86), bg)
	write.call(Vector2(s.x - 275, 100), mission_title, 20, Color(1, 0.8, 0.1))
	write.call(Vector2(s.x - 275, 126), mission_text, 17)
	write.call(Vector2(s.x - 275, 150), mission_dist, 17)
	for i in 3:
		button.call(Vector2(45, 230 + i * 74), 32, ["Bag", "Shop", "Gift"][i])
	button.call(Vector2(130, s.y - 140), 85, "")
	c.draw_circle(Vector2(130, s.y - 140), 34, Color(0.8, 0.8, 0.8, 0.6))
	button.call(Vector2(s.x - 190, s.y - 115), 50, "PUNCH")
	button.call(Vector2(s.x - 70, s.y - 75), 34, "GUN")
	button.call(Vector2(s.x - 55, s.y - 250), 34, "CAR")
	button.call(Vector2(s.x - 125, s.y - 200), 34, "JUMP")
	c.draw_rect(Rect2(s.x / 2 - 150, s.y - 48, 300, 34), bg)
	write.call(Vector2(s.x / 2 - 135, s.y - 25), "Location: Mumbai, Maharashtra", 18, Color(1, 0.8, 0.1))

func _npcs() -> void:
	for i in 14:
		var n := preload("res://npc.gd").new()
		n.model_path = "res://models/npc%d.glb" % (i % 6)
		n.lane = (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(7.9, 10.6)
		n.position = Vector3(n.lane, 0.2, 6.0 - i * 2.6)
		n.player = player
		add_child(n)

# ---- terrain ----
const AL := preload("res://asset_library.gd")
const SEA := -1.2
# hill road control points: x, height, z
var road := [Vector3(-6, 0, -22), Vector3(-34, 0, -22), Vector3(-58, 6, -40), Vector3(-82, 11.5, -26), Vector3(-90, 15, 10), Vector3(-80, 18, 42)]
var hills := FastNoiseLite.new()

func _road_info(x: float, z: float) -> Vector2:
	var best := Vector2(1e9, 0)  # distance, road height
	var p := Vector2(x, z)
	for i in road.size() - 1:
		var a := Vector2(road[i].x, road[i].z)
		var d := Vector2(road[i + 1].x, road[i + 1].z) - a
		var t: float = clamp((p - a).dot(d) / d.length_squared(), 0.0, 1.0)
		var dist := p.distance_to(a + d * t)
		if dist < best.x:
			best = Vector2(dist, lerp(road[i].y, road[i + 1].y, t))
	return best

func height(x: float, z: float) -> float:
	var west := smoothstep(32.0, 90.0, -x)
	var north := smoothstep(58.0, 120.0, -z)
	var south := smoothstep(50.0, 90.0, z)
	var rise: float = max(west, max(north, south * 0.6))
	var h := rise * (15.0 + hills.get_noise_2d(x, z) * 14.0)
	h = lerp(h, -4.0, smoothstep(24.0, 40.0, x + hills.get_noise_2d(z, 0) * 5.0))  # coastline
	var r := _road_info(x, z)
	return lerp(r.y, h, smoothstep(5.0, 16.0, r.x))

func _ground() -> void:
	hills.seed = 4
	hills.frequency = 0.025
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec3 w; varying vec3 wn;
void vertex(){ w = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; wn = NORMAL; }
void fragment(){
	float n = texture(noise, w.xz*0.11).r;
	float f = texture(noise, w.xz*0.9).r;
	vec3 c = mix(vec3(0.07,0.11,0.03), vec3(0.16,0.14,0.06), n);
	c = mix(c, vec3(0.17,0.15,0.13), smoothstep(0.16,0.32,1.0-wn.y));
	c = mix(c, vec3(0.45,0.34,0.19), 1.0-smoothstep(-0.9,-0.2,w.y));
	c = mix(c, vec3(0.2,0.17,0.15), COLOR.g);
	c = mix(c, vec3(0.045), smoothstep(0.4,0.6,COLOR.r));
	ALBEDO = c*(0.7+f*0.6);
	ROUGHNESS = 0.92;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("noise", _noise_tex(0.03))
	for cx in 6:
		for cz in 6:
			_chunk(-130.0 + cx * 36.0, -130.0 + cz * 36.0, mat)
	var sea := PlaneMesh.new()
	sea.size = Vector2(300, 320)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.05, 0.2, 0.27)
	water.roughness = 0.12
	water.normal_enabled = true
	water.normal_texture = _noise_tex(0.05, true)
	water.uv1_scale = Vector3(30, 30, 1)
	_mesh(self, sea, Vector3(174, SEA, -20), water)

# 36 m chunk, 2 m cells; separate meshes so off-screen ground is culled
func _chunk(x0: float, z0: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 19:
		for i in 19:
			var x := x0 + i * 2.0
			var z := z0 + j * 2.0
			var paved := 1.0 if x > -32.0 and x < 24.0 and z > -56.0 and z < 40.0 else 0.0
			var asphalt := 1.0 if (absf(x) <= 7.0 and paved > 0.0) or _road_info(x, z).x < 4.0 else 0.0
			st.set_color(Color(asphalt, paved, 0))
			st.set_normal(Vector3(height(x - 1, z) - height(x + 1, z), 2.0, height(x, z - 1) - height(x, z + 1)).normalized())
			st.add_vertex(Vector3(x, height(x, z), z))
	for j in 18:
		for i in 18:
			var k := j * 19 + i
			for v in [k, k + 1, k + 19, k + 1, k + 20, k + 19]:
				st.add_index(v)
	var mesh := st.commit()
	var mi := _mesh(self, mesh, Vector3.ZERO, mat)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	mi.add_child(sb)

func _hill_houses() -> void:
	var stone := _pbr(Color(0.4, 0.37, 0.33), 0.7, 0.95)
	for i in range(1, road.size() - 1):
		var a: Vector3 = road[i]
		var b2: Vector3 = road[i + 1]
		var side := (b2 - a).cross(Vector3.UP).normalized()
		for k in 2:
			var p := a.lerp(b2, 0.25 + 0.5 * k) + side * (13.0 if k == 0 else -13.0)
			var top := -100.0
			var low := 100.0
			for dx in [-6, 0, 6]:
				for dz in [-6, 0, 6]:
					top = max(top, height(p.x + dx, p.z + dz))
					low = min(low, height(p.x + dx, p.z + dz))
			if _road_info(p.x, p.z).x < 10.0:
				continue
			# retaining plinth so the house sits level on the slope
			_box(self, Vector3(11, top - low + 0.4, 11), Vector3(p.x, (top + low) / 2.0, p.z), stone, true)
			AL.spawn(self, "building_chawl_yellow" if k == 0 else "building_chawl_blue", Vector3(p.x, top + 0.2, p.z), rng.randi_range(0, 3) * PI / 2)
