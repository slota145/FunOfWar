extends "res://tests/test_base.gd"
## The rear base on the training range: carrying, plans of fortifications, and the helper who works by himself.

const DT := 1.0 / 30.0

var _range: Control
var _field: Node3D
var _yard: Node3D
var _soldier: Node3D
var _helper: RefCounted
var _mate: RefCounted
var _with_mate := false
var _nearest := 100.0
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
	_helper = _range.helpers[0]
	_mate = _range.helpers[1]
	_mate.order = "follow"  # one by one first, then together
	_check_words()
	await _check_hands()
	_check_plans()
	_check_fingers()
	await _check_zigzag()
	await _check_helper_builds()
	await _check_helper_gathers()
	_check_orders()
	await _check_two()
	Engine.time_scale = 1.0


func _check_words() -> void:
	var missing := []
	for key: String in ["USE_DELIVER", "USE_STORE", "USE_DROP", "USE_PICK", "USE_BUILD", "USE_RUMMAGE", "USE_PUMP", "USE_REFUEL", "USE_TAKE",
			"ORDER_BUILD", "ORDER_GATHER", "ORDER_FOLLOW", "HELPER_ZENEK", "HELPER_MIETEK", "MOOD_SUPERVISE", "MOOD_IDLE", "MOOD_FOLLOW", "MOOD_DELIVER", "MOOD_BUILD",
			"MOOD_STORE", "MOOD_TAKE", "MOOD_PICK", "MOOD_RUMMAGE", "MOOD_PUMP", "MOOD_REFUEL", "MOOD_DROP", "MOOD_FULL"]:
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
	_put(_yard.pile_at["scrap"] + Vector3(0, 0, -1.4))
	_range._process(DT)
	check(_range._offer.get("do") == "take", "at the pile one can take scrap")
	await _use()
	check(_soldier.cargo == "scrap" and _yard.stock["scrap"] == 3, "he takes a piece")
	await _use(1.0)
	check(_soldier.cargo == "" and _yard.stock["scrap"] == 4, "and puts it back, once for one press")
	_put(_yard.pump_at + Vector3(0, 0, -0.2))
	await _use(6.0)
	check(_soldier.cargo == "fuel", "five strokes of the pump fill a drum")
	var from := _soldier.position
	for i in 30:
		_soldier.step(DT, Vector3(0, 0, -1), Vector3.ZERO, true)
	check(from.distance_to(_soldier.position) < 3.0 and _soldier._since > 50.0, "laden he walks slower and does not shoot")
	await _use()
	check(_soldier.cargo == "" and _yard.loose.size() == 1, "away from everything it lands on the ground")
	await _use()
	check(_soldier.cargo == "fuel" and _yard.loose.is_empty(), "and can be picked up again")
	_soldier.put_down()
	_put(_yard.junk_at + Vector3(0, 0, -1.9))
	check(_range._offer.get("do") == "rummage", "the scrapyard offers its treasures")
	await _use(7.0)
	check(_soldier.cargo == "scrap", "a few pulls free a piece of scrap")
	_soldier.put_down()
	var tree: RefCounted = _field.solids.filter(func(s: RefCounted) -> bool: return s.kind == "tree")[0]
	_field.knock_down(tree, tree.at + Vector3.BACK)
	for i in 40:
		await process_frame
	check(tree in _field.solids and _yard.loose.is_empty(), "a felled tree just lies there")


## Drags a finger over the ground from one point to another.
func _drag(from: Vector3, to: Vector3) -> void:
	_range._process(DT)
	var camera: Camera3D = _range.camera
	for k: float in [0.0, 0.2, 0.6, 1.0]:
		var at := from.lerp(to, k)
		at.y = _field.terrain.height_at(at.x, at.z)
		_range._on_drawn("down" if k == 0.0 else "move", camera.unproject_position(at))
		if k == 1.0:
			_range._on_drawn("up", camera.unproject_position(at))


func _check_plans() -> void:
	var planner: Node3D = _range.planner
	_range.camera.view = 1
	_put(Vector3(-15, 0, 8))
	_range._on_pressed("build")
	check(_range.controls.mode == "choose", "the build button offers fortifications")
	_range._on_pressed("sandbags")
	check(_range.camera.view == 0, "drawing is done from above")
	for i in 40:
		_range._process(DT)  # the camera arrives
	_drag(Vector3(-19, 0, 6), Vector3(-13, 0, 6))
	check(planner.ghosts.size() == 1 and _yard.plans.is_empty(), "a drag leaves a ghost, nobody builds yet")
	var ghost: RefCounted = planner.ghosts[0]
	check(ghost.good and absf(ghost.a.distance_to(ghost.b) - 6.0) < 0.6 and ghost.parts.size() == 3,
		"from one end to the other (%.1f m, %d pieces)" % [ghost.a.distance_to(ghost.b), ghost.parts.size()])
	_drag(Vector3(-15, 0, 9), Vector3(-15, 0, 9))
	check(planner.ghosts.size() == 1, "a mere tap draws nothing")
	_drag(ghost.middle(), ghost.middle() + Vector3(0, 0, -2.5))
	check(planner.ghosts.size() == 1 and absf(ghost.a.z - 3.5) < 0.6 and absf(ghost.b.z - 3.5) < 0.6,
		"held in the middle it moves whole")
	_drag(ghost.b + Vector3(0.5, 0, 0.3), ghost.b + Vector3(1, 0, 4))
	check(planner.ghosts.size() == 2 and planner.ghosts[1].a.is_equal_approx(ghost.b), "the next line joins its end")
	_range._on_pressed("undo")
	check(planner.ghosts.size() == 1 and planner.chosen == ghost, "undo takes back the last one")
	_range._on_pressed("cancel")
	check(planner.ghosts.is_empty() and _range.controls.mode == "draw", "cancel drops the ghosts")
	_range.go_back()
	_range.go_back()
	check(_range.controls.mode == "play" and _range.camera.view == 1 and not paused, "back leaves the building, not the game")
	_range.camera.view = 0

	# trenches: a front, joints, and joining the old one
	_range._on_pressed("build")
	_range._on_pressed("trench")
	for i in 40:
		_range._process(DT)
	_drag(Vector3(-9.6, 0, 4.0), Vector3(-14, 0, 6))
	ghost = planner.ghosts[0]
	check(ghost.a.is_equal_approx(Vector3(-9, 0, 3.75)), "a trench joins the one that is already dug %s" % ghost.a)
	check(planner.front(ghost).z < 0.0, "its front goes on in the same direction")
	_range._on_pressed("turn")
	check(planner.front(ghost).z > 0.0, "and can be turned round")
	_range._on_pressed("turn")
	_drag(ghost.b, Vector3(-18, 0, 4.5))
	check(planner.ghosts.size() == 2 and planner.ghosts[1].a.is_equal_approx(ghost.b), "zigzags are drawn in one go")
	_drag(Vector3(-16, 0, 9.5), Vector3(-16, 0, 5.6))
	var on_line := Geometry3D.get_closest_point_to_segment(planner.ghosts[2].b, planner.ghosts[1].a, planner.ghosts[1].b)
	check(on_line.distance_to(planner.ghosts[2].b) < 0.05, "a side trench joins in the middle")
	_drag(Vector3(-22, 0, -13), Vector3(-10, 0, -13))
	check(planner.ghosts.size() == 4 and not planner.ghosts[3].good, "no trench through the barn")
	var lines: int = _yard.lines.size()
	_range._on_pressed("accept")
	check(planner.ghosts.size() == 1 and _yard.lines.size() == lines + 3 and _yard.plans.size() >= 5,
		"accepting plans what fits, the red one stays (%d pieces)" % _yard.plans.size())
	_range._on_pressed("cancel")
	_range._on_pressed("cancel")
	_range._on_pressed("cancel")
	check(not _yard.fits("wire", _range.HOUSE, 0.0) and not _yard.fits("wire", _yard.pile_at["scrap"], 0.0), "not in a house or on a pile")


func _finger(index: int, at: Vector2, phase: String) -> void:
	var event: InputEvent = InputEventScreenDrag.new() if phase == "move" else InputEventScreenTouch.new()
	event.index = index
	event.position = at
	if phase != "move":
		event.pressed = phase == "down"
	_range.controls._unhandled_input(event)


## Real touches: the left thumb walks while another finger draws, and the buttons decide.
func _check_fingers() -> void:
	var controls: Control = _range.controls
	var planner: Node3D = _range.planner
	var before: int = _yard.plans.size()
	_put(Vector3(-15, 0, -3))
	_range._on_pressed("build")
	_range._on_pressed("wire")
	for i in 40:
		_range._process(DT)
	var screen: Vector2 = controls.size
	_finger(0, controls._stick_home(), "down")
	_finger(0, controls._stick_home() + Vector2(0, -80), "move")
	_finger(1, screen * Vector2(0.3, 0.4), "down")
	_finger(1, screen * Vector2(0.4, 0.4), "move")
	_finger(1, screen * Vector2(0.6, 0.4), "move")
	_finger(1, screen * Vector2(0.6, 0.4), "up")
	controls._process(DT)
	check(controls.move.y > 0.5 and not controls.trigger, "the thumb walks and drawing does not shoot")
	check(planner.ghosts.size() == 1, "a finger draws a line, also far to the left")
	_range._process(DT)
	for button: String in ["accept", "undo"]:
		check(controls._shown(button), "button %s is there" % button)
	for button: Array in controls.BUTTONS:
		if button[0] == "undo":
			_finger(2, controls._place(button), "down")
			_finger(2, controls._place(button), "up")
	check(planner.ghosts.is_empty() and _yard.plans.size() == before, "and the button takes it back")
	controls.release()
	controls.touch = false
	_range._on_pressed("cancel")
	_range._on_pressed("cancel")


## Digs the zigzag and looks whether one can walk through all of it.
func _check_zigzag() -> void:
	_helper.order = "build"
	var way := PackedVector3Array([Vector3(-8.0, 0, 3.75)])
	for i in range(_yard.lines.size() - 3, _yard.lines.size() - 1):
		way.append_array([_yard.lines[i]["a"], _yard.lines[i]["b"]])
	var t: float = await _work(900.0, func() -> bool: return _yard.plans.is_empty())
	check(_yard.plans.is_empty(), "the helper digs the whole zigzag (%.0f s)" % t)
	var shallow := 10.0
	var deep := 0.0
	for i in way.size() - 1:
		for k in 21:
			var p := way[i].lerp(way[i + 1], k / 20.0)
			shallow = minf(shallow, -_field.terrain.change_at(p.x, p.z))
			deep = maxf(deep, -_field.terrain.change_at(p.x, p.z))
	check(shallow >= 0.99 and deep <= 1.01, "one even trench with open joints (%.2f to %.2f m)" % [shallow, deep])
	var line: Dictionary = _yard.lines[-2]
	var bank: Vector3 = (line["a"] + line["b"]) * 0.5 + line["front"] * 1.4
	check(_field.terrain.change_at(bank.x, bank.z) > 0.2, "the soil lies in front of it")
	_yard.add_line("wire", Vector3(-20, 0, 10), Vector3(-14, 0, 10), 1.0)
	check(_yard.plans.size() == 3, "wire of three pieces")
	_yard.remove_line(_yard.plans[1])
	check(_yard.plans.is_empty() and _yard.lines[-1]["kind"] == "trench", "a planned line can be given up whole")


func _work(limit: float, done: Callable) -> float:
	var t := 0.0
	_lazy = 0.0
	while t < limit and not done.call():
		_helper.step(DT)
		if _with_mate:
			_mate.step(DT)
			_nearest = minf(_nearest, _helper.body.position.distance_to(_mate.body.position))
		t += DT
		if _helper.mood == "MOOD_IDLE":
			_lazy += DT
		if roundi(t / DT) % 25 == 0:
			await process_frame
	return t


func _check_helper_builds() -> void:
	var before: int = _yard.built
	var solids: int = _field.solids.size()
	_yard.add_plan("sandbags", Vector3(-19, 0, -3), 0.3)
	_yard.add_plan("wire", Vector3(-15, 0, -4), 0.0)
	var trench: RefCounted = _yard.add_plan("trench", Vector3(-23, 0, 8.0), 0.0)
	var t: float = await _work(400.0, func() -> bool: return _yard.plans.is_empty())
	check(_yard.plans.is_empty() and _yard.built == before + 3, "the helper builds three fortifications by himself (%.0f s)" % t)
	check(_lazy < 2.0, "and does not idle meanwhile (%.1f s)" % _lazy)
	check(_field.solids.size() == solids + 2, "sandbags and wire stand on the field")
	check(_field.terrain.change_at(trench.at.x, trench.at.z) < -0.9, "the trench is a metre deep")
	_check_step(trench)
	_check_boards(trench)
	check(_yard.stock["fuel"] == 3 and _yard.stock["scrap"] == 0, "made of what was in the piles %s" % str(_yard.stock))
	# and with empty piles he gets the material himself
	_yard.stock = {"scrap": 0, "fuel": 0}
	_yard.add_plan("wire", Vector3(-12, 0, -4), 0.0)
	_yard.add_plan("sandbags", Vector3(-9, 0, 9.0), 0.0)
	t = await _work(600.0, func() -> bool: return _yard.plans.is_empty())
	check(_yard.plans.is_empty(), "with empty piles he gets the material himself (%.0f s, %s)" % [t, _helper.mood])


## From the step one shoots over the bank, down at whatever comes near; on the floor one is hidden.
func _check_step(trench: RefCounted) -> void:
	var front := Vector3.FORWARD.rotated(Vector3.UP, trench.yaw)
	var step: Vector3 = _range._on_ground(trench.at + front * 0.6)
	check(absf(_field.terrain.change_at(step.x, step.z) + 0.5) < 0.01, "a step half a metre deep runs along its front")
	var goal: Vector3 = _range._on_ground(trench.at + front * 6.0) + Vector3.UP * 0.1
	check(_field.cast(step + Vector3.UP * 1.27, goal).is_empty(), "from the step one can hit the ground six metres ahead")
	var floor_: Vector3 = _range._on_ground(trench.at + Vector3(0, 0, 0.15).rotated(Vector3.UP, trench.yaw))
	check(not _field.cast(floor_ + Vector3.UP * 1.0, goal).is_empty(), "on the floor one is behind the soil")


## Boards appear along a trench, leave room where another one joins, break in a blast and are mended.
func _check_boards(trench: RefCounted) -> void:
	var lining: Node3D = _yard.lining
	var mine: Array = lining.stretches.filter(func(s: RefCounted) -> bool: return s.at.distance_to(trench.at) < 0.5)
	check(mine.size() == 1 and mine[0].done == 1.0 and mine[0].node != null, "and boarded")
	if mine.is_empty():
		return
	var one: RefCounted = mine[0]
	var whole: int = one.node.mesh.surface_get_array_len(0)
	check(whole < 5000, "with few enough corners for a phone (%d)" % whole)
	_field.explode(_range._on_ground(one.at + Vector3(0.9, 0, 0)), Vector2(1, 1), 0.8)
	lining._blast(one.at + Vector3(0.9, 0, 0), 0.8)
	check(one.broken.size() > 0 and one.broken.size() < one.sections() and one.node.mesh.surface_get_array_len(0) < whole, "a blast tears out some of them (%d of %d)" % [one.broken.size(), one.sections()])
	lining.mend()
	check(one.broken.is_empty(), "and they are mended")


func _check_helper_gathers() -> void:
	_helper.next_order()
	check(_helper.order == "gather", "a new order")
	var before: int = _yard.stock["scrap"] + _yard.stock["fuel"]
	await _work(150.0, func() -> bool: return _yard.stock["scrap"] + _yard.stock["fuel"] >= before + 4)
	check(_yard.stock["scrap"] + _yard.stock["fuel"] >= before + 4, "he fills the piles %s" % str(_yard.stock))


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


## The same work alone and with a mate.
func _check_two() -> void:
	var times: Array[float] = []
	_helper.order = "build"
	_mate.order = "build"
	for both: bool in [false, true]:
		_with_mate = both
		_mate.body.position = _mate.home
		_helper.body.position = _helper.home
		_helper.body.put_down()
		_helper.job = {}
		_yard.stock = {"scrap": 8, "fuel": 6}
		var z := -26.0 if both else -28.5
		# enough work of every kind; two pieces of scrap are missing
		_yard.add_line("trench", Vector3(-26, 0, z + 34), Vector3(-19, 0, z + 34), 1.0)
		_yard.add_line("sandbags", Vector3(6, 0, z + 34.5), Vector3(10, 0, z + 34.5), 1.0)
		_yard.add_line("wire", Vector3(-10, 0, z + 27), Vector3(-4, 0, z + 27), 1.0)
		times.append(await _work(900.0, func() -> bool: return _yard.plans.is_empty()))
		check(_yard.plans.is_empty(), "%s: all done in %.0f s" % ["two" if both else "one", times[-1]])
	check(times[1] < times[0] * 0.65, "two are much quicker than one")
	check(_yard.stock["fuel"] == 6 and _yard.stock["scrap"] == 0 and _helper.body.cargo + _mate.body.cargo == "",
		"and bring no more than is needed %s" % str(_yard.stock))
	check(_nearest > 0.25, "without standing inside each other (%.2f m)" % _nearest)
	_range._on_pressed("order_1")
	check(_mate.order == "gather" and _helper.order == "build", "each has his own orders")
	_yard.stock = {"scrap": 0, "fuel": 0}
	await _work(120.0, func() -> bool: return _yard.stock["scrap"] + _yard.stock["fuel"] >= 4)
	check(_yard.stock["scrap"] + _yard.stock["fuel"] >= 4, "one gathers while the other rests")
	check(_helper.mood == "MOOD_SUPERVISE", "and calls it supervising")
