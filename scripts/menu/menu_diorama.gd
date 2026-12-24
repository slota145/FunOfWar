class_name MenuDiorama
extends Node3D
## Living background of the main menu: a river crossing at dusk. A gun crew loads and fires, the case flies
## out, a porter brings crates, a digger works in the trench and the field kitchen steams.
## Only decoration: random and time-driven, no game rules here.

## Length of one gun cycle and the moment of the shot in it (seconds).
const CYCLE := 6.0
const SHOT_AT := 4.0
const LOAD_AT := 2.5
## One throw of the digger and one trip of the porter there and back.
const DIG := SoldierRig.DIG_TIME
const TRIP := 12.0
const RIVER := Vector2(4.6, 8.4)
const BRIDGE_Z := 0.0
const GUN_AT := Vector3(0.6, 0.0, -4.0)
const TRENCH_X := 0.8
const STORE := Vector3(-5.4, 0.0, -1.2)
const KITCHEN := Vector3(-4.3, 0.0, 3.4)
const TRUCK := Vector3(-3.4, 0.0, -7.6)
const TENT := Vector3(-9.6, 0.0, -5.6)
const HOUSE := Vector3(15.4, 0.6, -6.4)
## Over the soup, in the kitchen's own space.
const POT := Vector3(0, 1.45, -0.2)
const MAX_CASES := 8
## The gun leaves the house alone below this share of its voxels.
const RUIN := 0.85

var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _camera := Camera3D.new()
var _sun := DirectionalLight3D.new()
var _barrel: Node3D
var _gunner: SoldierRig
var _loader: SoldierRig
var _digger: SoldierRig
var _porter: SoldierRig
var _cook: SoldierRig
var _guards: Array[SoldierRig] = []
var _shell: Node3D
var _load_crate: Node3D
var _ladle: MeshInstance3D
var _kitchen: Node3D
var _flash: OmniLight3D
var _smoke: CPUParticles3D
var _dirt: CPUParticles3D
var _burst: CPUParticles3D
## Flying or resting cases: {"node", "speed", "spin"}; speed is zero once a case lies still.
var _cases: Array[Dictionary] = []
var _burst_in := -1.0
## The house on the far bank takes every other shell until it is a proper ruin.
var _house: VoxelBuilding
var _hits_house := false
var _dirt_seen := 0.0


func _ready() -> void:
	_rng.seed = 1944
	_noise.seed = 7
	_noise.frequency = 0.09
	_add_light()
	_add_ground()
	_add_scenery()
	_add_people()
	_add_effects()
	Game.quality_changed.connect(_apply_quality)
	_apply_quality()
	Sounds.flat(self, "amb_meadow", -14.0, true)
	Sounds.flat(self, "amb_front", -10.0, true)
	_process(0.0)


func _apply_quality() -> void:
	_sun.shadow_enabled = Game.shadows()


func _process(delta: float) -> void:
	var before := fmod(_t, CYCLE)
	_t += delta
	var now := fmod(_t, CYCLE)
	if before < SHOT_AT and now >= SHOT_AT:
		_fire()
	if before < LOAD_AT and now >= LOAD_AT:
		Sounds.at(self, "cannon_load", GUN_AT, -6.0)
	_play_work(_t - delta, _t)
	_pose_crew(now)
	_pose_digger()
	_pose_porter()
	_move_cases(delta)
	_flash.light_energy = maxf(0.0, _flash.light_energy - delta * 40.0)
	if _burst_in > 0.0:
		_burst_in -= delta
		if _burst_in <= 0.0:
			_burst.restart()
			Sounds.at(self, "explosion_big", _burst.position, -10.0)
			if _hits_house:
				_house.explode(_burst.position, VoxelBuilding.SHELL)
	for i in _guards.size():
		_guards[i].pose_stand(_t + i * 2.3)
	_pose_cook()
	var sway := Vector3(sin(_t * 0.13) * 0.5, sin(_t * 0.19) * 0.15, 0)
	_camera.look_at_from_position(Vector3(-6.2, 6.0, 9.6) + sway, Vector3(-1.2, 0.6, -1.4))


# --- building the scene ---

func _add_light() -> void:
	var environment := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("6c86a0")
	sky.sky_horizon_color = Color("f0c58e")
	sky.ground_horizon_color = Color("e0b57f")
	sky.ground_bottom_color = Color("7d6a50")
	environment.sky = Sky.new()
	environment.sky.sky_material = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("a9b3c9")
	environment.ambient_light_energy = 0.45
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("e6bd8c")
	environment.fog_density = 0.005
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	_sun.light_color = Color("ffd9a0")
	_sun.light_energy = 1.5
	_sun.rotation_degrees = Vector3(-34, -58, 0)
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 40.0
	add_child(_sun)
	_camera.fov = 48.0
	add_child(_camera)


func _trench_centre(z: float) -> float:
	return TRENCH_X + (0.6 if fposmod(z, 4.0) < 2.0 else 0.0)


func _height(x: float, z: float) -> float:
	var h := _noise.get_noise_2d(x * 2.0, z * 2.0) * 0.35
	if x > RIVER.x - 1.0 and x < RIVER.y + 1.0:
		var depth := minf(x - (RIVER.x - 1.0), (RIVER.y + 1.0) - x)
		return h - clampf(depth, 0.0, 1.6)
	if absf(x - HOUSE.x) < 4.5 and absf(z - HOUSE.z) < 5.5:
		return HOUSE.y
	if x > RIVER.y:
		return h + (x - RIVER.y) * 0.12
	if Vector2(x - GUN_AT.x, z - GUN_AT.z).length() < 2.6 or absf(z - BRIDGE_Z) < 1.0:
		return 0.0
	for flat: Vector3 in [KITCHEN, TRUCK, TENT]:
		if Vector2(x - flat.x, z - flat.z).length() < (4.5 if flat == TENT else 3.0):
			return 0.0
	if z > 1.6 and z < 9.0:
		var off := absf(x - _trench_centre(z))
		if off < 0.6:
			return -1.0
		if off < 1.2 and x > TRENCH_X:
			return 0.4  # the parapet, thrown out towards the enemy
	return h * clampf((Vector2(x - STORE.x, z - STORE.z).length() - 1.5) * 0.5, 0.0, 1.0)


func _ground_color(x: float, z: float, y: float, top: bool) -> Color:
	var grass := Color("7c8a45").lerp(Color("97924e"), _noise.get_noise_2d(x * 5.0, z * 5.0) + 0.5)
	var soil := Color("7a5a3a")
	var color := soil.darkened(clampf(-y * 0.12, 0.0, 0.3))
	if top and y > -0.3:
		var by_trench := z > 1.4 and z < 9.2 and absf(x - _trench_centre(z)) < 1.3
		var road := absf(z - BRIDGE_Z + _noise.get_noise_1d(x * 4.0) * 0.8) < 0.9
		if by_trench:
			color = soil.lightened(0.08)
		elif road:
			color = Color("a08558")
		else:
			color = grass
	elif top and x > RIVER.x - 1.0:
		color = Color("a89668")
	return color.lightened(_rng.randf_range(0.0, 0.07))


func _add_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.mesh = VoxelGround.build(Rect2(-15, -15, 38, 25), -2.2, _height, _ground_color)
	add_child(ground)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(RIVER.y - RIVER.x + 1.0, 25)
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color("5d8494")
	surface.roughness = 0.15
	plane.material = surface
	water.mesh = plane
	water.position = Vector3((RIVER.x + RIVER.y) * 0.5, -0.75, -2.5)
	add_child(water)


func _add_scenery() -> void:
	var s := LowPoly.new()
	var wood := Color("8a6a43")
	# the bridge
	for i in 22:
		s.box(Vector3(RIVER.x - 1.0 + i * 0.27, 0.06, BRIDGE_Z), Vector3(0.24, 0.1, 2.0),
			wood.lightened(_rng.randf_range(-0.1, 0.12)))
	for z: float in [-0.95, 0.95]:
		s.box(Vector3(6.5, -0.08, BRIDGE_Z + z * 0.8), Vector3(6.0, 0.2, 0.2), wood.darkened(0.3))
		s.box(Vector3(6.5, 0.75, BRIDGE_Z + z), Vector3(5.8, 0.09, 0.09), wood)
		for i in 5:
			s.box(Vector3(3.9 + i * 1.3, 0.4, BRIDGE_Z + z), Vector3(0.11, 0.75, 0.11), wood.darkened(0.1))
			if i in [1, 2, 3]:
				s.box(Vector3(3.9 + i * 1.3, -1.0, BRIDGE_Z + z * 0.8), Vector3(0.22, 1.9, 0.22), wood.darkened(0.3))
	s.attach(self)
	for z: float in [-1.42, 1.42]:
		_place("sandbags_straight", GUN_AT + Vector3(1.75, 0, z), PI / 2)
	_place("sandbags_straight", Vector3(2.8, 0, -2.0), PI / 2)
	for i in 4:
		var at := Vector3(3.2, 0, 2.6 + i * 2.0)
		at.y = _height(at.x, at.z)
		_place("barbed_wire", at, PI / 2)
	for at: Vector3 in [Vector3(-0.6, 0, -0.4), Vector3(-0.55, 0, -1.0), Vector3(-0.6, 0.34, -0.7), Vector3(-1.5, 0, -0.6)]:
		_place("ammo_crate", STORE + at, _rng.randf_range(-0.12, 0.12))
	for i in 3:
		_place("ammo_crate", GUN_AT + Vector3(-1.9, 0.34 * (i / 2), 1.2 + 0.55 * (i % 2)), 0.1 * i)
	_place("big_tent", TENT, 0.5)
	for part: String in ["truck", "truck_cover"]:
		_place(part, TRUCK, -2.1)
	_kitchen = _place("field_kitchen", KITCHEN, -2.0)
	var bones: Skeleton3D = _kitchen.find_children("*", "Skeleton3D")[0]
	bones.set_bone_pose_rotation(bones.find_bone("lid"), Quaternion(Vector3.RIGHT, 1.7))
	_house = VoxelBuilding.create("house")
	_house.rotation.y = PI / 2
	add_child(_house)
	_house.position = HOUSE
	_house.part_landed.connect(_on_part_landed)
	_add_trees()


func _place(model: String, at: Vector3, turn: float) -> Node3D:
	var node := SoldierRig.load_model(model, self)
	node.position = at
	node.rotation.y = turn
	return node


## Trees on the far bank and behind the camp: one draw call per kind.
func _add_trees() -> void:
	var kinds := {"tree_spruce": [] as Array[Transform3D], "tree_birch": [] as Array[Transform3D],
		"tree_oak": [] as Array[Transform3D]}
	for i in 40:
		var at := Vector3(_rng.randf_range(10.5, 22.0), 0, _rng.randf_range(-14.0, 9.0))
		if i > 29:
			at = Vector3(_rng.randf_range(-14.0, 2.5), 0, _rng.randf_range(-14.5, -11.0))
		var clear := Vector2(at.x - HOUSE.x, at.z - HOUSE.z)
		if absf(clear.x) < 6.0 and absf(clear.y) < 7.0:
			continue
		at.y = _height(at.x, at.z) - 0.1
		var kind: String = ["tree_spruce", "tree_spruce", "tree_birch", "tree_spruce", "tree_oak"][i % 5]
		kinds[kind].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(
			Vector3.ONE * _rng.randf_range(0.5, 0.8)), at))
	for kind: String in kinds:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _mesh_of(kind)
		many.instance_count = kinds[kind].size()
		for i in many.instance_count:
			many.set_instance_transform(i, kinds[kind][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = LowPoly.material()
		add_child(node)


static func _mesh_of(model: String) -> Mesh:
	var scene: Node = (load("res://assets/models/%s.glb" % model) as PackedScene).instantiate()
	var mesh := (scene.find_children("*", "MeshInstance3D")[0] as MeshInstance3D).mesh
	scene.free()
	return mesh


func _soldier(body: String, at: Vector3, look_at_point: Vector3) -> SoldierRig:
	var soldier := SoldierRig.new(body)
	add_child(soldier)
	soldier.position = at
	soldier.rotation.y = _towards(at, look_at_point)
	return soldier


## The turn of someone at [param at] who looks at [param point].
static func _towards(at: Vector3, point: Vector3) -> float:
	return atan2(at.x - point.x, at.z - point.z)


func _add_people() -> void:
	_place("gun_carriage", GUN_AT, -PI / 2)
	_barrel = _place("gun_barrel", GUN_AT + Vector3(0, 0.88, 0), -PI / 2)
	_gunner = _soldier("soldier", GUN_AT + Vector3(-0.65, 0, -0.52), GUN_AT + Vector3(9, 0, -0.52))
	_loader = _soldier("carrier", GUN_AT + Vector3(-0.85, 0, 0.62), GUN_AT)
	_shell = _place("shell", GUN_AT, -PI / 2)
	_digger = _soldier("engineer", Vector3(_trench_centre(4.4), -1.0, 4.4), Vector3(_trench_centre(4.4), 0, 8.0))
	_porter = _soldier("mechanic", STORE, GUN_AT)
	_load_crate = SoldierRig.load_model("ammo_crate", _porter.skeleton)
	for post: Array in [["soldier", Vector3(2.0, 0, -1.9), Vector3(12, 0, -1.0)],
			["machine_gunner", Vector3(_trench_centre(2.6), -0.6, 2.6), Vector3(12, 0, 3)],
			["medic", Vector3(_trench_centre(7.4), -0.6, 7.4), Vector3(12, 0, 7)]]:
		_guards.append(_soldier(post[0], post[1], post[2]))
	_guards[1].take("machine_gun")
	_cook = _soldier("cook", _kitchen.to_global(Vector3(-0.3, 0, -1.0)), _kitchen.to_global(POT))
	var ladle := LowPoly.new()
	ladle.prism(Vector3(0, -0.45, 0), 0.018, 0.018, 0.6, 5, Color("8a6a43"))
	ladle.prism(Vector3(0, -0.52, 0), 0.05, 0.07, 0.08, 7, Color("7d8080"))
	_ladle = ladle.attach(self)


func _particles(amount: int, life: float, size: float, color: Color, one_shot: bool,
		at := Vector3.ZERO) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.emitting = not one_shot
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.particle_flag_rotate_y = true
	p.angle_max = 360.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 0.5))
	shrink.add_point(Vector2(0.3, 1))
	shrink.add_point(Vector2(1, 0))
	p.scale_amount_curve = shrink
	add_child(p)
	return p


func _add_effects() -> void:
	_flash = OmniLight3D.new()
	_flash.light_color = Color("ffbe5c")
	_flash.light_energy = 0.0
	_flash.omni_range = 7.0
	add_child(_flash)
	_smoke = _particles(26, 1.6, 0.34, Color(0.72, 0.69, 0.63, 0.8), true)
	_smoke.explosiveness = 0.95
	_smoke.direction = Vector3.RIGHT
	_smoke.spread = 24.0
	_smoke.initial_velocity_min = 1.0
	_smoke.initial_velocity_max = 6.0
	_smoke.damping_min = 4.0
	_smoke.damping_max = 6.0
	_smoke.gravity = Vector3(0, 0.7, 0)
	_burst = _particles(40, 1.5, 0.26, Color("80603f"), true)
	_burst.explosiveness = 1.0
	_burst.direction = Vector3.UP
	_burst.spread = 32.0
	_burst.initial_velocity_min = 3.0
	_burst.initial_velocity_max = 8.0
	_burst.gravity = Vector3(0, -9.8, 0)
	_dirt = _particles(12, 0.8, 0.1, Color("7a5a3a"), true)
	_dirt.explosiveness = 0.9
	_dirt.direction = Vector3(1, 1.6, 0.2)
	_dirt.spread = 14.0
	_dirt.initial_velocity_min = 3.0
	_dirt.initial_velocity_max = 4.2
	_dirt.gravity = Vector3(0, -9.8, 0)
	var steam := _particles(14, 3.0, 0.2, Color(1, 1, 1, 0.45), false, _kitchen.to_global(POT - Vector3(0, 0.2, 0)))
	steam.direction = Vector3.UP
	steam.spread = 12.0
	steam.initial_velocity_min = 0.4
	steam.initial_velocity_max = 0.8
	steam.gravity = Vector3(0.15, 0.1, 0)


# --- the show ---

func _fire() -> void:
	Sounds.at(self, "cannon_shot", GUN_AT, -5.0)
	var muzzle := _barrel.to_global(Vector3(0, 0, -2.3))
	_flash.position = muzzle
	_flash.light_energy = 8.0
	_smoke.position = muzzle
	_smoke.restart()
	_burst.position = _pick_target(muzzle)
	_burst_in = 0.35
	if _cases.size() >= MAX_CASES:
		(_cases.pop_front()["node"] as Node3D).queue_free()
	var node := _place("shell_case", _barrel.to_global(Vector3(0, 0, 0.35)), -PI / 2)
	_cases.append({"node": node, "spin": _rng.randf_range(6.0, 11.0),
		"speed": Vector3(_rng.randf_range(-2.6, -1.7), _rng.randf_range(1.8, 2.6), _rng.randf_range(-0.9, 0.1))})


## The shovel bites once per throw; the porter puts his crate down at the gun, halfway through his trip.
func _play_work(before: float, now: float) -> void:
	if _passed(before, now, DIG, DIG * 0.25):
		Sounds.at(self, ["dig_a", "dig_b"][_rng.randi() % 2], _digger.position, -9.0)
	if _passed(before, now, TRIP, TRIP * 0.48):
		Sounds.at(self, "crate_drop", _porter.position, -8.0)


## Whether a clock repeating every period went past the given moment.
static func _passed(before: float, now: float, period: float, moment: float) -> bool:
	return floorf((now - moment) / period) > floorf((before - moment) / period)


func _pick_target(muzzle: Vector3) -> Vector3:
	_hits_house = not _hits_house and _house.integrity() > RUIN
	if _hits_house:
		var aim := HOUSE + Vector3(0, _rng.randf_range(0.8, 5.5), _rng.randf_range(-4.0, 4.0))
		var found := _house.raycast(muzzle, aim)
		if not found.is_empty():
			return found["position"]
		_hits_house = false
	var ground := Vector3(_rng.randf_range(10.5, 12.0), 0, _rng.randf_range(-11.0, -2.0))
	ground.y = _height(ground.x, ground.z)
	return ground


func _on_part_landed(point: Vector3, voxels: int) -> void:
	if voxels > 60:
		Sounds.at(self, "wall_collapse", point, -9.0)


func _move_cases(delta: float) -> void:
	for case in _cases:
		var speed: Vector3 = case["speed"]
		if speed == Vector3.ZERO:
			continue
		var node: Node3D = case["node"]
		speed.y -= 9.8 * delta
		node.position += speed * delta
		node.rotate_object_local(Vector3.RIGHT, float(case["spin"]) * delta)
		var ground := _height(node.position.x, node.position.z) + 0.06
		if node.position.y < ground and speed.y < 0.0:
			node.position.y = ground
			if not case.has("rang"):
				case["rang"] = true
				Sounds.at(self, "case_big", node.position, -8.0)
			speed = Vector3(speed.x * 0.5, -speed.y * 0.4, speed.z * 0.5)
			case["spin"] = float(case["spin"]) * 0.5
			if speed.y < 0.5:
				speed = Vector3.ZERO
				node.rotation = Vector3(0, _rng.randf() * TAU, 0)
		case["speed"] = speed


func _pose_crew(now: float) -> void:
	# the barrel jumps back at once and slides home slowly
	var since := now - SHOT_AT
	var recoil := 0.0 if since < 0.0 else 0.4 * maxf(0.0, 1.0 - since / 0.7)
	_barrel.position = GUN_AT + Vector3(-recoil, 0.88, 0)
	# the gunner turns the aiming wheel and pulls the trigger
	var wheel := _gunner.to_local(GUN_AT + Vector3(-0.17, 0.80, -0.265))
	var round_it := Vector3(0, sin(_t * 5.0), cos(_t * 5.0)) * (0.07 if now < 3.0 else 0.0)
	var pull := Vector3(0, 0, 0.12 if absf(since) < 0.15 else 0.0)
	_gunner.pose_work(0.42, 0.0, Vector3(-0.10, 0.86, -0.42), wheel + round_it + pull)
	# the loader: turns to the crates, bends, brings the shell, pushes it in, covers his ears
	var crates := _towards(_loader.position, GUN_AT + Vector3(-1.9, 0, 1.2))
	var gun := _towards(_loader.position, GUN_AT + Vector3(-0.35, 0, 0))
	var to_crates := smoothstep(0.0, 0.7, now) * (1.0 - smoothstep(1.8, 2.4, now))
	var bend := smoothstep(0.6, 1.2, now) * (1.0 - smoothstep(1.3, 1.8, now)) * 0.9
	var push := smoothstep(LOAD_AT, LOAD_AT + 0.5, now) * (1.0 - smoothstep(3.1, 3.4, now))
	var ears := smoothstep(3.2, 3.6, now) * (1.0 - smoothstep(4.6, 5.0, now))
	_loader.rotation.y = lerp_angle(gun, crates, to_crates)
	var held := _loader.to_global(Vector3(0, 1.0 - bend * 0.45, -0.40 - bend * 0.12))
	_shell.position = held.lerp(GUN_AT + Vector3(-0.18, 0.88, 0), push)
	_shell.visible = now > 1.25 and now < LOAD_AT + 0.5
	var hands: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		var at := _loader.to_local(_shell.position + Vector3(-0.12, -0.03, 0)) + Vector3(0.05 * x, 0, 0)
		if not _shell.visible:
			at = Vector3(0.22 * x, 0.95 - bend * 0.4, -0.36)
		hands.append(at.lerp(Vector3(0.25 * x, 1.47, -0.03), ears))
	_loader.pose_work(bend + push * 0.45 + ears * 0.12, 0.0, hands[0], hands[1])


func _pose_digger() -> void:
	_digger.pose_dig(_t)
	# the soil leaves the blade halfway through the swing
	if _passed(_dirt_seen, _t, DIG, DIG * 0.62):
		_dirt.position = _digger.to_global(Vector3(-0.6, 1.3, -0.5))
		_dirt.restart()
	_dirt_seen = _t


func _pose_porter() -> void:
	# to the gun with a crate, back with empty hands
	var from := STORE + Vector3(0.4, 0, 0.3)
	var to := GUN_AT + Vector3(-2.8, 0, 1.5)
	var p := fmod(_t, TRIP) / (TRIP * 0.5)
	var loaded := p < 1.0
	var k := clampf((p if loaded else p - 1.0) * 1.15 - 0.075, 0.0, 1.0)
	var at := from.lerp(to, k) if loaded else to.lerp(from, k)
	at.y = _height(at.x, at.z)
	_porter.position = at
	_porter.rotation.y = lerp_angle(_porter.rotation.y, _towards(from, to) if loaded else _towards(to, from), 0.15)
	var walking := k > 0.0 and k < 1.0
	_load_crate.visible = loaded
	if loaded:
		_porter.pose_carry(_t, _load_crate, walking)
	elif walking:
		_porter.pose_stroll(_t)
	else:
		_porter.pose_work(0.5, 0.0, Vector3(-0.3, 0.7, -0.4), Vector3(0.3, 0.7, -0.4))


## The cook stirs the soup.
func _pose_cook() -> void:
	var pot := _kitchen.to_global(POT) + Vector3(cos(_t * 2.4), 0, sin(_t * 2.4)) * 0.09
	_ladle.position = pot
	_ladle.rotation = Vector3(0.12 * sin(_t * 2.4), 0, 0.12 * cos(_t * 2.4))
	var hand := _cook.to_local(pot)
	_cook.pose_work(0.18, 0.0, Vector3(-0.24, 0.95, -0.24), hand)
