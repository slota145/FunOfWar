extends "res://tests/test_base.gd"
## Guns and ammunition: the armoury, what is made there, who gets it, crates on the line, grenades, rockets and the nest.

const DT := 1.0 / 30.0

var _battle: Control
var _yard: Node3D
var _arms: Node3D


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
	_arms = _yard.arms
	_check_closed()
	await _check_making()
	await _check_gear()
	await _check_player()
	_check_guns()
	_check_grenade()
	_check_rocket()
	await _check_nest()
	await _check_supply()


func _play(seconds: float, done := Callable()) -> float:
	var t := 0.0
	while t < seconds and not (done.is_valid() and done.call()):
		_battle._process(DT)
		_battle.field._process(DT)
		t += DT
		if roundi(t / DT) % 40 == 0:
			await process_frame
	return t


func _raise(kind: String, at: Vector3, yaw := 0.0) -> RefCounted:
	var plan: RefCounted = _yard.add_plan(kind, _battle._on_ground(at), yaw)
	plan.got = plan.data()["need"]
	plan.strokes = plan.got * plan.data()["strokes"]
	_yard._show(plan)
	return plan


func _check_closed() -> void:
	_battle._on_pressed("build")
	_battle._on_pressed("make_smg")
	_battle._refresh_hud()
	check(_yard.plans.is_empty(), "nothing is made without an armoury")
	check(_battle.hud.closed.get("nest", "") == "CLOSED_ARMOURY", "and the panel says so for the nest")
	_battle._on_pressed("cancel")
	_raise("armoury", Vector3(-20, 0, 20))
	check(_arms.is_open(), "the armoury opens")
	check(not _yard.may("armoury"), "one is enough")


func _check_making() -> void:
	_yard.give("scrap", 40)
	_battle._on_pressed("build")
	for i in 3:
		_battle._on_pressed("make_ammo")
	_battle._on_pressed("make_smg")
	_battle._on_pressed("cancel")
	check(_arms.orders().size() == 4, "four orders at the benches (%d)" % _arms.orders().size())
	check(_arms.orders().filter(func(p: RefCounted) -> bool: return _arms.is_next(p)).size() == 2, "two of them at a time")
	var t := await _play(200.0, func() -> bool: return _arms.orders().is_empty())
	check(_arms.orders().is_empty(), "the helpers made it all (%.0f s)" % t)
	var crates: int = int(_yard.stock["ammo"]) + _arms.boxes.size() + _battle.helpers.filter(func(h: RefCounted) -> bool: return h.body.cargo == "ammo").size()
	check(crates == 6 and int(_yard.stock["smg"]) == 1, "six crates and a gun (%d)" % crates)


func _check_gear() -> void:
	var one: RefCounted = _battle.helpers[1]
	_battle._on_pressed("kit:1:smg")
	check(one.gear("smg") == "comes" and _arms.spare("smg") == 0, "the gun is kept for him")
	_battle._on_pressed("kit:0:smg")
	check(_battle.helpers[0].gear("smg") == "", "and nobody else gets it")
	await _play(40.0, func() -> bool: return one.body.has("smg"))
	check(one.body.gun == "smg" and int(_yard.stock["smg"]) == 0, "he fetched it from the rack")
	_battle._on_pressed("kit:1:smg")
	check(one.gear("smg") == "goes", "he will bring it back")
	await _play(40.0, func() -> bool: return not one.body.has("smg"))
	check(one.body.gun == "rifle" and int(_yard.stock["smg"]) == 1 and _arms.spare("smg") == 1, "and it is on the rack again")


func _check_player() -> void:
	var man: Node3D = _battle.soldier
	_yard.give("grenades", 1)
	man.position = _battle._on_ground(_yard.pile_at["smg"] + Vector3(-1.0, 0, 0))
	for what: String in ["smg", "grenades"]:
		var offer: Dictionary = _yard.what(man.position, "", man)
		check(offer.get("do", "") == "arm" and offer["target"] == what, "the rack offers %s %s" % [what, str(offer.get("target"))])
		_yard.act(man, offer, DT)
	check(man.gun == "smg" and man.grenades == 3, "the player holds the gun and three grenades")
	_battle._on_pressed("tool")
	check(man.tool == "shovel", "after his gun comes the shovel")
	_battle._on_pressed("tool")
	check(man.tool == "rifle" and man.gun == "rifle", "then the rifle")
	_battle._on_pressed("tool")
	check(man.gun == "smg", "then the submachine gun")
	await wait_frames(1)


func _man(at: Vector3, side: int) -> Node3D:
	var man: Node3D = load("res://scripts/game/player_soldier.gd").new(_battle.field, "soldier" if side > 0 else "enemy_soldier")
	man.side = side
	_battle.field.add_child(man)
	man.position = _battle._on_ground(at)
	_battle.field.people.append(man)
	return man


func _check_guns() -> void:
	var man: Node3D = _man(Vector3(24, 0, 30), 1)
	man.damage = 34.0
	man.ammo = {"rifle": 20}
	man.equip("smg")
	var shots := func(seconds: float) -> int:
		var from: int = man.fired
		for i in roundi(seconds / DT):
			man.step(DT, Vector3.ZERO, man.position + Vector3(0, 1.2, -9), true)
		return man.fired - from
	var fast: int = shots.call(6.0)
	check(fast >= 20 and fast <= 45, "a submachine gun fires in bursts (%d in 6 s)" % fast)
	check(int(man.ammo["smg"]) == 90 - fast, "and its pouches get empty")
	man.ammo["smg"] = 0
	var slow: int = shots.call(12.0)
	check(slow > 0 and slow * 2 < fast * 2 * 0.7, "without ammunition he still shoots, but slowly (%d in 12 s)" % slow)
	check(is_equal_approx(man.supply(), 0.0), "he needs a crate")
	man.fill_up()
	check(is_equal_approx(man.supply(), 1.0), "a crate fills him up")
	_battle.field.people.erase(man)
	man.queue_free()


func _check_grenade() -> void:
	var field: Node3D = _battle.field
	var man: Node3D = _man(Vector3(24, 0, 33), 1)
	var foes := [_man(Vector3(24, 0, 23), -1), _man(Vector3(24.8, 0, 23.3), -1)]
	man.equip("grenades")
	check(man.throw_grenade(foes[0].position), "he throws")
	check(not man.throw_grenade(foes[0].position), "one at a time")
	var ground: float = field.terrain.height_at(24, 23)
	for i in 90:
		man.step(DT, Vector3.ZERO, man.position + Vector3(0, 1, -5), false)
		field._process(DT)
	check(man.grenades == 2, "two are left")
	check(foes.all(func(f: Node3D) -> bool: return f.down), "both enemies are out of the fight")
	check(field.terrain.height_at(24, 23) < ground, "and there is a crater")
	for one: Node3D in foes + [man]:
		field.people.erase(one)
		one.queue_free()


func _check_rocket() -> void:
	var field: Node3D = _battle.field
	var tank: Node3D = load("res://scripts/game/tank.gd").new(field, "enemy_medium_tank")
	tank.side = -1
	tank.health = 3.2
	tank.place(_battle._on_ground(Vector3(24, 0, 20)), PI)
	_battle.enemy_tanks.append(tank)
	var before: float = tank.health
	var man: Node3D = _man(Vector3(24, 0, 34), 1)
	man.ammo = {"rifle": 20}
	man.equip("launcher")
	check(man.gun == "rifle", "a launcher stays on his back until a tank comes")
	var head: RefCounted = load("res://scripts/game/trooper.gd").new(man, _battle._ways)
	head.tanks = _battle.enemy_tanks
	for i in 300:
		head.step(DT)
		field._process(DT)
	check(man.gun == "launcher" and tank.health < before, "he hits the tank (%.1f of %.1f)" % [tank.health, before])
	_battle.enemy_tanks.erase(tank)
	field.people.erase(man)
	man.queue_free()
	tank.queue_free()


func _check_nest() -> void:
	var guns: int = _battle.guns.size()
	_battle._on_pressed("build")
	_battle._on_pressed("nest")
	check(_battle.controls.mode == "draw", "a nest can be planned")
	_battle._on_pressed("cancel")
	var plan: RefCounted = _yard.add_plan("nest", _battle._on_ground(Vector3(9, 0, 14)), 0.0)
	check(_arms.count_of("make_mg") == 1, "its machine gun is ordered at once")
	_yard.give("scrap", 20)
	var t := await _play(200.0, func() -> bool: return not plan in _yard.plans)
	check(_battle.guns.size() == guns + 1, "the nest stands with its gun (%.0f s)" % t)
	var nest: Node3D = _battle.guns[-1]
	nest.ammo = 100
	_battle.wave = 2
	_battle.start_wave()
	t = await _play(60.0, func() -> bool: return nest.crew[0] != null and nest.crew[1] != null)
	check(nest.crew[0] != null and nest.crew[1] != null, "two people serve it in a battle (%.0f s)" % t)
	await _play(60.0, func() -> bool: return nest.shots > 30)
	check(nest.shots > 30, "and it fires (%d)" % nest.shots)
	var man: Node3D = _battle.soldier
	man.position = nest.door()
	await _play(0.1)
	_battle._on_pressed("use")
	check(_battle.manned == nest, "the player takes over")
	await _play(1.0)
	_battle._on_pressed("use")
	check(_battle.manned == null and man.position.distance_to(nest.position) < 3.0, "and leaves it")


func _check_supply() -> void:
	for i in 40:  # this wave has seen enough
		_battle.hq = 100.0
		for one: RefCounted in _battle.enemies.duplicate():
			one.body.hurt(1000.0, one.body.position + Vector3(0, 0, 1), null)
		await _play(1.0)
	await _play(200.0, func() -> bool: return _battle.phase != "assault" and _battle.helpers.all(func(h: RefCounted) -> bool: return not h.body.down))
	_battle.hq = 100.0
	_yard.give("ammo", 8 - int(_yard.stock["ammo"]))
	_battle.start_wave()
	var most := [0]
	await _play(60.0, func() -> bool:
		most[0] = maxi(most[0], _arms.boxes.size())
		return most[0] >= 2 or _battle.phase != "assault")
	check(most[0] >= 2, "helpers carry crates to the line (%d)" % most[0])
	for one in _battle.squad:
		one.body.ammo["rifle"] = 0
	await _play(40.0, func() -> bool: return _battle.squad.any(func(s: RefCounted) -> bool: return s.body.supply() > 0.9))
	check(_battle.squad.any(func(s: RefCounted) -> bool: return s.body.supply() > 0.9), "and the riflemen fill their pouches")
