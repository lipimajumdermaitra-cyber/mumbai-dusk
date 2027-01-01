extends "res://inside.gd"
# engine and city sound, passing rain showers, repeatable taxi fares
var engine: AudioStreamPlayer
var hum: AudioStreamPlayer
var patter: AudioStreamPlayer
var drops: CPUParticles3D
var raining := false
var weather_left := 70.0
var fare_state := 0      # 0 none, 1 go to passenger, 2 carry passenger
var fare_goal := Vector3.ZERO
var fare_pay := 0
var fares := 0
var fare_mark: MeshInstance3D

func _loop(kind: String) -> AudioStreamPlayer:
	var n := 22050
	var data := PackedByteArray()
	data.resize(n * 2)
	var smooth := 0.0
	for i in n:
		var t := float(i) / n
		var v := 0.0
		if kind == "engine":
			v = (fmod(t * 55.0, 1.0) - 0.5) * 0.6 + sin(t * TAU * 110.0) * 0.25
		else:
			smooth = lerpf(smooth, randf_range(-1, 1), 0.04 if kind == "hum" else 0.6)
			v = smooth * (1.5 if kind == "hum" else 0.6)
		data.encode_s16(i * 2, int(clampf(v, -1, 1) * 20000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	w.data = data
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.volume_db = -18.0
	add_child(p)
	return p

func _ready() -> void:
	super()
	engine = _loop("engine")
	hum = _loop("hum")
	patter = _loop("rain")
	hum.play()
	drops = CPUParticles3D.new()
	drops.amount = 500
	drops.lifetime = 0.8
	drops.emitting = false
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(16, 0.5, 16)
	drops.direction = Vector3.DOWN
	drops.spread = 3.0
	drops.initial_velocity_min = 16.0
	drops.initial_velocity_max = 20.0
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 0.5, 0.012)
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.75, 0.82, 1.0, 0.4)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = wet
	drops.mesh = streak
	add_child(drops)
	var ring := CylinderMesh.new()
	ring.top_radius = 2.5
	ring.bottom_radius = 2.5
	ring.height = 12
	var glow := _glow(Color(0.1, 0.9, 1.0), 1.5)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color.a = 0.3
	fare_mark = _mesh(self, ring, Vector3.ZERO, glow)
	fare_mark.visible = false

func _road_point() -> Vector3:
	var x := clampf(roundf(player.position.x / 60.0) * 60.0 + randi_range(-2, 2) * 60.0, -1860.0, -60.0) - 3.0
	var z := clampf(player.position.z + randf_range(60, 200) * (1.0 if randf() < 0.5 else -1.0), -900.0, 900.0)
	if SITE.grow(8).has_point(Vector2(x, z)):
		z = 180.0
	return Vector3(x, height(x, z), z)

func _taxi_job() -> void:
	if driving.is_empty() or driving.kind != "taxi":
		if fare_state > 0:
			toast = "Fare cancelled"
		fare_state = 0
	elif fare_state == 0:
		fare_state = 1
		fare_goal = _road_point()
		toast = "Passenger waiting"
	else:
		var flat := Vector2(player.position.x - fare_goal.x, player.position.z - fare_goal.z).length()
		if flat < 8.0 and absf(driving.speed) < 3.0:
			if fare_state == 1:
				fare_state = 2
				var start := fare_goal
				fare_goal = _road_point()
				fare_pay = 100 + int(start.distance_to(fare_goal))
				toast = "Passenger picked up"
			else:
				money += fare_pay
				fares += 1
				toast = "Fare paid +₹%d" % fare_pay
				fare_state = 0
				save_game()
	fare_mark.visible = fare_state > 0
	fare_mark.position = fare_goal + Vector3(0, 6, 0)

func _process(dt: float) -> void:
	super(dt)
	if menu:
		return
	_taxi_job()
	if driving.is_empty():
		engine.stop()
	else:
		if not engine.playing:
			engine.play()
		engine.pitch_scale = 0.8 + absf(driving.speed) / 12.0
	weather_left -= dt
	if weather_left <= 0.0:
		raining = not raining
		weather_left = randf_range(40, 70) if raining else randf_range(90, 160)
	var outdoors := player.position.y < 150.0
	drops.emitting = raining and outdoors
	drops.position = player.position + Vector3(0, 11, 0)
	if raining and outdoors:
		if not patter.playing:
			patter.play()
		sun.light_energy *= 0.55
		env.fog_density = 0.006
	else:
		patter.stop()
		env.fog_density = 0.0016

func _draw_hud(c: Control) -> void:
	super(c)
	if menu or fare_state == 0:
		return
	var off := Vector2(fare_goal.x - player.position.x, fare_goal.z - player.position.z)
	var what := "Pick up passenger" if fare_state == 1 else "Drop off  ₹%d" % fare_pay
	c.draw_string(ThemeDB.fallback_font, Vector2(c.size.x / 2 - 160, 130), "TAXI: %s  %d m (stop there)" % [what, off.length()], HORIZONTAL_ALIGNMENT_CENTER, 320, 18, Color(0.3, 0.95, 1.0))
	if not show_map:
		c.draw_circle(Vector2(100, 100) + (off / 1.3).rotated(yaw).limit_length(76), 7, Color(0.1, 0.9, 1.0))
