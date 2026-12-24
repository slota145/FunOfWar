extends "res://tests/test_base.gd"
## The rear base on the training range: carrying, plans of fortifications, and the helper who works by himself.

const DT := 1.0 / 30.0

var _range: Control
var _field: Node3D
var _yard: Node3D
var _soldier: Node3D
var _helper: RefCounted
var _lazy := 0.0


func run() -> void:
	game.set_language("pl")
	Engine.time_scale = 12.0  # falling trees; everything else is stepped by hand
	change_scene_to_file(game.RANGE)
	await wait_frames(3)
	_range = current_scene
	_range.set_process(false)
	_range.controls.set_process(false)
	_field = _range.field
	_yard = _range.yard
	_soldier = _range.soldier
	_helper = _range.helper
	_check_words()
	await _check_hands()
	_check_plans()
	await _check_helper_builds()
	await _check_helper_gathers()
	_check_orders()
	Engine.time_scale = 1.0


func _check_words() -> void:
	var missing := []
	for key: String in ["USE_DELIVER", "USE_STORE", "USE_DROP", "USE_PICK", "USE_BUILD", "USE_CHOP", "USE_FILL", "USE_TAKE",
			"ORDER_BUILD", "ORDER_GATHER", "ORDER_FOLLOW", "MOOD_IDLE", "MOOD_FOLLOW", "MOOD_DELIVER", "MOOD_BUILD",
			"MOOD_STORE", "MOOD_TAKE", "MOOD_PICK", "MOOD_CHOP", "MOOD_FILL", "MOOD_DROP"]:
		if tr(key) == key:
			missing.append(key)
	check(missing.is_empty(), "every job and mood has its words %s" % str(missing))


func _put(at: Vector3) -> void:
	_soldier.position = Vector3(at.x, _field.terrain.height_at(at.x, at.z), at.z)
	_range._process(DT)


## Holds the button for work for some seconds (0 = one press), then lets it go.
func _use(seconds := 0.0) -> void:
	_range.controls.using = true
	for i in maxi(1, roundi(seconds / DT)):
		_range._process(DT)
		if i % 20 == 0:
			await process_frame
	_range.controls.using = false
	_range._process(DT)


func _check_hands() -> void:
	_helper.order = "follow"  # out of the way
	_put(_yard.pile_at["wood"] + Vector3(0, 0, -1.4))
	_range._process(DT)
	check(_range._offer.get("do") == "take", "at the pile one can take wood")
	await _use()
	check(_soldier.cargo == "wood" and _yard.stock["wood"] == 3, "he takes a log")
	await _use(1.0)
	check(_soldier.cargo == "" and _yard.stock["wood"] == 4, "and puts it back, once for one press")
	_put(_yard.sand_at + Vector3(0, 0, -1.8))
	await _use(6.0)
	check(_soldier.cargo == "bags", "three shovels of sand fill a bag")
	var from := _soldier.position
	for i in 30:
		_soldier.step(DT, Vector3(0, 0, -1), Vector3.ZERO, true)
	check(from.distance_to(_soldier.position) < 3.0 and _soldier._since > 50.0, "laden he walks slower and does not shoot")
	await _use()
	check(_soldier.cargo == "" and _yard.loose.size() == 1, "away from everything it lands on the ground")
	await _use()
	check(_soldier.cargo == "bags" and _yard.loose.is_empty(), "and can be picked up again")
	_soldier.put_down()
	var tree := _tree()
	_put(tree.at + Vector3(0, 0, -1.2))
	await _use(9.0)
	for i in 40:
		await process_frame
	check(not tree in _field.solids and _yard.loose.size() == 3, "an axe turns a tree into logs (%d)" % _yard.loose.size())


func _tree() -> RefCounted:
	for solid: RefCounted in _field.solids:
		if solid.kind == "tree" and not solid.fallen:
			return solid
	return null


func _check_plans() -> void:
	var at := Vector3(-16, 0, 5)
	_put(at + Vector3(0, 0, 2))
	_range._on_pressed("build")
	check(_range.controls.mode == "choose", "the build button offers fortifications")
	_range._on_pressed("sandbags")
	_range._facing = Vector3(0, 0, -1)
	_range._process(DT)
	check(_range._ghost != null and _range._plan_fits, "a see-through picture shows the place")
	_range._on_pressed("put")
	_range._on_pressed("put")
	check(_yard.plans.size() == 1, "one place, one plan")
	_range._on_pressed("turn")
	check(_range._plan_yaw > 0.7, "plans can be turned")
	_range._plan_yaw = 0.0
	_range.go_back()
	check(_range.controls.mode == "play" and _range._ghost == null and not paused, "back leaves the building mode, not the game")
	check(not _yard.fits("wire", _range.HOUSE, 0.0) and not _yard.fits("wire", _yard.pile_at["wood"], 0.0), "not in a house or on a pile")
	_yard.remove_plan(_yard.plans[0])
	check(_yard.plans.is_empty(), "a plan can be given up")


func _work(limit: float, done: Callable) -> float:
	var t := 0.0
	_lazy = 0.0
	while t < limit and not done.call():
		_helper.step(DT)
		t += DT
		if _helper.mood == "MOOD_IDLE":
			_lazy += DT
		if roundi(t / DT) % 25 == 0:
			await process_frame
	return t


func _check_helper_builds() -> void:
	_helper.order = "build"
	var solids: int = _field.solids.size()
	_yard.add_plan("sandbags", Vector3(-12, 0, 6.5), 0.3)
	_yard.add_plan("wire", Vector3(-15, 0, 5.0), 0.0)
	var trench: RefCounted = _yard.add_plan("trench", Vector3(-19, 0, 6.0), 0.0)
	var t: float = await _work(400.0, func() -> bool: return _yard.plans.is_empty())
	check(_yard.plans.is_empty() and _yard.built == 3, "the helper builds three fortifications by himself (%.0f s)" % t)
	check(_lazy < 2.0, "and does not idle meanwhile (%.1f s)" % _lazy)
	check(_field.solids.size() == solids + 2, "bags and wire stand on the field")
	check(_field.terrain.change_at(trench.at.x, trench.at.z) < -0.9, "the trench is a metre deep")
	check(_yard.stock["bags"] == 2 and _yard.stock["wood"] == 2, "made of what was in the piles %s" % str(_yard.stock))
	# and with empty piles he gets the material himself
	_yard.stock = {"wood": 0, "bags": 0}
	_yard.add_plan("wire", Vector3(-12, 0, 3.5), 0.0)
	_yard.add_plan("sandbags", Vector3(-9, 0, 8.0), 0.0)
	t = await _work(600.0, func() -> bool: return _yard.plans.is_empty())
	check(_yard.plans.is_empty(), "with empty piles he gets the material himself (%.0f s, %s)" % [t, _helper.mood])


func _check_helper_gathers() -> void:
	_helper.next_order()
	check(_helper.order == "gather", "a new order")
	var before: int = _yard.stock["wood"] + _yard.stock["bags"]
	await _work(150.0, func() -> bool: return _yard.stock["wood"] + _yard.stock["bags"] >= before + 4)
	check(_yard.stock["wood"] + _yard.stock["bags"] >= before + 4, "he fills the piles %s" % str(_yard.stock))


func _check_orders() -> void:
	_helper.next_order()
	_put(Vector3(-2, 0, -6))
	for i in 900:
		_helper.step(DT)
	check(_helper.body.position.distance_to(_soldier.position) < 4.0, "he follows across the trench")
	# into the barn and around its walls
	_soldier.position = _range.BARN + Vector3(0, 0.3, 0)
	for i in 900:
		_helper.step(DT)
	check(_helper.body.position.distance_to(_soldier.position) < 4.0, "and to the barn (%.1f m left)"
		% _helper.body.position.distance_to(_soldier.position))
