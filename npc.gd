extends Node3D
# Pavement NPC: picks destinations, pauses to idle or chat, stops for the player.
var model_path := ""
var lane := 8.5
var player: Node3D
var anim: AnimationPlayer
var goal := Vector3.ZERO
var wait := 0.0
var speed := 1.2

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
	goal = Vector3(lane + randf_range(-0.6, 0.6), position.y, randf_range(-30, 8))

func _play(a: String) -> void:
	if anim.current_animation != a:
		anim.play(a, 0.3)
		anim.speed_scale = speed / 1.3 if a == "walk" else 1.0

func _process(dt: float) -> void:
	var to := goal - position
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
