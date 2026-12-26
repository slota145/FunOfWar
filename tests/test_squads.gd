extends "res://tests/test_base.gd"
## The growing base: buildings of scrap, the truck with new helpers, their squads, and what each building is good for.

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
	_check_words()
	_check_room_on_the_map()
	var house: Node3D = await _check_building()
	await _check_truck(house)
	await _check_squads()
	await _check_storehouse()
	_check_workshop()
	await _check_hut()
	await _check_at_once()


func _check_words() -> void:
	var missing := []
	for language: String in ["pl", "en"]:
		game.set_language(language)
		for kind: String in _yard.HOUSES:
			for key: String in ["PLAN_", "HINT_", "RAISED_"]:
				if tr(key + kind.to_upper()) == key + kind.to_upper():
					missing.append(key + kind)
		for i in _battle.NEWCOMER_NAMES:
			if tr("HELPER_NEW_%d" % (i + 1)).begins_with("HELPER"):
				missing.append(i)
	check(missing.is_empty(), "every building and newcomer has its words %s" % str(missing))


func _check_room_on_the_map() -> void:
	for kind: String in _yard.HOUSES:
		var spots: Array[Vector3] = []
		for x in range(-26, 27, 2):
			for z in range(9, 36, 2):
				var at := Vector3(x, 0, z)
				var turns := [0.0, PI / 2, PI, -PI / 2] if kind == "factory" else [0.0]  # the planner turns it by itself
				if turns.any(func(yaw: float) -> bool: return _yard.fits(kind, at, yaw)) and spots.all(func(p: Vector3) -> bool: return p.distance_to(at) > 8.0):
					spots.append(at)
		check(spots.size() >= 6, "%s: enough places to choose from (%d)" % [kind, spots.size()])
	check(not _yard.fits("barracks", Vector3(0, 0, 14), 0.0), "not on the road")
	check(not _yard.fits("barracks", Vector3(-12, 0, 17.5), 0.0), "not right in front of the headquarters")
	check(not _yard.fits("barracks", Vector3(10, 0, -20), 0.0), "not on the other bank")


func _play(seconds: float, done := Callable()) -> float:
	var t := 0.0
	while t < seconds and not (done.is_valid() and done.call()):
		_battle._process(DT)
		_battle.field._process(DT)
		t += DT
		if roundi(t / DT) % 40 == 0:
			await process_frame
	return t


func _place(kind: String, at: Vector3) -> void:
	_battle._on_pressed("build")
	_battle._on_pressed(kind)
	var planner: Node3D = _battle.planner
	planner.down(_battle._on_ground(at), 1.0)
	planner.up()
	check(planner.ghosts.size() == 1 and planner.ghosts[0].good, "%s: a tap leaves a ghost" % kind)
	_battle._on_pressed("accept")
	_battle._on_pressed("cancel")
	_battle._on_pressed("cancel")


func _check_building() -> Node3D:
	_battle._refresh_hud()
	var longest: int = Array(_battle._hint.text.split("\n")).map(func(l: String) -> int: return l.length()).max()
	check(longest < 115, "the hints fit on the screen (%d letters)" % longest)
	_battle._on_pressed("build")
	_battle._on_pressed("workshop")
	_battle.planner.down(_battle._on_ground(Vector3(4, 0, 16.5)), 1.0)
	var start := Time.get_ticks_msec()
	_battle.planner.up()
	check(_battle.planner.chosen.good and _battle.planner.chosen.a.distance_to(Vector3(4, 0, 16.5)) <= Planner.SETTLE + 0.1,
		"a building jumps to the nearest free place (%d ms)" % (Time.get_ticks_msec() - start))
	_battle.planner.undo()
	_battle.planner.down(_battle._on_ground(Vector3(0, 0, 4)), 1.0)
	_battle.planner.up()
	_battle._refresh_hud()
	check(_battle._hint.text.begins_with(tr("HINT_BAD_HOUSE")), "a red ghost says what is wrong")
	_battle._set_mode("play")
	_battle.soldier.position = _battle._on_ground(Vector3(4, 0, 30))
	var at := Vector3(4.5, 0, 18)
	_place("barracks", at)
	check(_yard.plans.size() == 1 and _yard.plans[0].kind == "barracks", "accepted it is one plan")
	var plan: RefCounted = _yard.plans[0]
	var door: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, plan.yaw)
	check(door.dot((_battle.soldier.position - at).normalized()) > 0.9, "the door faces the one who planned it")
	await _play(200.0, func() -> bool: return plan.site.solid != null)
	check(plan.site.solid != null, "the first hammer blow opens the site")
	var ground := {}
	for x: float in [-1.8, 0.0, 1.8]:
		for z: float in [-2.9, 0.0, 2.9]:
			var p: Vector3 = plan.at + Vector3(x, 0, z).rotated(Vector3.UP, plan.yaw)
			ground[_battle.field.terrain.height_at(p.x, p.z)] = true
	check(ground.size() == 1, "on level ground")
	var t: float = await _play(500.0, func() -> bool: return not _yard.houses.is_empty())
	check(_yard.houses.size() == 1 and _yard.plans.is_empty(), "two helpers put up the barracks by themselves (%.0f s more)" % t)
	check(not _battle.field.solids.any(func(s: RefCounted) -> bool: return s.kind == "site"), "the site is gone")
	var house: Node3D = _yard.houses[0]
	check(house.door_count() == 1 and house.integrity() == 1.0, "and the house is whole")
	return house


func _check_truck(house: Node3D) -> void:
	await _play(1.0)
	check(_battle._lorry != null and _battle.helpers.size() == 2, "the truck is coming")
	await _play(40.0, func() -> bool: return _battle._lorry == null)
	check(_battle._lorry == null and _battle.helpers.size() == 6, "four people jump off and it leaves (%d)" % _battle.helpers.size())
	check(not _battle.field.solids.any(func(s: RefCounted) -> bool: return s.kind == "vehicle" and s.at.distance_to(Vector3(-3.2, 0, 34)) < 6.0),
		"nothing is left on the road")
	var names := {}
	for helper: RefCounted in _battle.helpers:
		names[helper.name] = true
	check(names.size() == 6 and _battle._fighters.size() == 6, "each has a name and can fight")
	check(_battle.helpers[0].squad().size() == 2 and _battle.helpers[1].squad().size() == 2, "two for each foreman")
	await _play(30.0)
	var home := 0
	for helper: RefCounted in _battle.helpers.slice(2):
		home += 1 if helper.body.position.distance_to(house.position) < 9.0 else 0
	check(home == 4, "they find their barracks (%d)" % home)


func _check_squads() -> void:
	_battle._on_pressed("order_0")
	await _play(0.2)
	var orders: Array = _battle.helpers.map(func(h: RefCounted) -> String: return h.order)
	check(orders.count("gather") == 3 and orders.count("build") == 3, "a foreman passes his orders on %s" % str(orders))
	_battle._on_pressed("to_0")
	await _play(0.2)
	check(_battle.helpers[0].squad().size() == 3 and _battle.helpers[1].squad().size() == 1, "one changes over")
	_battle._refresh_hud()
	_check_card()
	var before: int = _yard.stock["scrap"] + _yard.stock["fuel"]
	await _play(60.0)
	check(_yard.stock["scrap"] + _yard.stock["fuel"] >= before + 6, "a whole squad gathers quickly (%d in a minute)"
		% (_yard.stock["scrap"] + _yard.stock["fuel"] - before))


func _check_storehouse() -> void:
	_yard.give("scrap", 100)
	_yard.stock = {"scrap": 20, "fuel": 20}
	_yard._refresh()
	check(_yard.is_full("scrap") and _yard.is_full("fuel"), "the piles are full")
	await _play(15.0)
	check(_yard.stock["scrap"] == 20 and _battle.helpers[0].mood == "MOOD_FULL", "then nobody gathers any more (%s)" % _battle.helpers[0].mood)
	_raise("storehouse", Vector3(17, 0, 18))
	check(_yard.room() == 40, "a storehouse doubles the room")
	await _play(30.0)
	check(_yard.stock["scrap"] + _yard.stock["fuel"] > 40, "and they go on")


func _raise(kind: String, at: Vector3) -> void:
	var plan: RefCounted = _yard.add_plan(kind, _battle._on_ground(at), 0.0)
	plan.got = plan.data()["need"]
	plan.strokes = plan.got * plan.data()["strokes"]
	_yard._show(plan)


func _check_workshop() -> void:
	var time := func() -> float:
		var man: Node3D = _battle.soldier
		man.put_down()
		man.remove_meta("pulls")
		man.position = _battle._on_ground(_yard.junk_at + Vector3(0, 0, 2.2))
		var t := 0.0
		while not _yard.act(man, _yard.offer("rummage", null), DT) and t < 60.0:
			t += DT
		man.put_down()
		return t
	var before: float = time.call()
	_raise("workshop", Vector3(-17, 0, 14))
	var after: float = time.call()
	check(after < before * 0.8, "with a workshop the work goes faster (%.1f s, was %.1f s)" % [after, before])
	check(not _yard.may("workshop") and _closed_in_panel("workshop"), "one workshop is enough")


func _closed_in_panel(kind: String) -> bool:
	_battle._on_pressed("build")
	_battle._refresh_hud()
	var out: bool = _battle.hud.closed.has(kind)
	_battle._on_pressed("cancel")
	return out


func _tap(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = at
		event.pressed = down
		_battle.controls._unhandled_input(event)
	_battle._refresh_hud()


## Fingers on the strip of squads and on a card. Zenek has three people and gathers, Mietek has one.
func _check_card() -> void:
	var hud: Control = _battle.hud
	check(hud.squads.size() == 2 and hud.squads[0]["count"] == 4 and hud.squads[1]["count"] == 2, "the player sees both squads")
	_tap(hud.place_of("squad:0"))
	check(hud.card == 0 and hud.squads[0]["people"].size() == 4, "a tap opens the card of the squad")
	check(not hud.shows("move:3:1"), "nobody is chosen yet")
	var man: int = hud.squads[0]["people"][1]["number"]
	_tap(hud.place_of("man:%d" % man))
	_tap(hud.place_of("move:%d:1" % man))
	check(_battle.helpers[man].boss == _battle.helpers[1] and _battle.helpers[0].squad().size() == 2, "the chosen one changes the squad")
	_tap(hud.place_of("squad:1"))
	_tap(hud.place_of("man:%d" % man))
	_tap(hud.place_of("move:%d:0" % man))
	check(_battle.helpers[0].squad().size() == 3, "and comes back")
	_tap(hud.place_of("squad:all"))
	_tap(hud.place_of("give:all:follow"))
	check(_battle.helpers[0].order == "follow" and _battle.helpers[1].order == "follow", "one order for everybody")
	_tap(hud.place_of("squad:0"))
	_tap(hud.place_of("give:0:gather"))
	_tap(hud.place_of("squad:1"))
	_tap(hud.place_of("give:1:build"))
	check(_battle.helpers[0].order == "gather" and _battle.helpers[1].order == "build", "and one for each squad")
	_battle.go_back()
	check(hud.card == -1 and not paused, "back closes the card, not the game")
	_check_many()
	_battle.controls.release()
	_battle.controls.touch = false


## Room for squads that do not exist yet.
func _check_many() -> void:
	var hud: Control = load("res://scripts/ui/battle_hud.gd").new()
	root.add_child(hud)
	for i in 9:
		var people := []
		for k in 20:
			people.append({"name": "HELPER_NEW_1", "face": "soldier", "mood": "MOOD_IDLE", "number": i * 20 + k})
		hud.squads.append({"name": "HELPER_ZENEK", "face": "engineer", "order": "build", "count": 20, "people": people})
	var seen := {}
	for page in 2:
		hud.refresh()
		for i in 9:
			if hud.shows("squad:%d" % i):
				seen[i] = true
		hud.press("strip")
	check(seen.size() == 9, "nine squads fit on two pages (%d)" % seen.size())
	hud.press("squad:2")
	seen.clear()
	for page in 2:
		for k in 20:
			if hud.shows("man:%d" % (40 + k)):
				seen[k] = true
		hud.press("page")
	check(seen.size() == 19, "and nineteen people on two pages of a card (%d)" % seen.size())
	var field: Rect2 = root.get_visible_rect()
	check(hud._parts.all(func(p: Dictionary) -> bool: return field.encloses(p["rect"])), "nothing sticks out of the screen")
	hud.queue_free()


func _check_hut() -> void:
	var solid: RefCounted = _yard.works[0]["solid"]
	_battle.field.break_up(solid)
	_battle._beat_wave()
	check(_yard.plans.is_empty(), "without the hut nobody plans repairs")
	_raise("foreman_hut", Vector3(18, 0, 34))
	_battle._beat_wave()
	check(_yard.plans.size() == 1 and _yard.plans[0].kind == "sandbags" and _yard.plans[0].at.distance_to(solid.at) < 0.3,
		"with it the broken wall is planned again")
	_battle.hq = 50.0
	_battle._beat_wave()
	check(_battle.hq == 75.0, "a beaten wave gives time to patch the headquarters")
	# each hut brings a foreman, up to six squads
	await _play(40.0, func() -> bool: return _battle.foremen().size() == 3 and _battle._lorry == null)
	var foremen: Array = _battle.foremen()
	check(foremen.size() == 3 and foremen[2].name == "HELPER_WIESIEK" and foremen[2].squad().is_empty(), "one new foreman comes by truck")
	check(_battle.hud.squads.size() == 3 and _battle.hud.shows("squad:2"), "and has his badge")
	var man: int = _battle.helpers.find(foremen[0].squad()[0])
	_battle._on_pressed("move:%d:2" % man)
	_battle._on_pressed("give:2:gather")
	await _play(0.2)
	check(_battle.helpers[man].boss == foremen[2] and _battle.helpers[man].order == "gather", "his people do what he says")
	for at: Vector3 in [Vector3(-22, 0, 20), Vector3(12, 0, 34), Vector3(-22, 0, 12)]:
		_raise("foreman_hut", at)
	await _play(90.0, func() -> bool: return _battle.foremen().size() == 6 and _battle._lorry == null)
	foremen = _battle.foremen()
	var names := {}
	var colors := {}
	for one: RefCounted in foremen:
		names[tr(one.name)] = true
		colors[one.color()] = true
	check(foremen.size() == 6 and names.size() == 6 and colors.size() == 6, "six squads, each with a name and a colour %s" % str(names.keys()))
	check(range(6).all(func(i: int) -> bool: return _battle.hud.shows("squad:%d" % i)), "all on the strip")
	check(_closed_in_panel("foreman_hut"), "and there are no more huts")
	var house: Node3D = _yard.houses.filter(func(h: Node3D) -> bool: return h.kind == "barracks")[0]
	_battle._welcome(Vector3(0, 0, 30), house)
	check(_battle.helpers[-1].boss == foremen[3], "newcomers go where people are missing")
	check(_yard.PLANS["barracks"]["most"] * _battle.NEWCOMERS == _battle.NEWCOMER_NAMES, "everybody from all the barracks has a name of his own")


func _check_at_once() -> void:
	var switch: CheckButton = _battle.get_node("%AtOnce")
	check(not switch.button_pressed and not _yard.conjured, "instant building is off at first")
	for plan: RefCounted in _yard.plans.duplicate():
		_yard.remove_plan(plan)
	_yard.give("scrap", -int(_yard.stock["scrap"]))
	switch.button_pressed = true
	var spot := Vector3.INF
	for x in range(-26, 27):
		for z in range(8, 36):
			if spot == Vector3.INF and _yard.fits("storehouse", Vector3(x, 0, z), 0.0):
				spot = _battle._on_ground(Vector3(x, 0, z))
	var before: int = _yard.count_of("storehouse")
	_battle.soldier.position = spot
	_yard.add_line("storehouse", spot, spot + Vector3.FORWARD, 1.0)
	await _play(0.2)
	check(_yard.count_of("storehouse") == before + 1 and _yard.plans.is_empty(), "a building stands at once, without scrap")
	var me: Vector3 = _battle.soldier.position
	check(not _battle.field.blocked(me.x, me.z, me.y) and me.distance_to(spot) > 2.0, "and nobody is walled in (%s, %s)" % [me - spot, _battle.field.blocked(me.x, me.z, me.y)])
	var works: int = _yard.works.size()
	_yard.add_line("sandbags", Vector3(-6, 0, 3), Vector3(6, 0, 3), 1.0)
	_yard.add_line("trench", Vector3(14, 0, 5), Vector3(20, 0, 5), 1.0)
	await _play(1.0)
	check(_yard.plans.is_empty() and _yard.works.size() >= works + 3, "so do walls (%d)" % (_yard.works.size() - works))
	check(_battle.field.terrain.change_at(17, 5) < -0.7, "and a trench is dug")
	if _yard.on_offer().has("work_truck"):
		_yard.order("work_truck")
		await _play(0.2)
		check(_yard.big.has("work_truck"), "and the truck is ready")
	var record: int = game.best_waves()
	_battle.wave = record + 3
	_battle._beat_wave()
	check(game.best_waves() == record, "such a battle is no record")
	switch.button_pressed = false
	_yard.add_line("sandbags", Vector3(-6, 0, 6), Vector3(-3, 0, 6), 1.0)
	await _play(0.2)
	check(not _yard.plans.is_empty(), "switched off, people build again")
