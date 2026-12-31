extends Node3D
# Pavement NPC: picks destinations, pauses to idle or chat, stops for the player.
var model_path := ""
var lane := 8.5
var player: Node3D
var anim: AnimationPlayer
var goal := Vector3.ZERO
var wait := 0.0
var scared := 0.0
var speed := 1.2
var world: Node3D

func _ready() -> void:
	var m: Node3D = load(model_path).instantiate()
	add_child(m)
	anim = m.find_child("AnimationPlayer", true, false)
	for a in ["idle", "walk", "talk"]:
		anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 40.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	speed = randf_range(0.9, 1.5)
	_pick()

func _pick() -> void:
	goal = Vector3(lane + randf_range(-0.6, 0.6), position.y, position.z + randf_range(-25, 25))

func _play(a: String) -> void:
	if anim.current_animation != a:
		anim.play(a, 0.3)
		anim.speed_scale = speed / 1.3 if a == "walk" else 1.0

func _process(dt: float) -> void:
	# pooled: people left far behind are moved to a pavement near the player
	if position.distance_to(player.position) > 75.0:
		var side := -1.0 if randf() < 0.5 else 1.0
		lane = minf(roundf(player.position.x / 60.0), 0.0) * 60.0 + side * 7.6
		position = Vector3(lane, 0, player.position.z + randf_range(25, 65) * (-1.0 if randf() < 0.5 else 1.0))
		_pick()
	position.y = world.height(position.x, position.z) + 0.02
	scared -= dt
	if scared > 0.0:
		var away := goal - position
		away.y = 0.0
		position += away.normalized() * 4.0 * dt
		rotation.y = atan2(away.x, away.z)
		_play("jog")
		anim.get_animation("jog").loop_mode = Animation.LOOP_LINEAR
		return
	var to := goal - position
	to.y = 0.0
	if player and position.distance_to(player.position) < 1.2:
		_play("idle")
	elif wait > 0.0:
		wait -= dt
	elif to.length() < 0.2:
		wait = randf_range(2, 7)
		_play("talk" if randf() < 0.4 else "idle")
		_pick()
	else:
		var dir := to.normalized()
		position += dir * speed * dt
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 5.0 * dt)
		_play("walk")

func panic(from: Vector3) -> void:
	scared = 5.0
	wait = 0.0
	goal = Vector3(position.x, position.y, position.z + (20.0 if position.z > from.z else -20.0))
