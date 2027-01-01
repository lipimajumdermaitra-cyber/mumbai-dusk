extends "res://life.gd"
# lakeside resort rebuilt from the reference photo
const SITE := Rect2(-1320, -120, 240, 240)
const C := Vector3(-1200, 0, 40)   # centre of the curved hotel
var stone_mat: ShaderMaterial

func _building(cx: float, cz: float, w: float, d: float, h: float, col: Color, glass: bool) -> void:
	if not SITE.has_point(Vector2(cx, cz)):
		super(cx, cz, w, d, h, col, glass)

func put(kind: String, pos: Vector3, size: Vector3, col: Color) -> void:
	if not SITE.grow(-3).has_point(Vector2(pos.x, pos.z)):
		super(kind, pos, size, col)

func _ready() -> void:
	super()
	_resort()

func _facade() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform float night = 0.25;
varying vec3 p; varying vec3 n; varying vec3 s;
void vertex(){
	s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	p = (VERTEX + 0.5) * s; n = NORMAL;
}
void fragment(){
	float u = abs(n.x) > 0.5 ? p.z : p.x;
	vec2 f = fract(vec2(u/2.6, p.y/3.3));
	float win = step(0.27,f.x)*step(f.x,0.73)*step(0.22,f.y)*step(f.y,0.8);
	if (p.y > s.y - 6.6 || p.y < 6.6) win = step(0.18,f.x)*step(f.x,0.82)*step(0.1,f.y)*step(f.y, 0.62 + 0.3*sqrt(max(0.0, 1.0 - pow((f.x-0.5)/0.32, 2.0))));
	win *= 1.0 - step(0.5, abs(n.y));
	vec3 c = vec3(0.55,0.40,0.24);
	c *= 1.0 - 0.25*step(fract(p.y/13.2), 0.035);
	float lit = step(0.83, fract(sin(dot(floor(vec2(u/2.6,p.y/3.3)), vec2(12.9,78.2)))*43758.5));
	ALBEDO = mix(c, vec3(0.05,0.045,0.04), win);
	ROUGHNESS = mix(0.85, 0.12, win);
	EMISSION = vec3(1.0,0.65,0.25) * win * lit * night;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return mat

# unit box scaled to size, so the facade shader knows its real dimensions
func _block(size: Vector3, pos: Vector3, mat: Material, ry := 0.0, solid := false) -> void:
	var mi := _mesh(self, BoxMesh.new(), pos, mat)
	mi.basis = Basis(Vector3.UP, ry) * Basis.from_scale(size)
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		sb.position = pos
		sb.rotation.y = ry
		add_child(sb)

func _cone(r: float, top: float, h: float, pos: Vector3, mat: Material, seg := 4) -> void:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = top
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	_mesh(self, c, pos, mat).rotation.y = PI / 4 if seg == 4 else 0.0

func _arc(radius: float, deg: float) -> Vector3:
	var a := deg_to_rad(deg)
	return C + Vector3(sin(a) * radius, 0, -cos(a) * radius)

func _many(mesh: Mesh, mat: Material, list: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)

func _resort() -> void:
	stone_mat = _facade()
	var trim := m(Color(0.66, 0.52, 0.34), 0.8)
	var roof := m(Color(0.22, 0.12, 0.07), 0.6)
	var gold := m(Color(0.85, 0.62, 0.2), 0.25)
	var red := m(Color(0.5, 0.07, 0.07), 0.9)
	var flowers: Array = []
	# curved, stepped hotel wings
	for i in range(-6, 7):
		if i == 0:
			continue
		var deg := i * 11.0
		var h := 58.0 if absi(i) <= 2 else (52.0 if absi(i) <= 4 else 44.0)
		var p := _arc(92, deg)
		var ry := -deg_to_rad(deg)
		_block(Vector3(19, h, 17), p + Vector3(0, h / 2, 0), stone_mat, ry, true)
		_block(Vector3(20, 1.2, 18), p + Vector3(0, h + 0.6, 0), trim, ry)
		for k in 6:
			var at := p + Basis(Vector3.UP, ry) * Vector3(-7.5 + k * 3.0, h + 1.8, 7.5)
			flowers.append(Transform3D(Basis.from_scale(Vector3.ONE * 1.3), at))
	# central tower with arched crown, two-tier roof and finial
	var t := _arc(94, 0)
	_block(Vector3(24, 78, 21), t + Vector3(0, 39, 0), stone_mat, 0.0, true)
	_block(Vector3(27, 1.5, 24), t + Vector3(0, 78.7, 0), trim)
	_block(Vector3(20, 9, 18), t + Vector3(0, 84, 0), stone_mat)
	_cone(19, 8, 6, t + Vector3(0, 91.5, 0), roof)
	_cone(9, 0.5, 6, t + Vector3(0, 97.5, 0), roof)
	_cyl(self, 1.4, 1.4, 4, t + Vector3(0, 102, 0), trim)
	_cyl(self, 0.15, 0.15, 5, t + Vector3(0, 106, 0), gold)
	var orb := SphereMesh.new()
	orb.radius = 1.1
	orb.height = 2.2
	_mesh(self, orb, t + Vector3(0, 108.5, 0), _glow(Color(1, 0.75, 0.3), 1.5))
	# arcade podium, terrace tables and umbrellas
	var umbrellas: Array = []
	for i in range(-12, 13):
		var deg := i * 6.0
		var ry := -deg_to_rad(deg)
		_block(Vector3(8.4, 7, 9), _arc(77, deg) + Vector3(0, 3.5, 0), stone_mat, ry, true)
		_block(Vector3(8.6, 0.6, 10), _arc(77, deg) + Vector3(0, 7.3, 0), trim, ry)
		umbrellas.append(Transform3D(Basis.IDENTITY, _arc(75, deg + 2) + Vector3(0, 9.4, 0)))
		umbrellas.append(Transform3D(Basis.IDENTITY, _arc(68, deg - 1) + Vector3(0, 2.3, 0)))
	var um := CylinderMesh.new()
	um.top_radius = 0.1
	um.bottom_radius = 1.4
	um.height = 0.6
	um.radial_segments = 8
	_many(um, m(Color(0.8, 0.72, 0.6), 0.9), umbrellas)
	var bush := SphereMesh.new()
	bush.radius = 0.7
	bush.height = 1.1
	bush.radial_segments = 6
	bush.rings = 3
	for i in 130:
		var at := Vector3(rng.randf_range(-1300, -1100), 0.4, rng.randf_range(45, 110))
		if absf(at.x - C.x) > 12 and at.distance_to(C) > 62:
			flowers.append(Transform3D(Basis.IDENTITY, at))
	_many(bush, red, flowers)
	_lake(trim, roof)
	_palms()
	# gold name sign
	var sign_at := Vector3(-1112, 0, 30)
	_block(Vector3(7, 2, 4), sign_at + Vector3(0, 1, 0), trim, -0.4, true)
	_block(Vector3(5, 20, 1.4), sign_at + Vector3(0, 12, 0), gold, -0.4)
	text("M\nA\nR\nI\nN\nA", sign_at + Basis(Vector3.UP, -0.4) * Vector3(0, 12, 0.8), 500, Color(0.2, 0.1, 0.02), -0.4)

func _lake(trim: Material, roof: Material) -> void:
	var lake := C + Vector3(0, 0, -12)
	_cone(47, 47, 0.7, lake + Vector3(0, 0.35, 0), trim, 48)
	var water := m(Color(0.03, 0.09, 0.11), 0.04)
	water.metallic = 0.3
	_cone(45, 45, 0.2, lake + Vector3(0, 0.72, 0), water, 48)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 46
	cyl.height = 3
	cs.shape = cyl
	sb.add_child(cs)
	sb.position = lake + Vector3(0, 1.5, 0)
	add_child(sb)
	# dancing fountain jets in two arcs
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled;
void vertex(){
	float k = 0.65 + 0.35*sin(TIME*2.2 + MODEL_MATRIX[3].x*0.22);
	VERTEX.y = (VERTEX.y + 0.5)*k - 0.5;
}
void fragment(){ ALBEDO = vec3(0.9,0.95,1.0); ALPHA = 0.55; }"""
	var jet := ShaderMaterial.new()
	jet.shader = sh
	var jets: Array = []
	for i in 34:
		var a := deg_to_rad(-55.0 + i * 3.3)
		var h := 5.0 + 9.0 * cos(a)
		jets.append(Transform3D(Basis.from_scale(Vector3(1, h, 1)), lake + Vector3(sin(a) * 30, 0.8 + h / 2, -cos(a) * 26)))
	for i in 12:
		jets.append(Transform3D(Basis.from_scale(Vector3(1, 5, 1)), lake + Vector3(-34 + i * 1.3, 3.3, 14 - i * 1.5)))
	var spray := CylinderMesh.new()
	spray.top_radius = 0.08
	spray.bottom_radius = 0.3
	spray.height = 1
	spray.radial_segments = 6
	_many(spray, jet, jets)
	# lakeside pavilion
	var pv := lake + Vector3(-14, 0, 48)
	_block(Vector3(16, 4.5, 11), pv + Vector3(0, 2.25, 0), stone_mat, 0.0, true)
	_cone(14, 5, 3, pv + Vector3(0, 6, 0), roof)
	_cone(6, 0.2, 2, pv + Vector3(0, 8.5, 0), roof)

func _palms() -> void:
	var path := "res://assets/tree/tree_palmDetailedShort.obj"
	var mesh: Mesh = load(path)
	var box := mesh.get_aabb()
	var list: Array = []
	for i in 140:
		var at := Vector3(rng.randf_range(-1314, -1086), 0, rng.randf_range(-20, 114))
		if at.distance_to(C + Vector3(0, 0, -12)) < 53 or (at.distance_to(C) > 68 and at.distance_to(C) < 105 and at.z < 20):
			continue
		var s := rng.randf_range(7, 11) / box.size.y
		list.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), at - Vector3(0, box.position.y * s, 0)))
	_many(mesh, m(Color(0.09, 0.2, 0.05), 0.9), list)

# no traffic or pedestrians through the resort grounds
func _traffic(dt: float) -> void:
	super(dt)
	for c in cars:
		if c.traffic and SITE.has_point(Vector2(c.node.position.x, c.node.position.z)):
			c.node.position.z = 150.0 if c.node.position.z > 0 else -150.0
	for p in get_tree().get_nodes_in_group("people"):
		p.visible = not SITE.has_point(Vector2(p.position.x, p.position.z))

func district(x: float, z: float) -> String:
	return "Marina Resort" if SITE.has_point(Vector2(x, z)) else super(x, z)

func visit() -> void:
	if not driving.is_empty():
		driving.speed = 0.0
		_toggle_car()
	player.position = Vector3(-1200, 0.3, 108)
	player.velocity = Vector3.ZERO
	yaw = 0.0
	pitch = 0.22
	cam_pivot.position = player.position + Vector3(0, 1.55, 0)

func _unhandled_input(ev: InputEvent) -> void:
	if menu and ev is InputEventScreenTouch and ev.pressed and Rect2(70, 530, 340, 56).has_point(ev.position):
		menu = false
		visit()
		return
	super(ev)

func _draw_hud(c: Control) -> void:
	super(c)
	if menu:
		c.draw_rect(Rect2(70, 530, 340, 56), Color(0.75, 0.55, 0.15))
		c.draw_string(ThemeDB.fallback_font, Vector2(88, 566), "VISIT THE RESORT", HORIZONTAL_ALIGNMENT_LEFT, -1, 22)

# warm, hazy evening light around the resort, as in the photo
func _process(dt: float) -> void:
	super(dt)
	var near := 1.0 - smoothstep(180.0, 320.0, player.position.distance_to(C))
	env.tonemap_exposure = lerpf(1.05, 0.62, near)
	env.fog_light_color = Color(0.75, 0.78, 0.85).lerp(Color(0.82, 0.62, 0.42), near)
	env.ambient_light_energy = lerpf(0.8, 0.6, near)
