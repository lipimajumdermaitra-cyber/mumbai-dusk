extends Node3D

var rng := RandomNumberGenerator.new()
var player: CharacterBody3D
var body: Node3D
var joints := {}
var anim: AnimationPlayer
var yaw := 0.0
var pitch := -0.18
var cam_pivot: Node3D
var move_id := -1
var look_id := -1
var move_start := Vector2.ZERO
var move_vec := Vector2.ZERO
var phase := 0.0
var rain: GPUParticles3D

func _ready() -> void:
	rng.seed = 7
	_environment()
	_ground()
	_street()
	_grass()
	_player()
	rain = _particles(1400, 1.0, Vector3(18, 1, 18), Vector3(0.012, 0.45, 0.012), Color(0.7, 0.8, 1, 0.35), 14.0)
	var leaves := _particles(60, 7.0, Vector3(20, 1, 30), Vector3(0.14, 0.01, 0.09), Color(0.45, 0.3, 0.08), 0.6)
	leaves.position.y = 5
	var pm: ParticleProcessMaterial = leaves.process_material
	pm.turbulence_enabled = true
	pm.angle_max = 360
	_film()

func _environment() -> void:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.07, 0.09, 0.22)
	sky.sky_horizon_color = Color(0.9, 0.42, 0.22)
	sky.ground_horizon_color = Color(0.35, 0.2, 0.18)
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.glow_enabled = true
	e.glow_bloom = 0.1
	e.fog_enabled = true
	e.fog_light_color = Color(0.5, 0.33, 0.34)
	e.fog_density = 0.012
	e.fog_sky_affect = 0.2
	if ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method") == "forward_plus":
		e.volumetric_fog_enabled = true
		e.volumetric_fog_density = 0.02
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.08
	e.adjustment_saturation = 0.9
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-18, -55, 0)
	sun.light_color = Color(1, 0.6, 0.35)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 45
	add_child(sun)

func _noise_tex(freq: float, normal := false, ramp: Gradient = null) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = rng.randi()
	n.frequency = freq
	n.fractal_octaves = 5
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	t.as_normal_map = normal
	t.bump_strength = 4.0
	t.color_ramp = ramp
	return t

# PBR: dirt albedo, uneven roughness, normal bumps
func _pbr(color: Color, r_lo: float, r_hi: float, uv := 0.35, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var dirt := Gradient.new()
	dirt.set_color(0, color.darkened(0.4))
	dirt.set_color(1, color.lightened(0.12))
	var rough := Gradient.new()
	rough.set_color(0, Color(r_lo, r_lo, r_lo))
	rough.set_color(1, Color(r_hi, r_hi, r_hi))
	m.albedo_texture = _noise_tex(0.012, false, dirt)
	m.roughness_texture = _noise_tex(0.03, false, rough)
	m.roughness = 1.0
	m.metallic = metal
	m.normal_enabled = true
	m.normal_texture = _noise_tex(0.08, true)
	m.normal_scale = 0.6
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * uv
	return m

func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m

func _mesh(parent: Node, mesh: Mesh, pos: Vector3, mat: Material, solid := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	if solid and mesh is BoxMesh:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = mesh.size
		cs.shape = shape
		sb.add_child(cs)
		mi.add_child(sb)
	return mi

func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material, solid := false) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, pos, mat, solid)

func _cyl(parent: Node, top: float, bottom: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 12
	return _mesh(parent, c, pos, mat)

func _ground() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D bump : hint_normal, repeat_enable, filter_linear_mipmap;
varying vec3 w;
void vertex(){ w = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	float big = texture(noise, w.xz*0.045).r;
	float fine = texture(noise, w.xz*0.6).r;
	float wet = smoothstep(0.48, 0.6, big);
	float road = 1.0 - step(7.0, abs(w.x));
	vec3 base = mix(vec3(0.17,0.11,0.07), vec3(0.055), road) * (0.6 + fine*0.9);
	ALBEDO = base * mix(1.0, 0.45, wet);
	ROUGHNESS = mix(0.65 + fine*0.35, 0.04, wet);
	SPECULAR = 0.5;
	NORMAL_MAP = texture(bump, w.xz*0.4).rgb;
	NORMAL_MAP_DEPTH = 1.0 - wet*0.95;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("noise", _noise_tex(0.02))
	m.set_shader_parameter("bump", _noise_tex(0.07, true))
	_box(self, Vector3(60, 1, 100), Vector3(0, -0.5, 0), m, true)

func _street() -> void:
	var walls := [_pbr(Color(0.62, 0.45, 0.3), 0.6, 0.95), _pbr(Color(0.25, 0.45, 0.48), 0.55, 0.9),
		_pbr(Color(0.6, 0.3, 0.27), 0.65, 1.0), _pbr(Color(0.55, 0.53, 0.47), 0.5, 0.95)]
	var tin := _pbr(Color(0.35, 0.22, 0.17), 0.2, 0.75, 0.8, 0.7)
	var wood := _pbr(Color(0.25, 0.14, 0.07), 0.45, 0.85, 0.7)
	var warm := _glow(Color(1, 0.62, 0.22), 2.2)
	var dark := _pbr(Color(0.04, 0.05, 0.07), 0.05, 0.3)
	for side in [-1.0, 1.0]:
		var z := -44.0
		while z < 40.0:
			var w := rng.randf_range(5.0, 8.0)
			var floors := rng.randi_range(2, 4)
			var h := floors * 3.0
			var x: float = side * 9.0
			var front: float = side * 6.0
			_box(self, Vector3(6, h, w), Vector3(x, h / 2, z + w / 2), walls[rng.randi() % 4], true)
			_box(self, Vector3(6.6, 0.12, w + 0.3), Vector3(x, h + 0.2, z + w / 2), tin)
			for f in floors:
				var y := f * 3.0
				for i in int(w / 2.0):
					var wz := z + 1.2 + i * 2.0
					_box(self, Vector3(0.08, 1.4 if f > 0 else 2.2, 1.0), Vector3(front - side * 0.03, y + (1.6 if f > 0 else 1.1), wz), warm if rng.randf() < 0.35 else dark)
				if f > 0:
					_box(self, Vector3(0.9, 0.12, w - 0.2), Vector3(front - side * 0.45, y + 0.1, z + w / 2), wood)
					_box(self, Vector3(0.05, 0.08, w - 0.2), Vector3(front - side * 0.88, y + 1.05, z + w / 2), tin)
					for i in int(w / 0.5):
						_box(self, Vector3(0.04, 0.95, 0.04), Vector3(front - side * 0.88, y + 0.6, z + 0.2 + i * 0.5), tin)
			var awning := _box(self, Vector3(1.4, 0.06, w - 0.4), Vector3(front - side * 0.65, 2.7, z + w / 2), tin)
			awning.rotation.z = -side * 0.22
			z += w + 0.5
	var lights := 0
	for z in range(-36, 36, 12):
		var side := -1.0 if lights % 2 == 0 else 1.0
		_cyl(self, 0.06, 0.1, 4.0, Vector3(side * 4.2, 2, z), tin)
		var s := SphereMesh.new()
		s.radius = 0.18
		s.height = 0.4
		_mesh(self, s, Vector3(side * 3.9, 3.9, z), _glow(Color(1, 0.55, 0.15), 5.0))
		var l := OmniLight3D.new()
		l.position = Vector3(side * 3.6, 3.7, z)
		l.light_color = Color(1, 0.6, 0.25)
		l.light_energy = 2.5
		l.omni_range = 9.0
		add_child(l)
		lights += 1
	# kaali-peeli taxi
	var black := _pbr(Color(0.03, 0.03, 0.03), 0.08, 0.35, 1.0, 0.4)
	var yellow := _pbr(Color(0.95, 0.68, 0.05), 0.1, 0.4, 1.0, 0.3)
	_box(self, Vector3(1.7, 0.7, 3.8), Vector3(2.4, 0.75, -6), black, true)
	_box(self, Vector3(1.6, 0.6, 2.0), Vector3(2.4, 1.4, -5.8), dark)
	_box(self, Vector3(1.65, 0.12, 2.1), Vector3(2.4, 1.76, -5.8), yellow)
	for dx in [-0.85, 0.85]:
		for dz in [-1.25, 1.25]:
			_cyl(self, 0.34, 0.34, 0.25, Vector3(2.4 + dx, 0.34, -6 + dz), black).rotation.z = PI / 2

func _grass() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
void vertex(){
	vec3 w = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	float tip = 1.0 - UV.y;
	VERTEX.x += sin(TIME*2.2 + w.x*1.7 + w.z)*0.12*tip;
}
void fragment(){ ALBEDO = mix(vec3(0.03,0.08,0.02), vec3(0.2,0.32,0.07), 1.0-UV.y); ROUGHNESS = 0.75; }"""
	var m := ShaderMaterial.new()
	m.shader = sh
	var blade := PrismMesh.new()
	blade.size = Vector3(0.06, 0.35, 0.005)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = blade
	mm.instance_count = 3000
	for i in mm.instance_count:
		var x := rng.randf_range(3.8, 5.6) * (1.0 if i % 2 == 0 else -1.0)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.5, 1.2))
		mm.set_instance_transform(i, Transform3D(b, Vector3(x, 0.14, rng.randf_range(-45, 45))))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	add_child(mi)

func _particles(count: int, life: float, area: Vector3, size: Vector3, color: Color, speed: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = life
	p.preprocess = life
	p.position.y = 11
	p.visibility_aabb = AABB(Vector3(-30, -20, -40), Vector3(60, 30, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = area
	pm.direction = Vector3.DOWN
	pm.spread = 3
	pm.initial_velocity_min = speed
	pm.initial_velocity_max = speed * 1.3
	pm.gravity = Vector3(0.3, -0.5, 0)
	p.process_material = pm
	var b := BoxMesh.new()
	b.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.5
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b.material = m
	p.draw_pass_1 = b
	add_child(p)
	return p

func _joint(parent: Node3D, n: String, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.position = pos
	parent.add_child(j)
	joints[n] = j
	return j

func _capsule(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material) -> void:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	_mesh(parent, c, pos, mat)

func _player() -> void:
	player = CharacterBody3D.new()
	player.position = Vector3(0, 0.1, 8)
	add_child(player)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	player.add_child(cs)
	body = Node3D.new()
	player.add_child(body)
	if ResourceLoader.exists("res://models/player.glb"):
		var model: Node3D = load("res://models/player.glb").instantiate()
		model.rotation.y = PI
		body.add_child(model)
		anim = model.find_child("AnimationPlayer", true, false)
	else:
		var skin := _pbr(Color(0.62, 0.4, 0.27), 0.45, 0.7, 2.0)
		var shirt := _pbr(Color(0.75, 0.73, 0.68), 0.7, 0.95, 3.0)
		var jeans := _pbr(Color(0.1, 0.17, 0.3), 0.65, 0.9, 3.0)
		_capsule(body, 0.21, 0.7, Vector3(0, 1.22, 0), shirt)
		_capsule(body, 0.13, 0.3, Vector3(0, 1.69, 0), skin)
		_capsule(body, 0.14, 0.2, Vector3(0, 1.77, 0.02), _pbr(Color(0.03, 0.02, 0.02), 0.35, 0.6, 4.0))
		for s in [-1.0, 1.0]:
			var hip := _joint(body, "hip%d" % s, Vector3(s * 0.11, 0.94, 0))
			_capsule(hip, 0.09, 0.52, Vector3(0, -0.23, 0), jeans)
			var knee := _joint(hip, "knee%d" % s, Vector3(0, -0.46, 0))
			_capsule(knee, 0.075, 0.5, Vector3(0, -0.22, 0), jeans)
			_box(knee, Vector3(0.14, 0.09, 0.27), Vector3(0, -0.43, -0.06), jeans)
			var arm := _joint(body, "arm%d" % s, Vector3(s * 0.28, 1.45, 0))
			_capsule(arm, 0.065, 0.34, Vector3(0, -0.14, 0), shirt)
			var elbow := _joint(arm, "elbow%d" % s, Vector3(0, -0.3, 0))
			_capsule(elbow, 0.05, 0.34, Vector3(0, -0.14, 0), skin)
	cam_pivot = Node3D.new()
	add_child(cam_pivot)
	var arm3d := SpringArm3D.new()
	arm3d.spring_length = 2.8
	arm3d.position.x = 0.35
	arm3d.margin = 0.2
	arm3d.add_excluded_object(player.get_rid())
	cam_pivot.add_child(arm3d)
	var cam := Camera3D.new()
	cam.fov = 55
	var att := CameraAttributesPractical.new()
	att.dof_blur_far_enabled = true
	att.dof_blur_far_distance = 28
	att.dof_blur_amount = 0.05
	cam.attributes = att
	arm3d.add_child(cam)

func _film() -> void:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment(){
	float v = smoothstep(0.35, 0.85, distance(UV, vec2(0.5)));
	float g = fract(sin(dot(FRAGCOORD.xy + TIME*61.0, vec2(12.9898,78.233)))*43758.5453);
	float bar = step(UV.y, 0.06) + step(0.94, UV.y);
	COLOR = vec4(vec3(g*0.15), max(v*0.6 + 0.04, bar));
}"""
	var r := ColorRect.new()
	var m := ShaderMaterial.new()
	m.shader = sh
	r.material = m
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(r)

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		var left: bool = ev.position.x < get_viewport().get_visible_rect().size.x / 2
		var jump_at: Vector2 = get_viewport().get_visible_rect().size - Vector2(125, 200)
		if ev.pressed and ev.position.distance_to(jump_at) < 45:
			if player.is_on_floor():
				player.velocity.y = 3.8
			return
		if ev.pressed and left and move_id < 0:
			move_id = ev.index
			move_start = ev.position
		elif ev.pressed and not left:
			look_id = ev.index
		elif not ev.pressed and ev.index == move_id:
			move_id = -1
			move_vec = Vector2.ZERO
		elif not ev.pressed and ev.index == look_id:
			look_id = -1
	elif ev is InputEventScreenDrag:
		if ev.index == move_id:
			move_vec = ((ev.position - move_start) / 100.0).limit_length(1.0)
		elif ev.index == look_id:
			yaw -= ev.relative.x * 0.005
			pitch = clamp(pitch - ev.relative.y * 0.004, -0.8, 0.3)

func _physics_process(dt: float) -> void:
	var input := move_vec
	if input == Vector2.ZERO:
		input = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, yaw)
	var speed := 5.0 if dir.length() > 0.95 else 2.6
	player.velocity.x = dir.x * speed
	player.velocity.z = dir.z * speed
	player.velocity.y -= 9.8 * dt
	player.move_and_slide()
	var amount := dir.length()
	if amount > 0.1:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-dir.x, -dir.z), 10 * dt)
		phase += dt * 6.5 * amount
	_animate(amount)
	cam_pivot.position = player.position + Vector3(0, 1.55, 0)
	cam_pivot.rotation = Vector3(pitch, yaw, 0)
	rain.position = player.position + Vector3(0, 11, 0)

func _animate(amount: float) -> void:
	if anim == null:
		for s in [-1, 1]:
			var sw := sin(phase + (0.0 if s < 0 else PI)) * amount
			joints["hip%d" % s].rotation.x = sw * 0.55
			joints["arm%d" % s].rotation.x = -sw * 0.45
		return
	var want := "idle"
	if not player.is_on_floor():
		want = "jump"
	elif amount > 0.95:
		want = "sprint"
	elif amount > 0.1:
		want = "walk"
	if anim.current_animation != want:
		if want != "jump":
			anim.get_animation(want).loop_mode = Animation.LOOP_LINEAR
		anim.play(want, 0.25)
