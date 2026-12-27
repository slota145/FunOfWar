extends SceneTree
## Looks for places where people get stuck: lets one walk from everywhere around bunkers, buildings and cliffs to the headquarters
## and back to the slits, and lets another one stagger about like a player.
## Run: godot --headless --path . -s res://tools/stuck_check.gd -- <houses|bunkers|cliffs|stagger>
## A few narrow corners always remain; in the game Trooper.help_on() gets people out of them.

const DT := 1.0 / 30.0

var _sim := load("res://tools/bridge_sim.gd")
var _battle: Control
const GOAL := Vector3(0, 0, 26)

var _bad := 0
var _all := 0
var _where := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(4)
	var what := OS.get_cmdline_user_args()[0]
	var game: Node = root.get_node("Game")
	game.settings_path = "user://stuck_%d.cfg" % OS.get_process_id()
	change_scene_to_file(game.BEACH)
	await process_frame
	await process_frame
	_battle = current_scene
	for node: Node in [_battle, _battle.controls, _battle.field]:
		node.set_process(false)
	_battle.field.terrain.threaded = false
	_battle.yard.conjured = true
	match what:
		"houses":
			for one: Array in [["barracks", Vector3(-22, 0, 20)], ["armoury", Vector3(-12, 0, 30)], ["storehouse", Vector3(18, 0, 20)], ["foreman_hut", Vector3(18, 0, 30)]]:
				_sim._finish_house(_battle, one[0], one[1], 0.0)
				await _around(one[1], 4.0, 0.8)
		"bunkers":
			for at: Vector3 in [Vector3(-6, 0, -14), Vector3(-14, 0, -9)]:
				_sim._finish_house(_battle, "bunker", at, PI)
				await _around(at, 3.6, 0.4)
				await _to_slits(_battle.yard.houses[-1])
				await load("res://tools/beach_sim.gd").new().prepare(_battle, PackedStringArray(["nests"]))
				print("with a machine gun")
				await _around(at, 2.4, 0.4)
				await _to_slits(_battle.yard.houses[-1])
			_sim._finish_house(_battle, "gun_bunker", Vector3(-24, 0, -10), PI)
			await _around(Vector3(-24, 0, -10), 4.4, 0.6)
		"cliffs":
			for x in range(-40, 41, 2):
				for z in range(-30, 9, 2):
					_walk(Vector3(x + 0.3, 0, z + 0.2), GOAL)
				await process_frame
			_report("cliffs")
		"stagger":
			var places: Array[Vector3] = [Vector3(-6, 0, -14), Vector3(-14, 0, -9)]
			for at in places:
				_sim._finish_house(_battle, "bunker", at, PI)
			await load("res://tools/beach_sim.gd").new().prepare(_battle, PackedStringArray(["nests"]))
			for at in places:
				for i in 40:
					_stagger(at)
					await process_frame
				_report("staggering at %s" % at)
	quit()


func _free(at: Vector3) -> bool:
	return not _battle.field.blocked(at.x, at.z, at.y) and not _battle.field.is_deep(at.x, at.z) and _battle.field.push_out(at, 0.28).distance_to(at) < 0.02


## From one place to another; false if he does not arrive.
func _walk(from: Vector3, to: Vector3, start: PlayerSoldier = null) -> bool:
	from = _battle._on_ground(from)
	if start == null and not _free(from):
		return true
	var man: PlayerSoldier = start if start else _man(from)
	var head := Trooper.new(man, _battle._ways)
	var t := 0.0
	while t < 60.0 and Vector2(man.position.x - to.x, man.position.z - to.z).length() > 0.5:
		head._helped = {}  # he has to manage on his own
		head._walk(DT, to)
		_battle.field.now += DT
		t += DT
	_all += 1
	var there := t < 60.0
	if not there:
		_bad += 1
		_where["%s -> %s ends %s%s" % [from.snappedf(0.1), to.snappedf(0.1), man.position.snappedf(0.01), "" if _free(man.position) else " IN A WALL"]] = true
	man.free()
	return there


func _man(at: Vector3) -> PlayerSoldier:
	var man := PlayerSoldier.new(_battle.field)
	_battle.field.add_child(man)
	man.position = at
	return man


func _around(at: Vector3, far: float, step: float) -> void:
	_battle._ways.forget()
	var n := roundi(far / step)
	for x in range(-n, n + 1):
		for z in range(-n, n + 1):
			_walk(at + Vector3(x * step, 0, z * step), GOAL)
		await process_frame
	_report("around %s" % at)


func _to_slits(house: Node3D) -> void:
	for own: Vector3 in Yard.SLITS["bunker"]:
		if _battle.yard.has_nest(house.to_global(own)):
			continue
		for i in 12:
			_walk(house.position + Vector3(5, 0, 0).rotated(Vector3.UP, TAU * i / 12.0), house.to_global(own))
		await process_frame
	_report("to the slits")


## Walks about at random near a place, and then wants to go home.
func _stagger(at: Vector3) -> void:
	var from: Vector3 = _battle._on_ground(at + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.2, 3.5)))
	if not _free(from):
		return
	var man := _man(from)
	for i in 16:
		var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		for k in 25:
			man.step(DT, way, man.position + way * 5.0, false)
			_battle.field.now += DT
	_walk(from, GOAL, man)


func _report(what: String) -> void:
	print("%s: %d of %d stuck" % [what, _bad, _all])
	for one: String in _where.keys().slice(0, 14):
		print("    ", one)
	_bad = 0
	_all = 0
	_where.clear()
