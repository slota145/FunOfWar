extends "res://tests/test_base.gd"
## The factory: guns and tanks are ordered, put together inside, leave through the gate, get their crews and drivers,
## burn fuel, get repaired, and end as scrap.

const DT := 1.0 / 30.0
const HALL := Vector3(-18, 0, 27)

var _battle: Control
var _yard: Node3D
var _plant: Node3D


func run() -> void:
	seed(5)
	change_scene_to_file(game.BRIDGE)
	await wait_frames(3)
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.field.terrain.threaded = false
	_yard = _battle.yard
	_plant = _yard.plant
	_check_words()
	_check_places()
	_build_hall()
	await _check_gun()
	await _check_tank()
	await _check_drivers()
	_check_fuel_and_repairs()
	await _check_heavy_gun()
	await _check_player()
	await _check_wreck()
	_check_queue()


func _play(seconds: float, done := Callable()) -> float:
	var t := 0.0
	while t < seconds and not (done.is_valid() and done.call()):
		_battle._process(DT)
		_battle.field._process(DT)
		t += DT
		if fmod(t, 2.0) < DT:
			await process_frame
	return t


## What lies on the floor of the hall is finished at once.
func _finish() -> void:
	_plant._look = 0.0
	_plant.step(DT)
	for plan: RefCounted in _plant._made():
		plan.got = int(plan.data()["need"])
		plan.strokes = plan.got * int(plan.data()["strokes"])
		_yard._show(plan)


func _check_words() -> void:
	var missing := []
	for language: String in ["en", "pl"]:
		game.set_language(language)
		for key: String in ["PLAN_FACTORY", "HINT_FACTORY", "RAISED_FACTORY", "PLAN_MAKE_GUN", "PLAN_MAKE_HEAVY_GUN", "PLAN_HEAVY_GUN", "PLAN_MEDIUM_TANK",
				"PLAN_HEAVY_TANK", "HINT_HEAVY_GUN", "GUN_READY", "HEAVY_GUN_READY", "TANK_READY", "TANK_NO_DRIVER", "OUR_TANK_DOWN", "SIGN_DAMAGED",
				"USE_REPAIR", "MOOD_REPAIR", "MOOD_GUN", "MOOD_TANK", "MOOD_TANK_FIGHT", "MOOD_TO_TANK", "CLOSED_FACTORY", "CLOSED_QUEUE"]:
			if tr(key) == key:
				missing.append(key)
	check(missing.is_empty(), "the factory has all its words %s" % str(missing))


func _check_places() -> void:
	var places := 0
	for x in range(-36, 37, 4):
		for z in range(12, 40, 3):
			for yaw: float in [0.0, PI / 2, PI, -PI / 2]:
				if _yard.fits("factory", _battle._on_ground(Vector3(x, 0, z)), yaw):
					places += 1
	check(places >= 6, "there is room for a factory (%d places)" % places)
	check(not _plant.may("medium_tank"), "without a factory nothing can be ordered")


func _build_hall() -> void:
	var at := HALL
	var yaw := 0.0
	if not _yard.fits("factory", _battle._on_ground(at), yaw):
		for x in range(-36, 37, 3):
			for z in range(12, 40, 3):
				if _yard.fits("factory", _battle._on_ground(Vector3(x, 0, z)), 0.0):
					at = Vector3(x, 0, z)
	print("  hall at ", at)
	_yard.add_line("factory", _battle._on_ground(at), _battle._on_ground(at) + Vector3(0, 0, -3), 1.0)
	_yard.conjure([] as Array[PlayerSoldier])
	check(_plant.is_open() and _plant.may("medium_tank"), "the factory stands and takes orders")
	check(_plant.house.integrity() > 0.99, "nothing of it falls down by itself (%.3f)" % _plant.house.integrity())
	check(not _yard.fits("sandbags", _plant.house.position + Vector3(0, 0, -7), 0.0), "nobody can close its gate")


func _check_gun() -> void:
	# built by people, with hammers and scrap
	_yard.give("scrap", 20)
	check(_plant.order("make_gun"), "a gun is ordered")
	var t := await _play(240.0, func() -> bool: return _battle.guns.size() == 2)
	check(_battle.guns.size() == 2, "Zenek and Mietek put it together inside the hall (%.0f s)" % t)
	if _battle.guns.size() < 2:
		return
	var gun: Node3D = _battle.guns[1]
	check(gun.rolling, "and it has to be pushed out")
	t = await _play(120.0, func() -> bool: return not gun.rolling)
	check(not gun.rolling and gun.position.distance_to(_plant.house.position) > 8.0, "its crew pushes it out through the gate (%.0f s, %s)" % [t, gun.position.round()])
	await _play(1.0)
	check(_plant.leaving == null, "the hall is free again")
	var at: Vector3 = _battle._on_ground(Vector3(-8, 0, 14))
	_battle.soldier.position = gun.position + Vector3(2, 0, 2)
	check(_battle._gun_to_move() == gun, "the nearest gun is the one to be moved")
	check(gun.roll_to(at, 0.0, _battle._ways), "it can be given a place")
	t = await _play(120.0, func() -> bool: return not gun.rolling)
	check(gun.position.distance_to(at) < 0.5, "and gets there (%.0f s)" % t)


func _check_tank() -> void:
	check(_plant.order("medium_tank"), "a tank is ordered")
	_finish()
	check(_battle.tanks.size() == 1, "and finished")
	var tank: Node3D = _battle.tanks[0]
	check(tank.leaving > 5.0 and tank.side == 1, "it stands in the hall and is ours")
	await _play(20.0, func() -> bool: return tank.leaving <= 0.0)
	check(tank.leaving <= 0.0 and tank.position.distance_to(_plant.exit()) < 1.5, "it leaves on its own tracks (%s)" % tank.position.round())
	check(_plant.house.integrity() > 0.99, "without taking the gate along")


func _check_drivers() -> void:
	var tank: Node3D = _battle.tanks[0]
	for i in 4:
		_battle._welcome(Vector3(4 + i, 0, 24), _battle.field.buildings[1])
	var t := await _play(90.0, func() -> bool: return tank.driver != null and tank.driver.at_wheel)
	check(tank.crew != null, "a helper climbs in by himself (%.0f s)" % t)
	t = await _play(120.0, func() -> bool: return _battle._armour._is_home(tank) and tank.crew == null)
	check(tank.position.z < 25.0 and tank.crew == null, "drives to the bridge, and gets out to do other work (%.0f s, %s)" % [t, tank.position.round()])
	check(tank.fuel < 0.6, "that took fuel (%.2f)" % tank.fuel)
	_battle.wave = 3
	_battle.start_wave()
	t = await _play(60.0, func() -> bool: return tank.crew != null)
	check(tank.crew != null, "when the wave comes he runs back to it (%.0f s)" % t)
	t = await _play(200.0, func() -> bool: return _battle.phase != "assault")
	check(_battle.phase == "quiet", "the wave is beaten (%.0f s, tank %.1f of %.1f, headquarters %.0f)" % [t, tank.health, tank.strength, _battle.hq])


func _check_fuel_and_repairs() -> void:
	var tank: Node3D = _battle.tanks[0]
	var man: Node3D = _battle.soldier
	tank.fuel = 0.0
	check(tank.pace() < 0.5 and tank.runs_dry(), "without fuel it crawls")
	tank.health = tank.strength * 0.5
	man.position = tank.door()
	man.cargo = ""
	man.pick_up("fuel")
	var offer: Dictionary = _yard.what(man.position, "fuel", man)
	check(offer.get("do", "") == "refuel", "the player can pour fuel in (%s)" % str(offer.get("do", "")))
	for i in 400:
		if _yard.act(man, offer, DT):
			break
	check(tank.fuel > 0.4, "and it goes again")
	man.pick_up("scrap")
	offer = _yard.what(man.position, "scrap", man)
	check(offer.get("do", "") == "repair", "scrap mends it (%s)" % str(offer.get("do", "")))
	for i in 600:
		if _yard.act(man, offer, DT):
			break
	check(tank.health > tank.strength * 0.7, "a quarter of its strength for each piece")
	_yard.calm = false
	check(_yard.broken().is_empty(), "nobody hammers on it in a battle")
	_yard.calm = true


func _check_heavy_gun() -> void:
	var tank: Node3D = _battle.tanks[0]
	_yard.give("scrap", 10)
	var t := await _play(90.0, func() -> bool: return not tank.is_damaged())
	check(not tank.is_damaged(), "helpers mend it by themselves (%.0f s)" % t)
	_plant.order("make_heavy_gun")
	_finish()
	var gun: Node3D = _battle.guns[-1]
	check(gun.has_method("_show_axles") and gun.rolling and not gun.placed, "a heavy gun is made")
	t = await _play(150.0, func() -> bool: return not gun.rolling)
	check(not gun.rolling and not gun.placed, "it waits outside for its place (%.0f s)" % t)
	check(_battle._gun_to_move() == gun, "and is the next one to get it")
	var at := Vector3.INF
	for x in range(-14, 15, 2):
		for z in range(12, 24, 2):
			if at == Vector3.INF and _yard.fits("heavy_gun", _battle._on_ground(Vector3(x, 0, z)), 0.0):
				at = _battle._on_ground(Vector3(x, 0, z))
	check(at != Vector3.INF and gun.roll_to(at, 0.0, _battle._ways), "it gets one")
	t = await _play(200.0, func() -> bool: return gun.placed)
	check(gun.placed and gun.position.distance_to(at) < 0.5, "its crew brings it there (%.0f s)" % t)
	check(not gun.can_move() and not gun.roll_to(at + Vector3(3, 0, 0), 0.0, _battle._ways), "where it stays")
	_battle.start_wave()
	t = await _play(60.0, func() -> bool: return gun.has_crew())
	check(gun.has_crew(), "in a battle it finds a crew (%.0f s)" % t)
	var before: int = gun.shots
	gun._aim = gun.to_global(Vector3(0, 1.2, -40))
	gun._look = 100.0
	t = await _play(60.0, func() -> bool: return gun.shots > before)
	check(gun.shots > before, "and fires (%.0f s)" % t)
	await _play(240.0, func() -> bool: return _battle.phase != "assault")
	await _play(1.0)
	check(gun.crew.all(func(m: Node3D) -> bool: return m == null or not _battle.helpers.any(func(h: RefCounted) -> bool: return h.body == m)),
		"after it the helpers go back to work")


func _check_player() -> void:
	var tank: Node3D = _battle.tanks[0]
	_battle.camera.view = 0
	_battle.soldier.position = tank.door()
	_battle._process(DT)
	check(_battle._near == tank, "the player can get into it")
	_battle._on_pressed("use")
	await create_timer(2.5).timeout
	_battle._process(DT)
	check(_battle.tank == tank and not _battle.soldier in _battle.field.people, "he sits in it, safe behind the plates")
	check(tank.gunner == _battle.soldier, "what he hits is his")


func _check_wreck() -> void:
	var tank: Node3D = _battle.tanks[0]
	_yard.loose.clear()
	tank.hurt(100.0)
	check(tank.wrecked and _battle.tank == null and _battle.soldier.visible, "from a burning tank he jumps out")
	check(_battle.soldier.rig.get_parent() == _battle.soldier, "with all his limbs")
	_battle._salvage(tank)
	check(_battle.tanks.is_empty() and _yard.loose.size() == 5, "and the wreck is only scrap")
	await _play(1.0)


func _check_queue() -> void:
	for i in 6:
		_plant.order("heavy_tank")
	check(_plant.count_of("heavy_tank") == 2 and not _plant.may("heavy_tank"), "no more than two heavy tanks")
	check(_plant.order("medium_tank") and _plant.order("medium_tank") and not _plant.may("medium_tank"), "the queue takes four orders")
	var frame: Node3D = load("res://scripts/game/factory.gd").frame("heavy_tank")
	frame.mount(0.1)
	var few: int = frame.mounted()
	frame.mount(1.0)
	check(few == 0 and frame.mounted() == 4, "a tank grows from its hull to the barrel")
	frame.free()
