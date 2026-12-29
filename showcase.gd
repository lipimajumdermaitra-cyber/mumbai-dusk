extends Node3D
const AL := preload("res://asset_library.gd")

func _ready() -> void:
	for z in [-10, 0, 10]:
		AL.spawn(self, "road_straight", Vector3(0, 0, z))
	AL.spawn(self, "building_chawl_yellow", Vector3(-10, 0, -6), PI / 2)
	AL.spawn(self, "building_chawl_blue", Vector3(10, 0, -9), -PI / 2)
	AL.spawn(self, "shop_tea", Vector3(-7.5, 0, 4), PI / 2)
	AL.spawn(self, "vehicle_taxi", Vector3(-2, 0, 0), PI)
	AL.spawn(self, "vehicle_auto", Vector3(2, 0, 3), PI)
	AL.spawn(self, "street_light", Vector3(-4.5, 0, -3))
	AL.spawn(self, "street_bench", Vector3(5, 0.15, 3), -PI / 2)
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = ProceduralSkyMaterial.new()
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(3, 6, 15), Vector3(-1, 2, -3))
