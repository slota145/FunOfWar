extends "res://tests/test_base.gd"
## The great scrapyard: machines are ordered at the workshop, put together, driven by helpers or by the player,
## and scrap comes to the base with any combination of them. Also the record of waves.

const DT := 1.0 / 30.0

var _battle: Control
var _yard: Node3D
var _big: Node3D


func run() -> void:
	seed(5)
	game.settings.set_value("progress", "waves", 0)
	change_scene_to_file(game.BRIDGE)
	await wait_frames(3)
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.field.terrain.threaded = false
	_yard = _battle.yard
	_big = _yard.big
	_yard.stock["fuel"] = 20  # here it is all about scrap; test_fuel sends the truck for drums
	_check_words()
	_check_ground()
	await _check_order()
	await _check_assembly()
	await _check_truck_alone()
	await _check_player_drives()
	await _check_bulldozer()
	await _check_crane()
	await _check_player_grabs()
	await _check_orders()
	await _check_bulldozer_alone()
	_check_record()


func _play(seconds: float, done := Callable()) -> float:
	var t := 0.0
	while t < seconds and not (done.is_valid() and done.call()):
		_battle._process(DT)
		t += DT
		if fmod(t, 2.0) < DT:
			await process_frame
	return t


func _check_words() -> void:
	var missing := []
	for language: String in ["en", "pl"]:
		game.set_language(language)
		for key: String in ["PLAN_WORK_TRUCK", "PLAN_BULLDOZER", "PLAN_CRANE", "MACHINE_ORDERED", "MACHINE_NO_PLACE",
				"MACHINE_READY", "MACHINE_NO_DRIVER", "SIGN_NO_DRIVER", "SIGN_BIG_JUNK", "SIGN_CRANE", "MOOD_DRIVE", "MOOD_LOADED", "MOOD_LOAD",
				"MOOD_UNLOAD", "MOOD_PUSH", "MOOD_CRANE", "MOOD_TO_MACHINE", "USE_LOAD", "USE_SCOOP", "TOUCH_GRAB", "TOUCH_LET_GO",
				"HINT_MACHINE", "HINT_CRANE", "HINT_CRANE_GO", "MENU_RECORD", "END_RECORD", "WAVE_RECORD"]:
			if tr(key) == key:
				missing.append(key)
	check(missing.is_empty(), "the machines have all their words %s" % str(missing))


func _check_ground() -> void:
	var worst := 0.0
	for x in range(-27, 29):
		worst = maxf(worst, absf(_battle.field.terrain.height_at(x, _battle.map.HAUL_Z)))
	check(worst < 0.3, "the road of the truck is flat (%.2f)" % worst)
	var kinds := ["sandbags", "wire", "trench", "barracks"]
	check(kinds.all(func(k: String) -> bool: return not _yard.fits(k, Vector3(5, 0, 36), 0.0) and not _yard.fits(k, _battle.map.BAY, 0.0)),
		"nothing can be built on it")
	var blocked: Array = _battle.field.solids.filter(func(s: Object) -> bool:
		return s.kind == "tree" and (_battle._haul_far(s.at.x, s.at.z) < 2.0 or s.at.distance_to(_battle.map.DUMP) < 4.0))
	check(blocked.is_empty(), "no tree stands in the way")


func _check_order() -> void:
	check(_yard.on_offer().is_empty() and _yard.order("work_truck") == null, "no machines without a workshop")
	var shop: Node3D = _battle.field.add_building("workshop", _battle._on_ground(Vector3(6, 0, 20)), 0.0)
	_yard.houses.append(shop)
	check(_yard.on_offer() == ["work_truck", "bulldozer"], "a workshop offers the truck and the bulldozer; the crane has nothing to load yet")
	_battle._refresh_hud()
	_battle.controls.mode = "choose"
	_battle.hud.tab = 3
	_battle._refresh_hud()
	check(_battle.hud.shows("work_truck") and not _battle.hud.shows("crane"), "the buttons say the same")
	_battle.controls.mode = "play"
	_battle._refresh_hud()
	check(not _battle.hud.shows("work_truck"), "and are gone in the game")
	_battle._on_pressed("build")
	_battle._on_pressed("work_truck")
	check(_yard.plans.size() == 1 and _battle._news == "MACHINE_ORDERED", "one tap orders it")
	var plan: Object = _yard.plans[0]
	check(plan.at.distance_to(shop.position) < 13.0 and _big.can_leave(plan.at), "it is put together near the workshop, where it can get out")
	check(not "work_truck" in _yard.on_offer(), "only one of each")
	await wait_frames(1)


func _check_assembly() -> void:
	var plan: Object = _yard.plans[0]
	check(plan.frame.mounted() == 0 and not plan.frame.visible, "nothing is there before the first blow")
	_yard.give("scrap", 12)
	var seen := {}
	var t := await _play(240.0, func() -> bool:
		if is_instance_valid(plan.frame):
			seen[plan.frame.mounted()] = true
		return _big.has("work_truck"))
	check(_big.has("work_truck"), "the helpers put it together in %.0f s" % t)
	check(seen.size() >= 5, "part after part: %s" % str(seen.keys()))
	check(_battle._news == "MACHINE_NO_DRIVER", "without newcomers there is no driver, and the game says so")
	await _play(12.0)
	check(_big.find("work_truck").driver == null and _battle.helpers.size() == 2, "the foremen do not drive")
	# four newcomers walk in
	var house: Node3D = _battle.field.add_building("barracks", _battle._on_ground(Vector3(-2, 0, 27.0)), 0.0)
	for i in 4:
		_battle._welcome(Vector3(-3.0 + i, 0, 21.5), house)
	for helper: Object in _battle.helpers.slice(0, 2):
		helper.order = "build"


func _check_truck_alone() -> void:
	var truck: Node3D = _big.find("work_truck")
	var t := await _play(30.0, func() -> bool: return truck.crew != null)
	check(truck.crew != null and truck.driver.boss != null, "a newcomer gets in after %.0f s" % t)
	var driver: Object = truck.driver
	check(not driver.body in _battle.field.people and not driver.body.visible, "he sits in the cab")
	t = await _play(80.0, func() -> bool: return driver.on_foot())
	check(driver.on_foot() and truck.bed().distance_to(_big.places["bed"]) < 1.0, "he drives to the scrapyard and gets out to load (%.0f s)" % t)
	check(driver.body in _battle.field.people and driver.body.visible, "and is a man of flesh again")
	t = await _play(150.0, func() -> bool: return truck.cargo >= truck.room() and truck.crew != null)
	check(truck.cargo == truck.room(), "alone he loads it by hand in %.0f s" % t)
	_yard.give("scrap", -int(_yard.stock["scrap"]))
	var had := 0
	t = await _play(70.0, func() -> bool: return truck.cargo == 0)
	await create_timer(0.7).timeout  # the last pieces are still in the air
	check(truck.cargo == 0 and int(_yard.stock["scrap"]) - had == mini(truck.room(), _yard.room() - had),
		"the whole load lands on the pile (%.0f s, %d -> %d)" % [t, had, _yard.stock["scrap"]])
	_yard.give("scrap", -int(_yard.stock["scrap"]))
	t = await _play(80.0, func() -> bool: return driver.on_foot())
	check(driver.on_foot(), "and he returns for more (%.0f s)" % t)


func _check_player_drives() -> void:
	var truck: Node3D = _big.find("work_truck")
	var driver: Object = truck.driver
	_battle.soldier.position = _battle._on_ground(truck.door())
	await _play(0.3)
	check(_battle._near_machine == truck and _battle.controls.can_use, "the player can take the seat")
	_battle._on_pressed("use")
	check(driver.machine == null, "the driver makes room at once")
	await create_timer(1.1).timeout
	check(_battle.machine == truck and truck.crew == _battle.soldier.rig, "the player sits in the cab")
	check(not _battle.soldier in _battle.field.people, "where nobody shoots at him")
	_battle._refresh_hud()
	check(not _battle.controls._shown("fire") and _battle.controls.use_text == "TOUCH_LEAVE", "there is nothing to fire with")
	var from: Vector3 = truck.position
	_battle.controls.move = Vector2(0, -1)
	await _play(2.5)
	check(truck.position.z > from.z + 3.0, "it goes backwards")
	var yaw: float = truck.yaw
	_battle.controls.move = Vector2(0.7, 0.7)
	await _play(3.0)
	check(angle_difference(yaw, truck.yaw) < -0.1, "and turns right while it rolls")
	truck.place_again(_big.places["base"], 0.0)
	truck.speed = 0.0
	truck.cargo = 5
	_battle.controls.move = Vector2.ZERO
	var had: int = _yard.stock["scrap"]
	await _play(4.0)
	await create_timer(0.7).timeout
	check(truck.cargo == 0 and _yard.stock["scrap"] >= had + 5, "beside the pile it is unloaded by itself")
	check(truck.driver == null, "nobody takes the player's seat")
	_battle._on_pressed("use")
	check(_battle.machine == null and _battle.soldier.visible and _battle.soldier in _battle.field.people, "he gets out")
	check(_battle.soldier.rig.get_parent() == _battle.soldier, "with his body")
	_battle.soldier.position = _battle._on_ground(_battle.map.START)
	var t := await _play(60.0, func() -> bool: return truck.crew != null)
	check(truck.crew != null and t > 3.0, "a while later a helper takes over again (%.0f s)" % t)


func _check_bulldozer() -> void:
	var dozer: Node3D = _big.add("bulldozer", _battle._on_ground(Vector3(20, 0, 20)), PI)
	var t := await _play(120.0, func() -> bool: return _big.dump >= 8)
	check(_big.dump >= 8, "the bulldozer pushes a load to the dump in %.0f s" % t)
	check(dozer.cargo < 3, "and leaves it there")
	await _play(20.0)
	var most := 0
	t = 0.0
	while t < 90.0:
		await _play(3.0)
		t += 3.0
		most = maxi(most, _big.dump)
	check(most <= _big.DUMP_ROOM, "the dump does not overflow (%d)" % most)


func _check_crane() -> void:
	check("crane" in _yard.on_offer(), "with a truck there is also the crane")
	var crane: Node3D = _big.add("crane", _battle._on_ground(Vector3(21, 0, 31)), 0.0)
	var t := await _play(90.0, func() -> bool: return _big.crane_works())
	check(_big.crane_works(), "the crane drives to its place (%.0f s)" % t)
	for spot: Vector3 in [_big.places["bed"], _big.places["dump"], _big.places["box"], _big.edge_of_heap(crane.position)]:
		check(crane.reaches(spot), "it reaches %s" % str(spot.round()))
	var truck: Node3D = _big.find("work_truck")
	var box := 0
	var by_hand := 0.0
	var brought := 0
	var trips := 0
	var before: int = truck.cargo
	t = 0.0
	while t < 200.0:
		_battle._process(DT)
		t += DT
		if fmod(t, 2.0) < DT:
			await process_frame
		box = maxi(box, _big.box)
		if t > 60.0 and truck.driver and truck.driver.on_foot():
			by_hand += DT
		if int(_yard.stock["scrap"]) > 10:
			brought += int(_yard.stock["scrap"])
			_yard.give("scrap", -int(_yard.stock["scrap"]))
		if before == 0 and truck.cargo > 0:
			trips += 1
		before = truck.cargo
	check(box >= 8, "it fills the container while the truck is away (%d)" % box)
	check(by_hand < 1.0, "the driver stays in his cab")
	check(brought >= 40, "together they bring %d pieces in 200 s, %d trips" % [brought, trips])


func _check_player_grabs() -> void:
	var crane: Node3D = _big.find("crane")
	crane.driver.leave_machine()
	_battle.soldier.position = _battle._on_ground(crane.door())
	crane.left_alone = 0.0
	await _play(0.3)
	_battle._on_pressed("use")
	await create_timer(1.1).timeout
	check(_battle.machine == crane, "the player sits in the crane")
	crane.state = ""
	crane.held = 0
	crane.hook = crane.HIGH
	_battle._refresh_hud()
	check(_battle.controls._shown("fire") and _battle.controls.fire_text == "TOUCH_GRAB", "and has a button for the grab")
	# hold the stick towards the dump, as one does
	var goal: Vector3 = _big.places["dump"]
	for i in 600:
		var by: Vector3 = goal - crane.under()
		by.y = 0.0
		if by.length() < 0.3:
			break
		_battle.controls.move = Vector2(by.x, -by.z).limit_length()
		_battle._process(DT)
	_battle.controls.move = Vector2.ZERO
	check(crane.under().distance_to(Vector3(goal.x, crane.under().y, goal.z)) < 0.6, "the grab goes where the stick points")
	_big.dump = 10
	_battle.controls.trigger = true
	await _play(6.0)
	# the bulldozer may bring something in the meantime
	check(crane.held == 5 and _big.dump >= 5 and crane.state == "", "one press: down, grab, and up (%d, %d left, state \"%s\")" % [crane.held, _big.dump, crane.state])
	_battle.controls.trigger = false
	await _play(0.2)
	check(_battle.controls.fire_text == "TOUCH_LET_GO", "the button says what comes next")
	_battle.controls.trigger = true
	await _play(6.0)
	_battle.controls.trigger = false
	check(crane.held == 0 and _big.dump >= 10, "the next press lets go")
	_battle._on_pressed("use")
	_battle.soldier.position = _battle._on_ground(_battle.map.START)


func _check_orders() -> void:
	await _play(40.0, func() -> bool: return _big.machines.all(func(m: Object) -> bool: return m.crew != null or m.driver != null))
	for helper: Object in _battle.helpers.slice(0, 2):
		helper.order = "follow"
	await _play(1.0)
	check(_big.machines.all(func(m: Object) -> bool: return m.driver == null), "'follow me' also calls the drivers")
	check(_battle.helpers.all(func(h: Object) -> bool: return h.body.visible and h.body.rig.get_parent() == h.body), "all are on foot")
	for helper: Object in _battle.helpers.slice(0, 2):
		helper.order = "build"
	_battle.start_wave()
	await _play(20.0)
	check(_big.machines.any(func(m: Object) -> bool: return m.crew != null), "the machines go on during a wave")
	check(_battle.enemies.size() > 0, "while the enemy comes")


func _check_bulldozer_alone() -> void:
	for one: Node3D in _big.machines.duplicate():
		if one.driver:
			one.driver.leave_machine()
		if one.kind != "bulldozer":
			_big.machines.erase(one)
			_battle.field.remove_solid(one.solid)
	var dozer: Node3D = _big.find("bulldozer")
	dozer.cargo = 0
	_yard.give("scrap", -int(_yard.stock["scrap"]))
	var best := 0
	var t := 0.0
	while t < 150.0 and best < 8:
		_battle.phase = "quiet"
		await _play(1.0)
		t += 1.0
		best = maxi(best, _yard.stock["scrap"])
	check(best >= 8, "without a truck the bulldozer pushes its load to the base (%.0f s)" % t)


func _check_record() -> void:
	_battle._record = 0
	_battle.wave = 2
	_battle._beat_wave()
	check(game.best_waves() == 3, "a beaten wave is remembered at once")
	_battle.wave = 0
	_battle._beat_wave()
	check(game.best_waves() == 3, "a worse result changes nothing")
	_battle._record = 3
	_battle.wave = 3
	_battle._beat_wave()
	check(_battle._news == "WAVE_RECORD" and game.best_waves() == 4, "one more is a record")
	_battle._finish()
	var words: Array = _battle._end.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	check(tr("END_RECORD") in words, "the end says so")
	DirAccess.remove_absolute(game.settings_path)
	game.settings.set_value("progress", "waves", 0)
