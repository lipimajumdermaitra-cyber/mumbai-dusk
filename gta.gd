extends "res://city.gd"
# 1 km x 1 km: x -960..40, z -500..500. Roads every 60 m.
var lots: Array = []        # [Rect2, height] for map
var batches := {}           # [kind, cell] -> [[Transform3D, Color]]
var bodies := {}
var map_tex: ImageTexture
var hud: Control
var show_map := false

func district(x: float, z: float) -> String:
	if x < -620 and z < -100: return "Malabar Hill"
	if x < -600 and z > 180: return "Industrial Area"
	if x < -300 and z > 100: return "Dharavi"
	if x > -360 and z > 160: return "Bandra Kurla"
	if z < -200: return "Fort"
	if x > -120: return "Colaba"
	if x < -960: return "Industrial Area" if z > 300 else "Bandra"
	return "Dadar"

func height(x: float, z: float) -> float:
	var rise := smoothstep(600.0, 820.0, -x) * smoothstep(60.0, 260.0, -z)
	var h := rise * (30.0 + hills.get_noise_2d(x, z) * 6.0)
	return lerp(h, -5.0, smoothstep(34.0, 46.0, x))

func _ground() -> void:
	hills.seed = 4
	hills.frequency = 0.008
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec3 w;
void vertex(){ w = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 d = abs(mod(w.xz + 30.0, 60.0) - 30.0);
	float n = texture(noise, w.xz*0.05).r;
	float f = texture(noise, w.xz*0.6).r;
	float near = min(d.x, d.y);
	vec3 c = mix(vec3(0.09,0.12,0.05), vec3(0.2,0.17,0.11), n);
	float r = 0.95;
	if (near < 9.0) { c = vec3(0.25,0.23,0.21) * (0.85 + 0.15*step(0.08, fract(w.x*0.8))*step(0.08, fract(w.z*0.8))); r = 0.85; }
	if (near < 6.0) {
		c = vec3(0.045) + n*0.025; r = 0.78;
		bool ns = d.x < d.y;
		float along = ns ? w.z : w.x;
		float across = ns ? d.x : d.y;
		float other = ns ? d.y : d.x;
		if (other > 10.0 && across < 0.12 && fract(along/6.0) < 0.5) c = vec3(0.65,0.5,0.08);
		if (other > 10.0 && abs(across-5.5) < 0.08) c = vec3(0.6);
		if (other > 6.5 && other < 9.5 && fract(across*0.9) < 0.5) c = vec3(0.62);
	}
	if (w.x > -1320.0 && w.x < -1080.0 && abs(w.z) < 120.0) {
		float lawn = step(0.5, texture(noise, w.xz*0.012).r);
		c = mix(vec3(0.42,0.34,0.26)*(0.85+0.15*step(0.06,fract(w.x*0.4))*step(0.06,fract(w.z*0.4))), vec3(0.07,0.13,0.03), lawn);
		r = 0.85; near = 30.0;
	}
	if (w.x > 36.0) c = vec3(0.45,0.35,0.2);
	if (near < 6.0) {
		float crack = 1.0 - smoothstep(0.0, 0.012, abs(texture(noise, w.xz*0.17).r - 0.5));
		float patch = step(0.68, texture(noise, w.xz*0.023).r);
		float tyre = 1.0 - smoothstep(0.15, 0.45, abs(abs(near - 3.0) - 0.8));
		c *= 1.0 - crack*0.45 - patch*0.2 - tyre*0.18;
	}
	ALBEDO = c * (0.75 + f*0.5);
	ROUGHNESS = r;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("noise", _noise_tex(0.03))
	for cx in 10:
		for cz in 10:
			_chunk(-1960.0 + cx * 200.0, -1000.0 + cz * 200.0, mat)
	var sea := PlaneMesh.new()
	sea.size = Vector2(600, 2100)
	var water := m(Color(0.04, 0.17, 0.24), 0.1)
	_mesh(self, sea, Vector3(340, -1.2, 0), water)

func _chunk(x0: float, z0: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 41:
		for i in 41:
			var x := x0 + i * 5.0
			var z := z0 + j * 5.0
			st.set_normal(Vector3(height(x - 1, z) - height(x + 1, z), 2.0, height(x, z - 1) - height(x, z + 1)).normalized())
			st.add_vertex(Vector3(x, height(x, z), z))
	for j in 40:
		for i in 40:
			var k := j * 41 + i
			for v in [k, k + 1, k + 41, k + 1, k + 42, k + 41]:
				st.add_index(v)
	var mesh := st.commit()
	var mi := _mesh(self, mesh, Vector3.ZERO, mat)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	mi.add_child(sb)

func put(kind: String, pos: Vector3, size: Vector3, col: Color) -> void:
	var key := [kind, Vector2i(floori(pos.x / 180.0), floori(pos.z / 180.0))]
	if not batches.has(key):
		batches[key] = []
	batches[key].append([Transform3D(Basis.from_scale(size), pos), col])

func _solid(pos: Vector3, size: Vector3) -> void:
	var key := Vector2i(floori(pos.x / 180.0), floori(pos.z / 180.0))
	if not bodies.has(key):
		bodies[key] = StaticBody3D.new()
		add_child(bodies[key])
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	cs.position = pos
	bodies[key].add_child(cs)

func _building(cx: float, cz: float, w: float, d: float, h: float, col: Color, glass: bool) -> void:
	var base := height(cx, cz)
	var low: float = min(height(cx - w / 2, cz - d / 2), height(cx + w / 2, cz + d / 2), base)
	var top: float = max(height(cx - w / 2, cz - d / 2), height(cx + w / 2, cz + d / 2), base)
	var full := h + top - low
	var pos := Vector3(cx, low + full / 2, cz)
	col.a = 0.0 if glass else 1.0
	put("tower", pos, Vector3(w, full, d), col)
	_solid(pos, Vector3(w, full, d))
	lots.append(Rect2(cx - w / 2, cz - d / 2, w, d))
	var roof := low + full
	put("box", Vector3(cx, roof + 0.25, cz), Vector3(w + 0.3, 0.5, d + 0.3), col.darkened(0.35))
	put("tank", Vector3(cx + rng.randf_range(-w, w) * 0.3, roof + 1.2, cz + rng.randf_range(-d, d) * 0.3), Vector3(1.8, 1.8, 1.8), Color(0.05, 0.05, 0.06))
	if not glass:
		var y := 3.2
		while y < h - 1.0:
			for s in [-1.0, 1.0]:
				put("detail", Vector3(cx + s * (w / 2 + 0.5), top + y, cz), Vector3(1.0, 0.12, d * 0.85), col.lightened(0.15))
				put("detail", Vector3(cx + s * (w / 2 + 0.95), top + y + 0.55, cz), Vector3(0.06, 1.0, d * 0.85), Color(0.12, 0.1, 0.09))
				put("detail", Vector3(cx + rng.randf_range(-w, w) * 0.35, top + y + 1.2, cz + s * (d / 2 + 0.2)), Vector3(0.9, 0.55, 0.4), Color(0.7, 0.7, 0.68))
			y += 3.0

func _hill_houses() -> void:
	var paint := [Color(0.72, 0.6, 0.4), Color(0.38, 0.55, 0.6), Color(0.68, 0.38, 0.3), Color(0.75, 0.72, 0.65), Color(0.5, 0.6, 0.42)]
	for gx in range(-32, 0):
		for gz in range(-16, 16):
			var bx := gx * 60.0 + 30.0
			var bz := gz * 60.0 + 30.0
			if bx > -60 and absf(bz) < 60:
				continue
			var area := district(bx, bz)
			var n := 4 if area == "Dharavi" else (1 if area == "Industrial Area" else 2)
			var cell := 40.0 / n
			for i in n:
				for j in n:
					var x := bx - 20.0 + cell * (i + 0.5)
					var z := bz - 20.0 + cell * (j + 0.5)
					var w := cell - rng.randf_range(1.5, 4.0)
					var d := cell - rng.randf_range(1.5, 4.0)
					var h := rng.randf_range(9, 21)
					var col: Color = paint[rng.randi() % paint.size()]
					var glass := area == "Bandra Kurla" or (area == "Dadar" and rng.randf() < 0.12)
					if glass:
						h = rng.randf_range(30, 70)
						col = Color(0.25, 0.4, 0.5).lerp(Color(0.5, 0.55, 0.55), rng.randf())
					elif area == "Dharavi":
						h = rng.randf_range(3, 7)
					elif area == "Industrial Area":
						h = rng.randf_range(6, 11)
						col = Color(0.45, 0.42, 0.4)
					_building(x, z, w, d, h, col, glass)
			for k in 4:
				var tx := gx * 60.0 + 7.8
				var tz := gz * 60.0 + 12.0 + k * 13.0
				var y := height(tx, tz)
				if k % 2 == 0:
					put("trunk", Vector3(tx, y + 2, tz), Vector3(0.35, 4, 0.35), Color(0.25, 0.17, 0.1))
					put("leaf", Vector3(tx, y + 4.8, tz), Vector3(3.6, 2.8, 3.6), Color(0.1, 0.25, 0.07).lightened(rng.randf() * 0.12))
				else:
					put("detail", Vector3(tx, y + 3, tz), Vector3(0.14, 6, 0.14), Color(0.15, 0.15, 0.16))
					put("detail", Vector3(tx - 0.6, y + 6, tz), Vector3(1.3, 0.14, 0.25), Color(0.9, 0.85, 0.65))
	_commit_batches()
	_make_map()

func _commit_batches() -> void:
	var facade := Shader.new()
	facade.code = """shader_type spatial;
uniform float night = 0.0;
varying vec3 p; varying vec3 n; varying vec4 col;
void vertex(){
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	p = (VERTEX + 0.5) * s; n = NORMAL; col = COLOR;
}
float h21(vec2 v){ return fract(sin(dot(v, vec2(41.3,289.1)))*43758.5); }
void fragment(){
	float u = abs(n.x) > 0.5 ? p.z : p.x;
	vec2 g = vec2(u/2.4, p.y/3.0);
	vec2 f = fract(g);
	bool glass = col.a < 0.5;
	float win = glass ? step(0.05,f.x)*step(0.08,f.y) : step(0.22,f.x)*step(f.x,0.78)*step(0.28,f.y)*step(f.y,0.82);
	win *= 1.0 - step(0.5, abs(n.y));
	float grime = h21(floor(vec2(u, p.y)*3.0));
	vec3 c = col.rgb * (0.9 + 0.14*grime) * mix(0.65, 1.0, smoothstep(0.0, 7.0, p.y));
	if (p.y < 3.0 && abs(n.y) < 0.5) {
		win = step(0.1,f.x)*step(p.y,2.3);
		if (p.y > 2.4) c = 0.15 + 0.5*vec3(h21(vec2(floor(u/4.8),1.0)), h21(vec2(floor(u/4.8),2.0)), h21(vec2(floor(u/4.8),3.0)));
	}
	vec3 pane = glass ? col.rgb*0.45 : vec3(0.04,0.06,0.09) + 0.12*step(0.8, h21(floor(g)));
	ALBEDO = mix(c, pane, win);
	ROUGHNESS = mix(0.9, 0.08, win);
	METALLIC = win * (glass ? 0.6 : 0.2);
	EMISSION = vec3(1.0,0.7,0.35) * win * step(0.6, h21(floor(g)+7.0)) * night;
}"""
	var fm := ShaderMaterial.new()
	fm.shader = facade
	var plain := StandardMaterial3D.new()
	plain.vertex_color_use_as_albedo = true
	plain.roughness = 0.85
	var box := BoxMesh.new()
	var tank := CylinderMesh.new()
	tank.top_radius = 0.5
	tank.bottom_radius = 0.5
	tank.height = 1
	tank.radial_segments = 8
	var leaf := SphereMesh.new()
	leaf.radius = 0.5
	leaf.height = 1
	leaf.radial_segments = 8
	leaf.rings = 4
	var meshes := {"tower": box, "box": box, "detail": box, "tank": tank, "trunk": tank, "leaf": leaf}
	var far := {"tower": 650.0, "box": 450.0, "detail": 170.0, "tank": 250.0, "trunk": 220.0, "leaf": 260.0}
	for key in batches:
		var list: Array = batches[key]
		var centre := Vector3((key[1].x + 0.5) * 180.0, 0, (key[1].y + 0.5) * 180.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[key[0]]
		mm.instance_count = list.size()
		for i in list.size():
			var t: Transform3D = list[i][0]
			t.origin -= centre
			mm.set_instance_transform(i, t)
			mm.set_instance_color(i, list[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = centre
		mi.material_override = fm if key[0] == "tower" else plain
		mi.visibility_range_end = far[key[0]]
		if key[0] != "tower":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _environment() -> void:
	super()
	var env: Environment = find_children("*", "WorldEnvironment", false, false)[0].environment
	var clouds := Gradient.new()
	clouds.set_color(0, Color(0, 0, 0, 0))
	clouds.set_offset(0, 0.5)
	clouds.set_color(1, Color(0.7, 0.7, 0.72, 0.8))
	var t := _noise_tex(0.008, false, clouds)
	t.width = 1024
	t.height = 512
	(env.sky.sky_material as ProceduralSkyMaterial).sky_cover = t
	env.fog_density = 0.0016
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 1.08

func _make_map() -> void:
	var img := Image.create(500, 500, false, Image.FORMAT_RGB8)
	img.fill(Color(0.22, 0.25, 0.2))
	img.fill_rect(Rect2i(498, 0, 2, 500), Color(0.15, 0.35, 0.55))
	for k in range(-32, 1):
		img.fill_rect(Rect2i(int((k * 60 + 1960) / 4) - 1, 0, 3, 500), Color(0.75, 0.75, 0.72))
	for k in range(-16, 17):
		img.fill_rect(Rect2i(0, int((k * 60 + 1000) / 4) - 1, 500, 3), Color(0.75, 0.75, 0.72))
	for r in lots:
		img.fill_rect(Rect2i(Vector2i((r.position + Vector2(1960, 1000)) / 4), Vector2i(r.size / 4)), Color(0.42, 0.4, 0.38))
	map_tex = ImageTexture.create_from_image(img)

func _hud() -> void:
	super()
	hud = get_child(get_child_count() - 1).get_child(0)

func _process(_dt: float) -> void:
	if hud:
		hud.queue_redraw()

func _uv(x: float, z: float) -> Vector2:
	return Vector2((x + 1960.0) / 2000.0, (z + 1000.0) / 2000.0)

func _draw_hud(c: Control) -> void:
	super(c)
	if map_tex == null:
		return
	var centre := Vector2(100, 100)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 40:
		var o := Vector2.from_angle(i * TAU / 40) * 82.0
		pts.append(centre + o)
		var world := o.rotated(-yaw) * 1.3  # metres per minimap pixel
		uvs.append(_uv(player.position.x + world.x, player.position.z + world.y))
	c.draw_colored_polygon(pts, Color.WHITE, uvs, map_tex)
	c.draw_arc(centre, 82, 0, TAU, 48, Color(0.05, 0.05, 0.05), 6)
	c.draw_colored_polygon(PackedVector2Array([Vector2(100, 90), Vector2(108, 110), Vector2(92, 110)]), Color(0.2, 0.75, 1))
	var area := district(player.position.x, player.position.z)
	c.draw_rect(Rect2(c.size.x / 2 - 150, c.size.y - 48, 300, 34), Color(0.05, 0.05, 0.07))
	c.draw_string(ThemeDB.fallback_font, Vector2(c.size.x / 2 - 135, c.size.y - 25), "Location: " + area + ", Mumbai", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.8, 0.1))
	if not show_map:
		return
	var side := c.size.y - 40.0
	var rect := Rect2((c.size.x - side) / 2, 20, side, side)
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0, 0, 0, 0.8))
	c.draw_texture_rect(map_tex, rect, false)
	for p in [Vector2(-1500, -500), Vector2(-1500, 600), Vector2(-800, -300), Vector2(-800, 340), Vector2(-450, 300), Vector2(-180, 340), Vector2(-350, -350), Vector2(-60, 90), Vector2(-350, -60)]:
		c.draw_string(ThemeDB.fallback_font, rect.position + _uv(p.x, p.y) * side - Vector2(50, 0), district(p.x, p.y), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 0.85, 0.2))
	c.draw_circle(rect.position + _uv(player.position.x, player.position.z) * side, 7, Color(0.2, 0.75, 1))

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch and ev.pressed and (show_map or ev.position.distance_to(Vector2(100, 100)) < 90):
		show_map = not show_map
		return
	super(ev)

func _npcs() -> void:
	for i in 18:
		var n := preload("res://npc.gd").new()
		n.model_path = "res://models/npc%d.glb" % (i % 6)
		n.lane = (1.0 if i % 2 == 0 else -1.0) * 7.6
		n.position = Vector3(n.lane, 0.2, 10.0 - i * 3.0)
		n.player = player
		n.world = self
		add_child(n)
