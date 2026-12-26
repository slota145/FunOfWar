extends "res://tests/test_base.gd"
## Pits for machine guns, mortars, guns and tanks: digging them, what jumps into them, and the mortar itself.

const DT := 1.0 / 30.0

var _battle: Control
var _yard: Node3D


func run() -> void:
	seed(8)
	change_scene_to_file(game.BRIDGE)
	await wait_frames(3)
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.field.terrain.threaded = false
	_yard = _battle.yard
	if OS.get_cmdline_user_args().has("tank"):
		_conjure("pit_tank", Vector3(-10, 0, 22))
	else:
		await _check_digging()
		_check_pits()
		await _check_gun()
		await _check_mortar()
	await _check_tank()


func _play(seconds: float, done := Callable()) -> float:
	var t := 0.0
	while t < seconds and not (done.is_valid() and done.call()):
		_battle._process(DT)
		_battle.field._process(DT)
		t += DT
		if roundi(t / DT) % 40 == 0:
			await process_frame
	return t


## A place where it fits, looking for it around a point.
func _place(kind: String, near: Vector3) -> Vector3:
	for ring in 14:
		for i in 12:
			var at: Vector3 = _battle._on_ground(near + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0) * ring)
			if _yard.fits(kind, at, 0.0):
				return at
	return Vector3.INF


func _conjure(kind: String, near: Vector3) -> Dictionary:
	var at := _place(kind, near)
	_yard.add_plan(kind, at, 0.0)
	_yard.conjure([] as Array[PlayerSoldier])
	return _yard.dugouts.pits[-1]


func _depth(at: Vector3) -> float:
	return -_battle.field.terrain.change_at(at.x, at.z)


func _check_digging() -> void:
	_battle._on_pressed("build")
	_battle._on_pressed("pit_mg")
	check(_battle.controls.mode == "draw", "a pit is placed with a finger")
	_battle.planner.planner_at = Vector3(9, 0, 30)
	var at := _place("pit_mg", Vector3(9, 0, 15))
	_battle.planner.down(at, 1.0)
	_battle.planner.up()
	check(_battle.planner.ghosts.size() == 1 and _battle.planner.front(_battle.planner.ghosts[0]).z < -0.5, "a tap is enough, and it looks away from the player")
	_battle._on_pressed("accept")
	_battle._on_pressed("cancel")
	_battle._on_pressed("cancel")
	check(_yard.plans.size() == 1, "it becomes a plan")
	var t := await _play(200.0, func() -> bool: return _yard.plans.is_empty())
	check(_yard.dugouts.pits.size() == 1, "Zenek and Mietek dig it (%.0f s)" % t)
	check(_depth(at) >= 0.49 and _depth(at) < 0.8, "half a metre deep (%.2f)" % _depth(at))
	check(_yard.dugouts.pits[0]["node"] != null, "with boards along its walls")
	check(not _yard.fits("barracks", at, 0.0) and not _yard.fits("sandbags", at, 0.0), "nothing else is built in it")
	t = 0.0
	var tank := _place("pit_tank", Vector3(-10, 0, 22))
	_yard.add_plan("pit_tank", tank, 0.0)
	t = await _play(400.0, func() -> bool: return _yard.plans.is_empty())
	check(_yard.plans.is_empty() and _depth(tank) >= 0.99, "a pit for a tank takes them longer (%.0f s)" % t)
	for man: Node3D in _battle.helpers.map(func(h: RefCounted) -> Node3D: return h.body):
		man.position = _battle._on_ground(tank)
	t = await _play(20.0, func() -> bool: return _battle.helpers.all(func(h: RefCounted) -> bool: return _depth(h.body.position) < 0.3))
	check(t < 19.0, "and they get out of it")


func _check_pits() -> void:
	for kind: String in ["pit_mortar", "pit_gun"]:
		var pit := _conjure(kind, Vector3(16, 0, 17) if kind == "pit_mortar" else Vector3(-18, 0, 14))
		check(pit["kind"] == kind and pit["node"] != null, "%s is dug" % kind)
		var worst := 9.0
		for spot: Vector4 in Dugout.spots(kind, pit["at"], pit["yaw"], pit["half"]):
			worst = minf(worst, pit["at"].y - _battle.field.terrain.height_at(spot.x, spot.z) - spot.w * 0.25)
		check(absf(worst) < 0.26, "with an even floor, as deep as it should be (%.2f)" % worst)


func _check_gun() -> void:
	var pit: Dictionary = _yard.dugouts.pits.filter(func(p: Dictionary) -> bool: return p["kind"] == "pit_gun")[0]
	_battle._on_pressed("build")
	_battle._on_pressed("gun")
	_battle.planner.down(pit["at"] + Vector3(1.2, 0, 0.9), 1.0)
	_battle.planner.up()
	var ghost: RefCounted = _battle.planner.ghosts[0]
	check(Machine.flat_far(ghost.a, pit["at"]) < 0.01 and ghost.good, "a gun jumps into its pit")
	_battle._on_pressed("accept")
	var gun: Node3D = _battle.guns[0]
	await _play(1.0)
	var t := await _play(120.0, func() -> bool: return not gun.rolling)
	check(not gun.rolling and Machine.flat_far(gun.position, pit["at"]) < 0.3 and gun.position.y < pit["at"].y - 0.4, "its crew rolls it down there (%.0f s)" % t)
	gun._yaw = 0.0
	var from: Vector3 = gun.to_global(gun.axis + Vector3(0, 0, gun.muzzle_z))
	var hit: Dictionary = _battle.field.cast(from, from + Vector3(0, 0, -7), gun)
	check(hit.is_empty(), "and its barrel looks over the edge")


func _check_mortar() -> void:
	var plant := _place("armoury", Vector3(-22, 0, 26))
	var plan: RefCounted = _yard.add_plan("armoury", plant, 0.0)
	_yard.conjure([] as Array[PlayerSoldier])
	check(_yard.arms.is_open(), "the armoury stands")
	var pit: Dictionary = _yard.dugouts.pits.filter(func(p: Dictionary) -> bool: return p["kind"] == "pit_mortar")[0]
	check(_yard.fits("mortar", pit["at"], 0.0), "a mortar fits in its pit")
	plan = _yard.add_plan("mortar", pit["at"], 0.0)
	check(_yard.arms.count_of("make_mortar") == 1, "it is ordered at once")
	_yard.give("scrap", 20)
	var guns: int = _battle.guns.size()
	var t := await _play(240.0, func() -> bool: return not plan in _yard.plans)
	check(_battle.guns.size() == guns + 1 and _battle.guns[-1] is Mortar, "it is made and brought (%.0f s)" % t)
	var mortar: Node3D = _battle.guns[-1]
	_battle.wave = 3
	_battle.start_wave()
	t = await _play(90.0, func() -> bool: return mortar.shots > 2)
	check(mortar.shots > 2, "its crew fires in a battle (%.0f s)" % t)
	check(mortar.crew[0] != null and mortar.crew[0].position.y < pit["at"].y - 0.7, "from deep in the pit")
	# one bomb for a man behind a wall
	var foe: Node3D = _battle.enemies[0].body
	mortar._aim = foe.position
	var before: float = foe.health
	_battle.field.lob("mortar_shell", mortar.muzzle().origin, foe.position, 1, null, 2.0, 9.0, VoxelBuilding.SHELL, Mortar.BLAST)
	var all: Array = _battle.field._grenades.duplicate()
	check(not all.is_empty(), "a bomb is on its way")
	var landed := Vector3.INF
	for i in 90:
		for bomb: Dictionary in _battle.field._grenades:
			if bomb == all[-1]:
				landed = bomb["node"].position
		_battle.field._process(DT)
	check(not is_instance_valid(foe) or foe.health < before or foe.down, "and hits whoever stands there")
	check(mortar.landing(mortar.position + Vector3(0, 0, -3)).distance_to(mortar.position) > 10.0, "never too near")
	_battle.soldier.position = mortar.door()
	_battle._on_pressed("build")
	_battle._on_pressed("cancel")
	_battle._man_gun(mortar)
	_battle.controls.trigger = false
	await _play(0.5)
	check(_battle.manned == mortar, "the player can serve it")
	_battle._leave_gun()


func _check_tank() -> void:
	for i in 60:
		if _battle.phase != "assault":
			break
		_battle.hq = 100.0
		for one: RefCounted in _battle.enemies.duplicate():
			one.body.hurt(1000.0, one.body.position + Vector3(0, 0, 1), null)
		for foe: Node3D in _battle.enemy_tanks:
			foe.hurt(100.0)
		await _play(1.0)
	check(_battle.phase != "assault", "the wave is over")
	var pit: Dictionary = _yard.dugouts.pits.filter(func(p: Dictionary) -> bool: return p["kind"] == "pit_tank")[0]
	var tank := Tank.new(_battle.field, "medium_tank")
	tank.place(_battle._on_ground(Vector3(1.75, 0, 34)), 0.0)
	tank.enlist()
	_battle._on_made(tank)
	for i in 2:
		_battle._welcome(Vector3(-4 + i, 0, 28), _battle.field.buildings[1])
	await _play(4.0)
	_battle.start_wave()
	var t := await _play(100.0, func() -> bool: return Machine.flat_far(tank.position, pit["at"]) < 0.7)
	check(Machine.flat_far(tank.position, pit["at"]) < 0.7, "a helper drives a tank into its pit (%.0f s, %s)" % [t, tank.position])
	await _play(3.0)
	check(tank.position.y < pit["at"].y - 0.6, "only its turret looks out (%.2f)" % (tank.position.y - pit["at"].y))
	check(absf(angle_difference(tank._yaw, pit["yaw"])) < 0.3, "towards the front (%.2f)" % tank._yaw)
