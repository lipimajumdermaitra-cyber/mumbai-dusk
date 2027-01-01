extends "res://custom.gd"
# bug fixes, fast travel, car radio, photo mode, unstuck
var ruins: Array = []       # destroyed buildings, kept across restarts
var restoring := false
var radio: AudioStreamPlayer
var station := 0
var photo := 0.0

func _ready() -> void:
	super()
	var cfg := ConfigFile.new()
	if cfg.load(SAVE) == OK:
		ruins = cfg.get_value("p", "ruins", [])
	_restore.call_deferred()
	radio = AudioStreamPlayer.new()
	radio.volume_db = -14.0
	add_child(radio)

func _restore() -> void:
	restoring = true
	var keep := [money, wrecked, toast]
	for spot in ruins:
		for i in lots.size():
			if lots[i].position.is_equal_approx(spot):
				collapse(i)
				break
	for r in rubble:
		r.queue_free()
	rubble.clear()
	money = keep[0]
	wrecked = keep[1]
	toast = keep[2]
	shake = 0.0
	fx.collapse.stop()
	restoring = false

func collapse(index: int) -> void:
	var spot: Vector2 = lots[index].position
	super(index)
	if not restoring:
		ruins.append(spot)
		save_game()

# bug: restored ruins must not call the police
func crime(killed: bool) -> void:
	if not restoring:
		super(killed)

# bug: a rocket fired indoors could demolish a building far below
func _lot_at(p: Vector3) -> int:
	return -1 if p.y > 150.0 else super(p)

# bug: police could hurt you while the main menu was open
func damage(amount: float) -> void:
	if not menu:
		super(amount)

func save_game() -> void:
	super()
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	cfg.set_value("p", "ruins", ruins)
	cfg.save(SAVE)

# bug: "New Game" in the menu kept old checklist, parcels, ammo and ruins
func _unhandled_input(ev: InputEvent) -> void:
	if menu and ev is InputEventScreenTouch and ev.pressed and Rect2(70, 320, 340, 56).has_point(ev.position):
		DirAccess.remove_absolute(SAVE)
		get_tree().reload_current_scene()
		return
	super(ev)

# fell through the world or got buried: back to the nearest street
func unstuck() -> void:
	panel = ""
	if not driving.is_empty() or player.position.y > 150.0:
		return
	var x := minf(roundf(player.position.x / 60.0), 0.0) * 60.0
	player.position = Vector3(x, height(x, player.position.z) + 0.5, player.position.z)
	player.velocity = Vector3.ZERO

func travel() -> void:
	panel = ""
	if target < 0 or not driving.is_empty() or wanted > 0 or player.position.y > 150.0:
		toast = "Pick a place, on foot, not wanted"
		return
	if money < 100:
		toast = "Not enough money"
		return
	money -= 100
	var g: Vector2 = PLACES[target][1]
	player.position = Vector3(g.x, height(g.x, g.y) + 0.5, g.y + 9.0)
	player.velocity = Vector3.ZERO
	cam_pivot.position = player.position + Vector3(0, 1.55, 0)

func _tune() -> void:
	station = (station + 1) % 4
	if station == 0:
		radio.stop()
		toast = "Radio off"
		return
	# a short looping melody per station, made in code
	var notes: Array = [[220, 262, 330, 294, 262, 330, 392, 330], [147, 147, 196, 175, 147, 220, 196, 175], [392, 440, 523, 440, 587, 523, 440, 392]][station - 1]
	var beat := 4400
	var data := PackedByteArray()
	data.resize(beat * notes.size() * 2)
	for i in beat * notes.size():
		var t := float(i) / 22050.0
		var fade := 1.0 - float(i % beat) / beat
		var v: float = sin(t * TAU * notes[i / beat]) * fade * 0.5 + (randf_range(-0.3, 0.3) * pow(fade, 8.0))
		data.encode_s16(i * 2, int(v * 18000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = beat * notes.size()
	w.data = data
	radio.stream = w
	radio.play()
	toast = "Radio: " + ["Mumbai Beats", "Night Drive", "Bollywood Lane"][station - 1]

func _rows() -> Array:
	var rows := super()
	if panel == "Checklist":
		rows.append(["Auto to waypoint  ₹100", travel])
	elif panel == "Settings":
		rows.append(["Unstuck", unstuck])
		rows.append(["Photo (hide buttons 5 s)", func():
			panel = ""
			photo = 5.0])
	return rows

func _press(at: Vector2) -> bool:
	if panel == "" and not driving.is_empty() and Rect2(get_viewport().get_visible_rect().size.x / 2 - 60, 150, 120, 44).has_point(at):
		_tune()
		return true
	return super(at)

func _physics_process(dt: float) -> void:
	super(dt)
	photo = maxf(0.0, photo - dt)
	if driving.is_empty() and radio.playing:
		radio.stop()
		station = 0
	if not menu and player.position.y < -15.0:
		unstuck()

func _draw_hud(c: Control) -> void:
	if photo > 0.0:
		return
	super(c)
	if not menu and panel == "" and not show_map and not driving.is_empty():
		var r := Rect2(c.size.x / 2 - 60, 150, 120, 44)
		c.draw_rect(r, Color(0.05, 0.05, 0.07, 0.75))
		c.draw_string(ThemeDB.fallback_font, r.position + Vector2(0, 29), "RADIO", HORIZONTAL_ALIGNMENT_CENTER, 120, 18)
