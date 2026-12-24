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
const DIG := 2.2
const TRIP := 12.0
const RIVER := Vector2(4.6, 8.4)
const BRIDGE_Z := 0.0
const GUN_AT := Vector3(0.6, 0.0, -4.0)
const TRENCH_X := 0.8
const STORE := Vector3(-5.4, 0.0, -1.2)
const MAX_CASES := 8

var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _camera := Camera3D.new()
var _sun := DirectionalLight3D.new()
var _gun: FieldGunModel
var _gunner: SoldierModel
var _loader: SoldierModel
var _digger: SoldierModel
var _porter: SoldierModel
var _guards: Array[SoldierModel] = []
var _shell: MeshInstance3D
var _load_crate: MeshInstance3D
var _flash: OmniLight3D
var _smoke: CPUParticles3D
var _dirt: CPUParticles3D
var _burst: CPUParticles3D
var _case_mesh: ArrayMesh
## Flying or resting cases: {"node", "speed", "spin"}; speed is zero once a case lies still.
var _cases: Array[Dictionary] = []
var _burst_in := -1.0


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
	for i in _guards.size():
		_guards[i].head.rotation.y = sin(_t * 0.5 + i * 2.0) * 0.6
		_guards[i].body.position.y = 0.72 + sin(_t * 1.8 + i) * 0.008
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
	if x > RIVER.y:
		return h + (x - RIVER.y) * 0.12
	if Vector2(x - GUN_AT.x, z - GUN_AT.z).length() < 2.6 or absf(z - BRIDGE_Z) < 1.0:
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
	# sandbags in front of the gun (a gap for the barrel) and by the bridge
	for row in 3:
		for i in 9:
			var z := GUN_AT.z - 2.0 + i * 0.5 + (0.25 if row % 2 else 0.0)
			if absf(z - GUN_AT.z) > 0.55 or row == 0:
				_sandbag(s, Vector3(GUN_AT.x + 1.7, 0.12 + row * 0.21, z), PI / 2)
		for i in 4:
			_sandbag(s, Vector3(2.7, 0.12 + row * 0.21, -1.55 - i * 0.5 + row * 0.12), PI / 2)
	# barbed wire and stakes on the bank
	for i in 9:
		var at := Vector3(3.3, 0.0, 2.0 + i * 0.85)
		s.box(at + Vector3(0, 0.4, 0), Vector3(0.07, 0.95, 0.07), wood.darkened(0.25), Basis(Vector3.RIGHT, 0.6))
		s.box(at + Vector3(0, 0.4, 0), Vector3(0.07, 0.95, 0.07), wood.darkened(0.25), Basis(Vector3.RIGHT, -0.6))
	s.box(Vector3(3.3, 0.42, 5.4), Vector3(0.02, 0.02, 7.2), Color("4b4b48"))
	s.box(Vector3(3.3, 0.68, 5.4), Vector3(0.02, 0.02, 7.2), Color("4b4b48"))
	# the store: a tent and crates
	var canvas := Color("8b8654")
	var tent := STORE + Vector3(-2.2, 0, -2.2)
	for x: float in [-1.0, 1.0]:
		s.box(tent + Vector3(0.72 * x, 0.85, 0), Vector3(0.06, 2.25, 3.2), canvas.darkened(0.08 if x > 0 else 0.0),
			Basis(Vector3.BACK, 0.7 * x))
	s.box(tent + Vector3(0, 0.85, -1.5), Vector3(1.5, 1.6, 0.05), canvas.darkened(0.3), Basis.IDENTITY, 0.1)
	for at: Vector3 in [Vector3(0, 0.2, 0), Vector3(0.05, 0.2, -0.7), Vector3(0, 0.6, -0.3), Vector3(-0.8, 0.2, -0.2)]:
		_crate(s, STORE + at + Vector3(-0.6, 0, -0.4))
	for i in 3:
		_crate(s, GUN_AT + Vector3(-1.9, 0.2 + 0.4 * (i / 2), 1.25 + 0.75 * (i % 2)))
	# the field kitchen
	var kitchen := Vector3(-4.6, 0, 3.6)
	s.prism(kitchen + Vector3(0, 0.35, 0), 0.42, 0.5, 0.6, 10, Color("4a4d44"))
	s.prism(kitchen + Vector3(0, 0.9, 0), 0.44, 0.44, 0.08, 10, Color("b5652f"))
	s.prism(kitchen + Vector3(0.55, 0.3, 0), 0.08, 0.08, 1.6, 6, Color("33362b"))
	for i in 3:
		s.prism(kitchen + Vector3(cos(i * 2.1) * 0.35, 0, sin(i * 2.1) * 0.35), 0.05, 0.05, 0.4, 5, Color("33362b"))
	# the far bank and the edges: trees
	for i in 34:
		var at := Vector3(_rng.randf_range(11.0, 22.0), 0, _rng.randf_range(-14.0, 8.0))
		if i > 25:
			at = Vector3(_rng.randf_range(-14.0, 2.0), 0, _rng.randf_range(-14.0, -9.5))
		at.y = _height(at.x, at.z) - 0.1
		_tree(s, at, _rng.randf_range(0.8, 1.4))
	s.attach(self)


func _sandbag(s: LowPoly, at: Vector3, turn: float) -> void:
	s.box(at, Vector3(0.52, 0.22, 0.3), Color("b9a273").darkened(_rng.randf_range(0.0, 0.16)),
		Basis(Vector3.UP, turn + _rng.randf_range(-0.12, 0.12)), 0.86)


func _crate(s: LowPoly, at: Vector3) -> void:
	s.box(at, Vector3(0.7, 0.36, 0.42), Color("7b7343"))
	for x: float in [-0.24, 0.24]:
		s.box(at + Vector3(x, 0, 0), Vector3(0.07, 0.39, 0.45), Color("5f5733"))


func _tree(s: LowPoly, at: Vector3, size: float) -> void:
	var green := Color("56703a").lerp(Color("7d7f3e"), _rng.randf())
	s.prism(at, 0.16 * size, 0.12 * size, 1.0 * size, 6, Color("5d4430"))
	for i in 3:
		s.prism(at + Vector3(0, (0.8 + i * 0.75) * size, 0), (1.05 - i * 0.25) * size, 0.12 * size * (2 - i),
			1.05 * size, 7, green.lightened(i * 0.05), Basis(Vector3.UP, i * 0.7))


func _soldier(at: Vector3, look_at_point: Vector3) -> SoldierModel:
	var soldier := SoldierModel.new()
	add_child(soldier)
	soldier.position = at
	soldier.rotation.y = atan2(at.x - look_at_point.x, at.z - look_at_point.z)
	return soldier


func _add_people() -> void:
	_gun = FieldGunModel.new()
	add_child(_gun)
	_gun.position = GUN_AT
	_gun.rotation.y = -PI / 2
	_gunner = _soldier(GUN_AT + Vector3(-0.45, 0, -0.62), GUN_AT + Vector3(9, 0, -0.62))
	_loader = _soldier(GUN_AT + Vector3(-1.0, 0, 0.75), GUN_AT + Vector3(-0.4, 0, 0))
	var shell := LowPoly.new()
	shell.prism(Vector3(0, 0, 0.2), 0.055, 0.055, 0.4, 7, Color("c99a3c"), Basis(Vector3.RIGHT, -PI / 2))
	shell.prism(Vector3(0, 0, -0.2), 0.05, 0.0, 0.2, 7, Color("4c5233"), Basis(Vector3.RIGHT, -PI / 2))
	_shell = shell.attach(_loader.body, Vector3(0, 0.3, -0.48))
	_shell.rotation.y = PI / 2

	_digger = _soldier(Vector3(_trench_centre(4.4), -1.0, 4.4), Vector3(_trench_centre(4.4), 0, 8.0))
	var shovel := LowPoly.new()
	shovel.box(Vector3(0, 0, -0.2), Vector3(0.05, 0.05, 1.2), Color("8a6a43"))
	shovel.box(Vector3(0, -0.02, -0.92), Vector3(0.26, 0.04, 0.32), Color("6d7070"))
	shovel.attach(_digger.body, Vector3(0, 0.18, -0.35)).rotation.x = -0.5

	_porter = _soldier(STORE, GUN_AT)
	var crate := LowPoly.new()
	_crate(crate, Vector3.ZERO)
	_load_crate = crate.attach(_porter.body, Vector3(0, 0.22, -0.46))

	for post: Array in [[Vector3(2.0, 0, -1.9), Vector3(12, 0, -1.0)], [Vector3(_trench_centre(2.6), -0.6, 2.6), Vector3(12, 0, 3)],
			[Vector3(_trench_centre(7.4), -0.6, 7.4), Vector3(12, 0, 7)]]:
		var guard := _soldier(post[0], post[1])
		guard.arm_r.rotation = Vector3(1.0, 0, -0.35)
		guard.arm_l.rotation = Vector3(1.35, 0, 0.45)
		var rifle := LowPoly.new()
		rifle.box(Vector3(0, 0, 0.12), Vector3(0.06, 0.1, 0.6), Color("7a5230"))
		rifle.box(Vector3(0, 0.03, -0.45), Vector3(0.035, 0.035, 0.7), Color("33362b"))
		rifle.attach(guard.body, Vector3(0.1, 0.34, -0.45))
		_guards.append(guard)
	# the cook, stirring the soup
	var cook := _soldier(Vector3(-5.5, 0, 3.6), Vector3(-4.6, 0, 3.6))
	cook.position.y = _height(-5.5, 3.6)
	cook.arm_r.rotation.x = 1.2
	cook.arm_l.rotation.x = 0.4
	_guards.append(cook)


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
	var steam := _particles(14, 3.0, 0.2, Color(1, 1, 1, 0.45), false, Vector3(-4.05, 2.0, 3.6))
	steam.direction = Vector3.UP
	steam.spread = 12.0
	steam.initial_velocity_min = 0.4
	steam.initial_velocity_max = 0.8
	steam.gravity = Vector3(0.15, 0.1, 0)
	var case_shape := LowPoly.new()
	case_shape.prism(Vector3(0, -0.2, 0), 0.06, 0.05, 0.4, 7, Color("d9a944"))
	_case_mesh = case_shape.commit()


# --- the show ---

func _fire() -> void:
	Sounds.at(self, "cannon_shot", GUN_AT, -5.0)
	_flash.position = _gun.muzzle()
	_flash.light_energy = 8.0
	_smoke.position = _gun.muzzle()
	_smoke.restart()
	var target := Vector3(_rng.randf_range(12.0, 15.0), 0, _rng.randf_range(-9.0, -3.0))
	target.y = _height(target.x, target.z)
	_burst.position = target
	_burst_in = 0.35
	if _cases.size() >= MAX_CASES:
		(_cases.pop_front()["node"] as Node3D).queue_free()
	var node := MeshInstance3D.new()
	node.mesh = _case_mesh
	add_child(node)
	node.position = _gun.breech()
	node.rotation.z = PI / 2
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


func _move_cases(delta: float) -> void:
	for case in _cases:
		var speed: Vector3 = case["speed"]
		if speed == Vector3.ZERO:
			continue
		var node: Node3D = case["node"]
		speed.y -= 9.8 * delta
		node.position += speed * delta
		node.rotate_z(float(case["spin"]) * delta)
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
				node.rotation = Vector3(0, node.rotation.y + _rng.randf() * PI, PI / 2)
		case["speed"] = speed


func _pose_crew(now: float) -> void:
	# the barrel jumps back at once and slides home slowly
	var since := now - SHOT_AT
	_gun.barrel.position.z = 0.0 if since < 0.0 else 0.45 * maxf(0.0, 1.0 - since / 0.7)
	_gunner.body.rotation.x = -0.35
	_gunner.reach(1.3)
	_gunner.arm_r.rotation.x = 1.3 + (0.35 if absf(since) < 0.15 else 0.0)
	# the loader: turns to the crates, bends, brings the shell, pushes it in, covers his ears
	var to_gun := atan2(-0.6, 0.75)
	var to_crates := PI / 2 + 0.7
	var bend := 0.0
	var arms := 0.3
	var turn := to_gun
	if now < 0.8:
		turn = lerp_angle(to_gun, to_crates, smoothstep(0.0, 0.8, now))
	elif now < 1.8:
		turn = to_crates
		bend = sin((now - 0.8) * PI) * 0.9
		arms = 1.1
	elif now < 2.6:
		turn = lerp_angle(to_crates, to_gun, smoothstep(1.8, 2.6, now))
		arms = 1.1
	elif now < 3.2:
		bend = sin((now - 2.6) / 0.6 * PI) * 0.35
		arms = 1.4
	elif now < 4.6:
		arms = lerpf(1.4, 2.75, smoothstep(3.2, 3.6, now))
		bend = 0.2
	_loader.rotation.y = turn
	_loader.body.rotation.x = -bend
	_loader.reach(arms)
	_shell.visible = now > 1.3 and now < 2.9


func _pose_digger() -> void:
	# dig down, heave up, throw over the parapet
	var p := fmod(_t, DIG) / DIG
	var bend := 0.0
	var turn := 0.0
	if p < 0.45:
		bend = sin(p / 0.45 * PI * 0.5) * 0.85
	elif p < 0.65:
		var k := smoothstep(0.45, 0.65, p)
		bend = lerpf(0.85, -0.1, k)
		turn = k * 0.9
	else:
		turn = 0.9 * (1.0 - smoothstep(0.75, 1.0, p))
	_digger.body.rotation = Vector3(-bend, turn, 0)
	_digger.reach(0.95)
	if p >= 0.6 and not _dirt.emitting and p < 0.65:
		_dirt.position = _digger.position + Vector3(0.4, 1.3, 0.6)
		_dirt.restart()


func _pose_porter() -> void:
	# to the gun with a crate, back with empty hands
	var from := STORE + Vector3(0.3, 0, 0.2)
	var to := GUN_AT + Vector3(-2.7, 0, 1.5)
	var p := fmod(_t, TRIP) / (TRIP * 0.5)
	var loaded := p < 1.0
	var k := clampf((p if loaded else p - 1.0) * 1.15 - 0.075, 0.0, 1.0)
	var at := from.lerp(to, k) if loaded else to.lerp(from, k)
	at.y = _height(at.x, at.z)
	_porter.position.x = at.x
	_porter.position.z = at.z
	_porter.position.y = at.y
	var way := (to - from) if loaded else (from - to)
	_porter.rotation.y = lerp_angle(_porter.rotation.y, atan2(-way.x, -way.z), 0.15)
	var moving := k > 0.0 and k < 1.0
	_porter.stride(_t * 8.0, 0.55 if moving else 0.0, not loaded)
	if loaded:
		_porter.reach(1.05)
	_load_crate.visible = loaded
