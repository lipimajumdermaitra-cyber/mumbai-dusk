extends Node3D
# Pavement NPC: picks destinations, pauses to idle or chat, stops for the player.
var model_path := ""
var lane := 8.5
var player: Node3D
var anim: AnimationPlayer
var goal := Vector3.ZERO
var wait := 0.0
var scared := 0.0
var partner: Node3D
var crossing := false
var health := 100.0
var dead := 0.0
var cop := false
var reload := 1.0
var hitbox: AnimatableBody3D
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
	hitbox = AnimatableBody3D.new()
	hitbox.sync_to_physics = false
	hitbox.collision_layer = 2
	hitbox.collision_mask = 0
	hitbox.set_meta("npc", self)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.88
	hitbox.add_child(cs)
	add_child(hitbox)
	add_to_group("people")
	_pick()

func _pick() -> void:
	goal = Vector3(lane + randf_range(-0.6, 0.6), position.y, position.z + randf_range(-25, 25))

func _play(a: String) -> void:
	if anim.current_animation != a:
		anim.play(a, 0.3)
		anim.speed_scale = speed / 1.3 if a == "walk" else 1.0

func _process(dt: float) -> void:
	if dead > 0.0:
		dead -= dt
		if dead <= 0.0:
			if cop:
				queue_free()
			else:
				health = 100.0
				hitbox.collision_layer = 2
				position.x += 200.0  # recycled by the pooling code next frame
		return
	if cop and world.wanted > 0:
		_chase(dt)
		return
	# pooled: people left far behind are moved to a pavement near the player
	if player.position.y > 150.0:
		return
	if Vector2(position.x - player.position.x, position.z - player.position.z).length() > 75.0:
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
	# keep a little personal space
	for o in get_tree().get_nodes_in_group("people"):
		var gap: Vector3 = position - o.position
		gap.y = 0.0
		if o != self and gap.length() < 0.7 and gap.length() > 0.01:
			position += gap.normalized() * dt
	# friends walk side by side
	if is_instance_valid(partner) and partner.dead <= 0.0 and position.distance_to(partner.position) < 12.0:
		goal = partner.position + Vector3(0.8, 0, 0.2)
		speed = partner.speed * 1.1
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
		crossing = false
		if randf() < 0.18:
			# cross at the nearest zebra crossing
			var zebra := roundf(position.z / 60.0) * 60.0 + 8.0
			if absf(zebra - position.z) < 14.0 and absf(position.z - zebra) < 1.0:
				lane += -15.2 if lane > roundf(lane / 60.0) * 60.0 else 15.2
				goal = Vector3(lane, position.y, zebra)
				crossing = true
				wait = randf_range(0.5, 2.0)
			else:
				goal = Vector3(position.x, position.y, zebra)
	else:
		var dir := to.normalized()
		position += dir * speed * dt
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 5.0 * dt)
		_play("walk")

func panic(from: Vector3) -> void:
	scared = 5.0
	wait = 0.0
	goal = Vector3(position.x, position.y, position.z + (20.0 if position.z > from.z else -20.0))

func hurt(amount: float) -> void:
	if dead > 0.0:
		return
	health -= amount
	if not cop:
		world.crime(health <= 0.0)
	if health <= 0.0:
		dead = 8.0
		hitbox.collision_layer = 0
		anim.get_animation("death").loop_mode = Animation.LOOP_NONE
		anim.play("death", 0.1)
		if cop:
			world.crime(true)
	else:
		panic(player.position)

func _chase(dt: float) -> void:
	var to := player.position - position
	to.y = 0.0
	rotation.y = atan2(to.x, to.z)
	position.y = world.height(position.x, position.z)
	reload -= dt
	if to.length() > 11.0 or (to.length() > 2.5 and not world.can_see(position, player.position)):
		position += to.normalized() * 3.6 * dt
		_play("jog")
		anim.get_animation("jog").loop_mode = Animation.LOOP_LINEAR
	else:
		_play("aim")
		if reload <= 0.0 and world.can_see(position, player.position):
			reload = 1.4
			world.damage(6.0)
