extends "res://extra.gd"
# rocket launcher, collapsing buildings, rubble physics, effects, sounds, more missions
var fx := {}
var rockets: Array = []      # [node, direction, life]
var rubble: Array = []
var wrecked := 0
var step_left := 0.0
var last_toast := ""
var progress := 0
var base_count := -1
var timer := 0.0
var was_air_s := false

func _ready() -> void:
	super()
	bag["Rockets"] = bag.get("Rockets", 8)
	for s in [["step", 0.08, 90.0, 0.5], ["jump", 0.18, 0.0, 0.3], ["thud", 0.2, 60.0, 0.8], ["click", 0.05, 900.0, 0.3],
			["coin", 0.35, 1320.0, 0.4], ["whoosh", 0.7, 0.0, 0.5], ["collapse", 2.5, 38.0, 1.0], ["hit", 0.1, 160.0, 0.7]]:
		fx[s[0]] = _sfx(s[1], s[2], s[3])
	# later chapters: type, amount
	missions.append_array([
		["Demolition Day", "Bring down 2 buildings (RPG)", Vector2(-1500, 600), false, 3000, "wreck", 2],
		["Night Cabbie", "Complete 2 taxi fares", Vector2(-60, 60), false, 2500, "fare", 2],
		["Top of the World", "Reach the resort rooftop", Vector2(-1200, -28), false, 1500, "roof", 1],
		["Speed Run", "Drive to the Gateway in 90 seconds", Vector2(0, -20), true, 4000, "timed", 90],
		["Clean Getaway", "Get wanted, then lose the police", Vector2(-300, 0), false, 5000, "escape", 1]])

func _sfx(length: float, tone: float, level: float) -> AudioStreamPlayer:
	var n := int(22050 * length)
	var data := PackedByteArray()
	data.resize(n * 2)
	var low := 0.0
	for i in n:
		var fade := pow(1.0 - float(i) / n, 2.0)
		low = lerpf(low, randf_range(-1, 1), 0.08 if length > 0.5 else 0.5)
		var v := sin(i * TAU * tone / 22050.0) if tone > 0.0 else low * 2.0
		if length > 1.0:
			v = v * 0.4 + low * 2.5
		data.encode_s16(i * 2, int(clampf(v * fade * level, -1, 1) * 22000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.max_polyphony = 3
	add_child(p)
	return p

func _burst(at: Vector3, color: Color, count: int, size: float, speed: float, life: float, glow: bool) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = count
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -2.0 if not glow else 1.0, 0)
	p.damping_min = speed * 0.5
	p.damping_max = speed
	p.scale_amount_min = 0.5
	var s := SphereMesh.new()
	s.radius = size
	s.height = size * 2
	s.radial_segments = 6
	s.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.material = mat
	p.mesh = s
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.3).timeout.connect(p.queue_free)

func blast(at: Vector3) -> void:
	sounds.boom.play()
	_burst(at, Color(1.0, 0.85, 0.4), 30, 0.7, 14.0, 0.5, true)
	_burst(at, Color(1.0, 0.35, 0.05), 40, 0.5, 10.0, 0.9, true)
	_burst(at, Color(0.12, 0.11, 0.1, 0.65), 30, 1.3, 6.0, 2.5, false)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1, 0.55, 0.15)
	flash.light_energy = 10.0
	flash.omni_range = 24.0
	flash.position = at + Vector3(0, 1, 0)
	add_child(flash)
	get_tree().create_timer(0.25).timeout.connect(flash.queue_free)
	shake = maxf(shake, clampf(1.0 - player.position.distance_to(at) / 70.0, 0.0, 0.7))
	for p in get_tree().get_nodes_in_group("people"):
		if p.position.distance_to(at) < 8.0:
			p.hurt(150.0)
	for c in cars:
		if c.wreck <= 0.0 and c.node.position.distance_to(at) < 7.0:
			_explode(c)
	for n in get_children():
		if n is RigidBody3D and n.position.distance_to(at) < 12.0:
			n.apply_central_impulse((n.position - at).normalized() * 90.0 + Vector3(0, 40, 0))
	if player.position.distance_to(at) < 7.0:
		damage(45.0)

func _lot_at(p: Vector3) -> int:
	for i in lots.size():
		if lots[i].grow(1.5).has_point(Vector2(p.x, p.z)):
			return i
	return -1

# remove one building everywhere it is drawn or solid, then drop it as physics blocks
func collapse(index: int) -> void:
	var r: Rect2 = lots[index]
	lots.remove_at(index)
	var area := r.grow(1.6)
	var tall := 6.0
	var key := Vector2i(floori(r.get_center().x / 60.0), floori(r.get_center().y / 60.0))
	if cells.has(key):
		for b in cells[key].duplicate():
			if b[0] == r:
				tall = b[1]
				cells[key].erase(b)
	var gone := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -50, 0))
	for node in get_children():
		if not node is MultiMeshInstance3D or node.multimesh.mesh == null:
			continue
		var mm: MultiMesh = node.multimesh
		var middle: Vector3 = mm.mesh.get_aabb().get_center()
		for i in mm.instance_count:
			var c: Vector3 = node.position + mm.get_instance_transform(i) * middle
			if area.has_point(Vector2(c.x, c.z)) and c.y < tall + 12.0:
				mm.set_instance_transform(i, gone)
	for body_node in bodies.values():
		for cs in body_node.get_children():
			if area.has_point(Vector2(cs.position.x, cs.position.z)):
				cs.queue_free()
	var centre := Vector3(r.get_center().x, 0, r.get_center().y)
	var base := height(centre.x, centre.z)
	var tint := m(Color(0.6, 0.52, 0.42), 0.95, true)
	var step := Vector3(r.size.x / 3.0, minf(tall / 4.0, 3.0), r.size.y / 3.0)
	for x in 3:
		for z in 3:
			for y in 4:
				var block := RigidBody3D.new()
				block.mass = 20.0
				block.collision_layer = 4
				block.collision_mask = 5
				block.position = Vector3(r.position.x + step.x * (x + 0.5), base + step.y * (y + 0.5), r.position.y + step.z * (z + 0.5))
				var size := step * randf_range(0.5, 0.75)
				var mi := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = size
				mi.mesh = box
				mi.material_override = tint
				var cs := CollisionShape3D.new()
				var shape := BoxShape3D.new()
				shape.size = size
				cs.shape = shape
				block.add_child(mi)
				block.add_child(cs)
				add_child(block)
				block.apply_central_impulse(Vector3(randf_range(-60, 60), randf_range(-20, 60), randf_range(-60, 60)))
				block.angular_velocity = Vector3(randf_range(-2, 2), randf_range(-2, 2), randf_range(-2, 2))
				rubble.append(block)
	while rubble.size() > 90:
		rubble.pop_front().queue_free()
	for i in 5:
		var at := Vector3(r.position.x + randf() * r.size.x, base + 1.0, r.position.y + randf() * r.size.y)
		_burst(at, Color(0.55, 0.48, 0.4, 0.55), 20, 2.2, 7.0, 3.5, false)
	fx.collapse.play()
	shake = 0.8
	wrecked += 1
	money += 100
	toast = "Building destroyed  +₹100"
	crime(false)

func shoot() -> void:
	if guns[weapon][0] != "RPG":
		super()
		return
	if not driving.is_empty() or cooldown > 0.0 or hp <= 0.0 or not player.is_on_floor():
		return
	if bag["Rockets"] <= 0:
		toast = "No rockets - buy in Shop"
		fx.click.play()
		return
	bag["Rockets"] -= 1
	cooldown = guns[weapon][4]
	lock = 0.9
	lock_anim = "aim"
	body.rotation.y = yaw
	var cam: Camera3D = cam_pivot.find_children("*", "Camera3D", true, false)[0]
	var aim := cam.global_position - cam.global_basis.z * 150.0
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, aim, 7, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		aim = hit.position
	var from := player.position + Vector3(0, 1.5, 0) - body.global_basis.z * 0.8
	var rocket := _box(self, Vector3(0.18, 0.18, 0.7), from, m(Color(0.25, 0.3, 0.2), 0.4))
	_box(rocket, Vector3(0.14, 0.14, 0.3), Vector3(0, 0, 0.45), _glow(Color(1, 0.6, 0.1), 5.0))
	rocket.look_at(aim)
	rockets.append([rocket, (aim - from).normalized(), 4.0])
	fx.whoosh.play()

func _fly(dt: float) -> void:
	for r in rockets.duplicate():
		var node: Node3D = r[0]
		var to: Vector3 = node.position + r[1] * 45.0 * dt
		var q := PhysicsRayQueryParameters3D.create(node.position, to, 7, [player.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		r[2] -= dt
		if hit.is_empty() and r[2] > 0.0:
			node.position = to
			if randf() < 0.5:
				_burst(to, Color(0.7, 0.7, 0.7, 0.5), 3, 0.25, 1.0, 0.7, false)
			continue
		var at: Vector3 = to if hit.is_empty() else hit.position
		rockets.erase(r)
		node.queue_free()
		blast(at)
		var i := _lot_at(at)
		if i >= 0 and not hit.is_empty():
			collapse(i)

func _mission() -> void:
	if mission >= missions.size() or missions[mission].size() < 6:
		super()
		return
	var m_: Array = missions[mission]
	var goal: Vector2 = m_[2]
	var dist := Vector2(player.position.x, player.position.z).distance_to(goal)
	beacon.position = Vector3(goal.x, height(goal.x, goal.y) + 15, goal.y)
	mission_title = m_[0]
	mission_text = m_[1]
	mission_dist = "%d m" % dist
	var finished := false
	match m_[5]:
		"wreck", "fare":
			var now: int = wrecked if m_[5] == "wreck" else fares
			if base_count < 0:
				base_count = now
			progress = now - base_count
			mission_dist = "%d / %d" % [progress, m_[6]]
			finished = progress >= m_[6]
		"roof":
			finished = floor_no == 5
		"timed":
			if driving.is_empty():
				timer = m_[6]
				mission_dist = "Get in a car"
			else:
				timer -= get_physics_process_delta_time()
				mission_dist = "%d s  %d m" % [timer, dist]
				if timer <= 0.0:
					timer = m_[6]
					toast = "Too slow - try again"
				finished = dist < 8.0
		"escape":
			if wanted > 0:
				progress = 1
			mission_dist = "Lose the police" if wanted > 0 else "Cause some trouble"
			finished = progress == 1 and wanted == 0 and hp > 0.0
	if finished:
		money += m_[4]
		level += 1
		mission += 1
		progress = 0
		base_count = -1
		toast = "Mission complete +₹%d" % m_[4]
		save_game()

func _rows() -> Array:
	var rows := super()
	if panel == "Shop":
		rows.append(["4 Rockets  ₹400", _buy.bind("Rockets", 400, 4)])
	return rows

func _press(at: Vector2) -> bool:
	var used := super(at)
	if used:
		fx.click.play()
	return used

func punch() -> void:
	super()
	fx.hit.play()

func jump() -> void:
	super()
	fx.jump.play()

func _physics_process(dt: float) -> void:
	super(dt)
	if menu:
		return
	_fly(dt)
	var on_floor := driving.is_empty() and player.is_on_floor()
	if on_floor and was_air_s:
		fx.thud.play()
		_burst(player.position, Color(0.6, 0.55, 0.45, 0.4), 8, 0.15, 2.0, 0.6, false)
	was_air_s = driving.is_empty() and not on_floor
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	step_left -= speed * dt
	if on_floor and speed > 0.5 and step_left <= 0.0:
		step_left = 1.4
		fx.step.play()
	if not driving.is_empty() and absf(driving.speed) > 12.0 and randf() < 0.3:
		_burst(driving.node.position - driving.node.basis.z * 2.0, Color(0.8, 0.8, 0.8, 0.35), 4, 0.3, 1.5, 0.8, false)
	if toast != last_toast:
		last_toast = toast
		if "₹" in toast:
			fx.coin.play()

func _draw_hud(c: Control) -> void:
	super(c)
	if not menu and guns[weapon][0] == "RPG":
		c.draw_string(ThemeDB.fallback_font, Vector2(c.size.x - 135, c.size.y - 32), "Rockets %d" % bag["Rockets"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.6, 0.2))
