extends "res://tests/test_base.gd"
## Fuel: pumping, rolling and storing drums, machines that slow down and are refuelled; and the large map around the bridge.

const DT := 1.0 / 30.0

var _battle: Control
var _yard: Node3D
var _big: Node3D


func run() -> void:
	seed(4)
	change_scene_to_file(game.BRIDGE)
	await wait_frames(3)
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.field.terrain.threaded = false
	_yard = _battle.yard
	_big = _yard.big
	_check_words()
	_check_map()
	_check_ways()
	await _check_pump()
	await _check_dry()
	await _check_refuel()
	await _check_player_refuels()
	await _check_player_loads()
	await _check_trip()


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
		for key: String in ["ITEM_FUEL", "SIGN_FUEL", "SIGN_LOW_FUEL", "SIGN_NO_FUEL", "FUEL_EMPTY", "USE_PUMP", "USE_REFUEL", "MOOD_PUMP", "MOOD_REFUEL",
				"MOOD_FOR_FUEL", "MOOD_DRUMS", "USE_STOW"]:
			if tr(key) == key:
				missing.append(key)
	check(missing.is_empty(), "fuel has all its words %s" % str(missing))


func _check_map() -> void:
	var now: Resource = _battle.map.bake()
	var saved: Resource = load(_battle.map.BAKED)
	check(now.tops == saved.tops and now.kinds == saved.kinds, "the saved ground is up to date (or run tools/bake_map.gd)")
	var field: Node3D = _battle.field
	check(field.terrain.reach() == 80.0, "the country is 160 metres wide")
	check(field.buildings.size() >= 18 and field.woods.all().size() > 400, "with %d buildings and %d trees, rocks and walls" % [field.buildings.size(), field.woods.all().size()])
	var bad := []
	for solid: RefCounted in field.woods.all():
		if solid.at.x > -28.0 and solid.at.x < 22.0 and solid.at.z > 2.0 and solid.at.z < 34.0 and solid.kind == "tree":
			bad.append(solid.at.round())
	check(bad.is_empty(), "nothing grows where the base will stand %s" % str(bad))
	check(not _battle.map.is_deep(0.0, -7.0) and _battle.map.is_deep(30.0, _battle.map.river(30.0)), "the river is crossed only over the bridge")
	check(not _yard.fits("barracks", _yard.depot_at + Vector3(1, 0, 1), 0.0), "nobody builds on the fuel depot")


## Tanks do not look for a way, so the road must be free; soldiers find theirs.
func _check_ways() -> void:
	var field: Node3D = _battle.field
	var bad := []
	var z := float(_battle.ENEMY_FROM)
	while z < -14.0:
		var at := Vector3(_battle._road(z), 0, z)
		for solid: RefCounted in field.solids_near(at, 6.0):
			var p: Vector3 = solid.to_own(at)
			if solid.kind != "tree" and Vector2(maxf(absf(p.x) - solid.half.x, 0), maxf(absf(p.z) - solid.half.z, 0)).length() < 1.9:
				bad.append(solid.at.round())
		z += 1.0
	check(bad.is_empty(), "the road through the village is free for tanks %s" % str(bad))
	var way: PackedVector3Array = _battle._ways.find(Vector3(2, 0, -72), _battle.HQ)
	check(way.size() > 100 and way[-1].distance_to(_battle.HQ) < 6.0, "there is a way from the village to the headquarters")
	way = _battle._ways.find(_battle.HQ, _yard.pump_at)
	check(way.size() > 5 and way[-1].distance_to(_yard.pump_at) < 1.2, "and one to the pump")


func _check_pump() -> void:
	for helper: Object in _battle.helpers:
		helper.order = "follow"
	_yard.stock["fuel"] = 0
	_yard.stock["scrap"] = 0
	var zenek: Object = _battle.helpers[0]
	zenek.order = "gather"
	var moods := {}
	var t := await _play(120.0, func() -> bool:
		moods[zenek.mood] = true
		return int(_yard.stock["fuel"]) >= 1)
	check(int(_yard.stock["fuel"]) == 1 and moods.has("MOOD_PUMP"), "a helper pumps a drum and rolls it home (%.0f s)" % t)
	t = await _play(200.0, func() -> bool: return int(_yard.stock["scrap"]) >= 4)
	check(int(_yard.stock["scrap"]) >= 4 and int(_yard.stock["fuel"]) <= _yard.fuel_wanted(), "without machines he soon goes back to scrap %s" % str(_yard.stock))
	zenek.order = "follow"


func _check_dry() -> void:
	for i in 4:
		_battle._welcome(Vector3(-3.0 + i, 0, 21.5), _battle.field.buildings[1])
	for helper: Object in _battle.helpers:
		helper.order = "build" if helper.boss == null else ""
	_yard.stock["fuel"] = 0
	var truck: Node3D = _big.add("work_truck", _battle._on_ground(Vector3(0, 0, 36)), -PI / 2)
	await _play(40.0, func() -> bool: return truck.crew != null and truck.speed > 5.0)
	check(truck.pace() == 1.0 and truck.speed > 5.0, "with fuel the truck is quick (%.1f m/s)" % truck.speed)
	truck.fuel = 0.0001
	await _play(3.0, func() -> bool: return truck.fuel <= 0.0)
	check(_battle._news == "FUEL_EMPTY", "the player hears that it is empty")
	await _play(3.0)
	check(truck.speed > 0.5 and truck.speed < 3.0, "on fumes it crawls, but goes on (%.1f m/s)" % truck.speed)


func _check_refuel() -> void:
	var truck: Node3D = _big.find("work_truck")
	var seen := {}
	var t := await _play(200.0, func() -> bool:
		for helper: Object in _battle.helpers:
			seen[helper.mood] = true
		return truck.fuel > 0.3)
	check(truck.fuel > 0.3, "somebody brings it a drum by himself (%.0f s)" % t)
	check(seen.has("MOOD_REFUEL"), "and says what he does")
	await _play(12.0)
	check(truck.pace() == 1.0, "and it is quick again")


func _check_player_refuels() -> void:
	var truck: Node3D = _big.find("work_truck")
	for helper: Object in _battle.helpers:
		helper.order = "follow"
	await _play(1.0)
	for helper: Object in _battle.helpers:
		helper.body.position = _battle._on_ground(Vector3(-2, 0, 20))
	truck.place_again(_battle._on_ground(Vector3(0, 0, 36)), -PI / 2)
	truck.fuel = 0.1
	_battle.soldier.position = _battle._on_ground(Vector3(0.5, 0, 38.4))
	_battle.soldier.pick_up("fuel")
	await _play(0.2)
	check(_battle._offer.get("do") == "refuel", "with a drum beside it the player can refuel (%s)" % str(_battle._offer.get("do")))
	_battle.controls.using = true
	await _play(8.0, func() -> bool: return _battle.soldier.cargo == "")
	_battle.controls.using = false
	check(truck.fuel > 0.7 and _battle.soldier.cargo == "", "and the drum is empty (%d%%)" % roundi(truck.fuel * 100.0))


func _check_player_loads() -> void:
	var truck: Node3D = _big.find("work_truck")
	truck.fuel = 1.0
	_battle.soldier.pick_up("fuel")
	truck.cargo = 3
	truck.freight = "scrap"
	await _play(0.2)
	check(_battle._offer.get("do") != "stow", "no drums on top of scrap")
	truck.cargo = 0
	await _play(0.2)
	check(_battle._offer.get("do") == "stow", "the player can lift a drum onto an empty truck (%s)" % str(_battle._offer.get("do")))
	_battle.controls.using = true
	await _play(0.3)
	_battle.controls.using = false
	await _play(1.2)
	check(truck.carries("fuel") and truck.cargo == 1 and _battle.soldier.cargo == "" and truck._drums[0].visible, "and there it stands")
	check(not truck.takes("scrap") and truck.room() == truck.DRUMS, "scrap has to wait")
	truck.cargo = 0


## The driver sees to the fuel by himself: past the pump, some drums, and home.
func _check_trip() -> void:
	var truck: Node3D = _big.find("work_truck")
	_battle.soldier.position = _battle._on_ground(Vector3(-2, 0, 18))
	_yard.stock["fuel"] = 0
	_yard.stock["scrap"] = 0
	for helper: Object in _battle.helpers:
		if helper.boss == null:
			helper.order = "build"
	var seen := {}
	var most := [0, 0]
	var t := await _play(260.0, func() -> bool:
		if truck.driver:
			seen[truck.driver.mood] = true
		if truck.carries("fuel"):
			most[0] = maxi(most[0], truck.cargo)
		most[1] = maxi(most[1], int(_yard.stock["fuel"]))
		return int(_yard.stock["fuel"]) >= 5)
	check(seen.has("MOOD_FOR_FUEL") and seen.has("MOOD_PUMP") and seen.has("MOOD_DRUMS"), "the driver goes for fuel, pumps and loads %s" % str(seen.keys()))
	check(most[0] >= 5 and most[1] >= 5, "and brings %d drums at once, %d arrive (%.0f s)" % [most[0], most[1], t])
	check(_big.drums_to_fetch() == 0, "then there is enough for a while")
	t = await _play(120.0, func() -> bool: return truck.carries("scrap"))
	check(truck.carries("scrap"), "and he goes back to scrap (%.0f s)" % t)
