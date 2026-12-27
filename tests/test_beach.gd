extends "res://tests/test_base.gd"
## The defence of the beach: the place, bunkers, boats that land or sink, the assault without an end, the record.

const DT := 1.0 / 30.0

var _battle: Control


func run() -> void:
	seed(5)
	game.settings_path = "user://test_beach.cfg"
	game.settings.set_value("progress", "beach", 0)
	await _open()
	_check_place()
	_check_quiet()
	_check_bunkers()
	_check_gun_bunker()
	_check_nest_inside()
	_check_front()
	_check_demolish()
	_check_unstick()
	_check_landing()
	_check_sinking()
	_check_ferry()
	_check_heavy()
	_check_shooting_at_boats()
	_check_pace()
	await _check_loss()


func _open() -> void:
	change_scene_to_file(game.BEACH)
	await wait_frames(3)
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.field.terrain.threaded = false


func _play(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)


func _way(from: Vector3, to: Vector3) -> bool:
	var way: PackedVector3Array = _battle._ways.find(from, to)
	return way.size() > 0 and Vector2(way[-1].x - to.x, way[-1].z - to.z).length() < 1.5


func _check_place() -> void:
	var field: Node3D = _battle.field
	var baked: BakedGround = load(BeachMap.GROUND)
	check(baked != null and _battle.map.baked_file() == BeachMap.GROUND, "the ground of the beach is baked")
	check(field.is_deep(0, -60) and not field.is_deep(0, -36) and not field.is_deep(0, -30), "the sea is deep, the beach is not")
	check(field.terrain.height_at(12, -10) > 3.0 and field.terrain.height_at(-12, -10) > 3.0 and field.terrain.height_at(0, -10) < 1.0, "two cliffs and a gap")
	for x: float in [-30.0, 0.0, 30.0]:
		check(_way(Vector3(x, 0, -34), Vector3(0, 0, 20)), "from the beach at %d one gets to the headquarters" % x)
	for at: Vector3 in [Vector3(-14, 0, -10), Vector3(14, 0, -12)]:
		check(_way(Vector3(0, 0, 20), at), "the cliff at %s can be reached" % at)
	for x in BeachMap.STAIRS:
		var man: Node3D = _battle.soldier
		man.position = _battle._on_ground(Vector3(x, 0, 7.4))
		for i in 120:
			man.step(DT, Vector3.FORWARD, Vector3(x, 1, -30), false)
		check(man.position.y > 2.8, "one can walk up the stairs at %.1f (%s)" % [x, man.position])
	_battle.soldier.position = _battle._on_ground(Vector3(0, 0, 25))


func _check_quiet() -> void:
	_play(12.0)
	check(_battle.phase == "quiet" and _battle.boats.is_empty() and _battle.held == 0.0, "no boats until the player is ready")
	check(_battle.hud.shows("ready") and _battle.hud.battle["clock"] == "0:00", "the whistle and the clock are there")
	check(_battle.gun.position.y > 3.0 and _battle.gun.crew.all(func(m: Node3D) -> bool: return m != null), "the gun stands on the cliff with its crew")
	check(not _battle.yard.fits("sandbags", Vector3(3, 0, -37), 0.0), "nothing is built in the surf")


func _check_bunkers() -> void:
	var yard: Node3D = _battle.yard
	check(yard.fits("bunker", Vector3(-14, 0, -9), PI), "bunkers fit on the cliff")
	check(yard.fits("bunker", Vector3(-5.4, 0, -9), PI), "and in the gap")
	check(yard.fits("gun_bunker", Vector3(22, 0, -26), PI) and yard.fits("gun_bunker", Vector3(-24, 0, -10), PI), "large ones on the beach and on the cliff")
	check(not yard.fits("bunker", Vector3(0, 0, -6), PI), "but not across the road")
	var sim: Script = load("res://tools/bridge_sim.gd")
	sim._finish_house(_battle, "bunker", Vector3(-14, 0, -9), PI)
	var house: Node3D = yard.houses[-1]
	check(house.kind == "bunker", "the bunker is built")
	var slits: Array = Yard.SLITS["bunker"].map(func(own: Vector3) -> Vector3: return house.to_global(own))
	_battle._give_posts()
	var inside: Array = _battle.squad.filter(func(m: RefCounted) -> bool:
		return slits.any(func(s: Vector3) -> bool: return Vector2(s.x - m.post.x, s.z - m.post.z).length() < 0.2))
	check(inside.size() == 3, "three riflemen go to its slit (%d)" % inside.size())
	_play(26.0)
	var man: Node3D = inside[0].body
	check(_battle.field.roof_over(man.position) == house, "they are inside (%s)" % man.position)
	var before: float = man.health
	_battle.field.explode(house.to_global(Vector3(0, 0.6, 2.6)), VoxelBuilding.SHELL, 1.2, {}, -1)
	check(before - man.health < 12.0 and not man.down, "a shell at the wall hardly hurts them (%.0f)" % (before - man.health))
	for i in 3:
		_battle.field.explode(house.to_global(Vector3(-1.5 + i * 1.4, 2.0, 2.0)), VoxelBuilding.SHELL, 1.2, {}, -1)
	check(house.integrity() > Yard.RUIN, "and concrete stands some of them")


func _check_gun_bunker() -> void:
	var sim: Script = load("res://tools/bridge_sim.gd")
	sim._finish_house(_battle, "gun_bunker", Vector3(-22, 0, -11), PI)
	var house: Node3D = _battle.yard.houses[-1]
	check(house.kind == "gun_bunker", "the bunker for a gun is built")
	var hall: Dictionary = _battle.yard.dugouts.pit_for("gun", house.position)
	check(not hall.is_empty() and absf(wrapf(float(hall["yaw"]), -PI, PI)) < 0.1, "a gun jumps into it and looks at the sea")
	_battle.gun.place(_battle._on_ground(hall["at"]), hall["yaw"])
	var muzzle: Vector3 = _battle.gun.position + Vector3(0, 1.2, -1.5)
	var hit: Dictionary = _battle.field.cast(muzzle, Vector3(-18, 0.0, -62))
	check(hit.is_empty() or (hit["position"] as Vector3).z < -40.0, "and shoots out of it (%s)" % hit.get("position", "free"))
	_battle.gun.place(_battle._on_ground(BeachMap.CLIFF_GUN), 0.0)


## Where one drags to is where a bunker shoots; a tap points it to the sea, and the button turns it.
func _check_front() -> void:
	var planner: Node3D = _battle.planner
	var at := Vector3(-24, 0, -10)
	planner.planner_at = Vector3(-24, 0, 0)
	planner.open("bunker")
	planner.down(at, 1.0)
	planner.up()
	check(planner.front(planner.chosen).z < -0.9, "a tap: it shoots to the sea")
	_battle._refresh_hud()
	check(_battle.controls.can_turn, "it can be turned")
	planner.turn_round()
	check(absf(planner.front(planner.chosen).x) > 0.9, "by a quarter")
	planner.undo()
	planner.down(at, 1.0)
	planner.move(at + Vector3(0, 0, -4))
	planner.up()
	check(planner.ghosts.size() == 1 and planner.accept() == 1, "dragged to the enemy it fits")
	planner.close()
	var plan: RefCounted = _battle.yard.plans.filter(func(p: RefCounted) -> bool: return p.kind == "bunker")[0]
	var slit: Vector3 = Vector3(0, 0, 1).rotated(Vector3.UP, plan.yaw)
	check(slit.z < -0.9, "and its slit looks there (%s)" % slit)
	load("res://tools/bridge_sim.gd")._finish_plans(_battle)


func _check_demolish() -> void:
	var yard: Node3D = _battle.yard
	var house: Node3D = yard.houses[-1]
	var place := house.position
	var yaw := house.rotation.y
	var man: Node3D = _battle.soldier
	man.position = _battle._on_ground(house.position + Vector3(0, 0, 3.2))
	_battle._on_pressed("build")
	_battle._refresh_hud()
	check(house.kind == "bunker" and _battle.hud.can_remove and _battle.hud.remove_text == "TOUCH_DEMOLISH", "a bunker near by can be taken down")
	_battle._on_pressed("remove")
	check(house in yard.houses, "one press is not enough")
	var lying: int = yard.loose.size()
	_battle._on_pressed("remove")
	_battle._on_pressed("cancel")
	check(not house in yard.houses and not house in _battle.field.buildings, "the second one does it")
	check(yard.loose.size() == lying + 12, "and all of its scrap lies there (%d)" % (yard.loose.size() - lying))
	check(yard.fits("bunker", place, yaw), "there is room for another one")
	_play(1.0)


func _check_unstick() -> void:
	var man: Node3D = _battle.soldier
	var house: Node3D = _battle.yard.houses.filter(func(h: Node3D) -> bool: return h.kind == "bunker")[0]
	man.position = house.to_global(Vector3(-1.9, 0, 0))
	check(not _battle.field.has_room(man.position), "in the middle of a wall")
	for i in 60:
		man.step(DT, Vector3.FORWARD, man.position + Vector3.FORWARD, false)
	check(_battle.field.has_room(man.position), "one gets out by walking")
	man.position = house.to_global(Vector3(0, 0, -0.5))
	var helper: Node3D = _battle.helpers[0].body
	helper.position = house.to_global(Vector3(1.9, 0, 0))
	_battle._on_pressed("unstick")
	for one: Node3D in [man, helper]:
		check(_battle.field.has_room(one.position) and _battle.field.roof_over(one.position) == null and _battle._ways.leads(one.position, _battle.HQ), "the button sets one down in the open (%s)" % one.position)


## A machine gun jumps into the bunker, helpers put it up there, two people serve it at the slit, and it falls with the bunker.
func _check_nest_inside() -> void:
	var yard: Node3D = _battle.yard
	var house: Node3D = yard.houses.filter(func(h: Node3D) -> bool: return h.kind == "bunker")[0]
	load("res://tools/bridge_sim.gd")._finish_house(_battle, "armoury", Vector3(-20, 0, 20), 0.0)
	var planner: Node3D = _battle.planner
	planner.open("nest")
	check(planner._marks.multimesh.instance_count == 1, "a golden mark in the empty bunker")
	planner.down(house.position + Vector3(0.6, 0, 0.9), 1.0)
	planner.up()
	check(planner.accept() == 1, "a tap on the bunker is enough")
	planner.close()
	var place: Vector3 = house.to_global(Yard.NEST_HALL)
	var plan: RefCounted = yard.plans.filter(func(p: RefCounted) -> bool: return p.kind == "nest")[0]
	check(plan.kind == "nest" and Vector2(plan.at.x - place.x, plan.at.z - place.z).length() < 0.01, "the plan is at the slit")
	check(not yard.fits("nest", place, 0.0), "there is room for one only")
	yard.give("mg", 1)
	var t := 0.0
	while plan in yard.plans and t < 150.0:
		_play(1.0)
		t += 1.0
	check(not plan in yard.plans, "a helper carries it in and puts it up (%.0f s)" % t)
	var nest: Node3D = _battle.guns[-1]
	check(nest is GunNest and nest.house == house, "it belongs to the bunker")
	_battle._give_posts()
	check(_battle.squad.all(func(m: RefCounted) -> bool: return Vector2(m.post.x - place.x, m.post.z - place.z).length() > 0.5), "no rifleman stands in its way")
	_play(20.0)
	check(nest.crew[0] != null and nest.crew[1] != null, "two people serve it")
	check(nest.crew[0] != null and nest.crew[0].position.y > house.position.y - 0.1 and nest.crew[0].lift == 0.0, "standing inside")
	var foe: Node3D = _battle.enemy_man(_battle.field)
	_battle.field.add_child(foe)
	_battle.field.people.append(foe)
	for x in range(-4, 5):  # some bags stand before the slit
		foe.position = _battle._on_ground(house.to_global(Vector3(x, 0, 5)))
		if nest._find_man() == foe:
			break
	for i in 90:
		nest.step(DT)
	check(nest.shots > 0 and (nest._enemy == foe or foe.down), "it shoots through the slit (%d)" % nest.shots)
	var shot: Vector3 = nest.muzzle().origin
	var hit: Dictionary = _battle.field.cast(shot, foe.position + Vector3(0, 1, 0), nest.solid.node)
	check(hit.is_empty() or hit["position"].distance_to(foe.position) < 1.5, "and the concrete is not in the way %s" % hit)
	_battle.field.people.erase(foe)
	foe.queue_free()
	nest.solid.strength = -1.0
	_battle.field.explode(nest.position, VoxelBuilding.SHELL, 1.2, {}, -1)
	check(nest.solid in _battle.field.solids, "a shell does not break it")
	house._full_count *= 4  # as if most of it were gone
	_play(0.2)
	check(not nest in _battle.guns and yard.dugouts.halls_for("nest").is_empty(), "it falls with its bunker")
	house._full_count /= 4


func _begin() -> void:
	_battle.start_wave()
	_battle._next_boat = 1e9
	_battle._next_ferry = 1e9
	for one: RefCounted in _battle.squad:  # nobody shoots
		one.body.down = true
		one.body.set_meta("nap", 1e9)


func _check_landing() -> void:
	_begin()
	var boat: Node3D = _battle.send_boat("landing_boat")
	check(boat.men.size() == 6 and _battle.enemies.is_empty() and _battle.enemies_left() == 6, "six men in the boat are not on the field yet")
	var t := 0.0
	while boat.state == "sail" and t < 40.0:
		_play(0.2)
		t += 0.2
	check(boat.state == "drop" and t < 30.0, "it runs aground after a while (%.0f s)" % t)
	_play(6.0)
	check(_battle.enemies.size() == 6, "all of them are ashore (%d)" % _battle.enemies.size())
	check(_battle.enemies.all(func(h: RefCounted) -> bool: return h.body.position.z > -41.0 and h.body.get_parent() == _battle.field and not _battle.field.is_deep(h.body.position.x, h.body.position.z)),
		"with dry heads")
	check(boat.state == "leave", "the empty boat goes back")
	_play(9.0)
	check(_battle.enemies.any(func(h: RefCounted) -> bool: return h.body.position.z > -30.0), "and they come up the beach")
	_play(20.0)
	check(_battle.boats.is_empty(), "the boat is gone")
	_clear()


func _clear() -> void:
	for head: RefCounted in _battle.enemies.duplicate():
		head.body.hurt(1000.0, head.body.position, null)
	_play(1.0)


func _check_sinking() -> void:
	var boat: Node3D = _battle.send_boat("landing_boat")
	_play(8.0)
	var knocked: int = _battle.knocked
	_battle.field.explode(boat.hull(), VoxelBuilding.SHELL, 1.2, {"node": boat, "position": boat.hull()}, 1)
	check(boat.is_afloat(), "one shell is not enough")
	for i in 4:
		_battle.field.explode(boat.hull(), VoxelBuilding.SHELL, 1.2, {"node": boat, "position": boat.hull()}, 1)
	check(not boat.is_afloat() and _battle.sunk == 1 and _battle.enemies_left() == 0, "some more sink it")
	check(boat._swimmers.size() == 6 and _battle.knocked == knocked, "everybody swims away unhurt")
	var before: float = boat._swimmers[0].position.z
	_play(3.0)
	check(boat._swimmers[0].position.z < before - 1.5, "back to the ships")
	_play(12.0)
	check(_battle.boats.is_empty() and _battle.enemies.is_empty(), "nothing is left of it")


func _check_ferry() -> void:
	var boat: Node3D = _battle.send_boat("tank_ferry")
	check(boat.tank != null and _battle.enemy_tanks.is_empty(), "a tank on the ferry")
	var t := 0.0
	while _battle.enemy_tanks.is_empty() and t < 60.0:
		_play(0.5)
		t += 0.5
	check(_battle.enemy_tanks.size() == 1, "it rolls onto the beach (%.0f s)" % t)
	var tank: Node3D = _battle.enemy_tanks[0]
	_play(50.0)
	for i in 12:
		if tank.position.z < -22.0:
			_play(5.0)
	check(tank.position.z > -22.0, "and drives up to the gap (%s)" % tank.position)
	tank.hurt(100.0)
	_play(1.0)
	check(tank.wrecked, "until it is hit")


func _check_heavy() -> void:
	var held: float = _battle.held
	check(_battle._kind_of_tank() == "enemy_medium_tank", "no heavy tanks at the beginning")
	_battle.held = _battle.HEAVY_FIRST + 1.0
	var boat: Node3D = _battle.send_boat("tank_ferry")
	check(boat.tank.kind == "enemy_heavy_tank", "whoever holds so long gets a heavy one")
	var t := 0.0
	var heavies := func() -> Array: return _battle.enemy_tanks.filter(func(o: Node3D) -> bool: return o.kind == "enemy_heavy_tank")
	while heavies.call().is_empty() and t < 60.0:
		_play(0.5)
		t += 0.5
	var tank: Node3D = heavies.call()[0]
	check(tank.position.z > -45.0, "it rolls onto the beach, too (%.0f s)" % t)
	for i in 24:
		if tank.position.z < -4.0:
			_play(5.0)
	check(tank.position.z > -4.0, "and gets through the gap (%s)" % tank.position)
	var shells := 0
	while not tank.wrecked and shells < 20:
		tank.hurt(1.1)
		shells += 1
	check(shells >= 7 and shells <= 9, "it takes %d shells of a field gun" % shells)
	_battle.held = 1e4
	var kinds: Array = range(60).map(func(_i: int) -> String: return _battle._kind_of_tank())
	check("enemy_medium_tank" in kinds and "enemy_heavy_tank" in kinds, "later both kinds come")
	_battle.held = held


func _check_shooting_at_boats() -> void:
	var gun: Node3D = _battle.gun
	check(gun.boats == _battle.boats and gun.reach > 60.0, "the gun knows the boats")
	for one: RefCounted in _battle.squad:
		one.body.down = false
		one.body.remove_meta("nap")
	var boat: Node3D = _battle.send_boat("landing_boat")
	var shots: int = gun.shots
	var t := 0.0
	while boat.state == "sail" and t < 25.0 and gun.shots == shots:
		_play(0.5)
		t += 0.5
	check(gun.shots > shots, "it shoots at one that is still on the water")


func _check_pace() -> void:
	check(_battle.pause_at(0.0) > 15.0 and _battle.pause_at(1200.0) == _battle.PAUSE_LEAST, "boats come ever more often")
	check(_battle.ferry_pause_at(600.0) < _battle.FERRY_PAUSE and _battle.men_at(0.0) < _battle.men_at(600.0), "and bring more")
	check(_battle.clock_text(605) == "10:05", "the clock reads well")
	_battle._next_boat = 0.0
	_play(3.0)
	check(_battle.boats.size() >= 1 and _battle.phase == "assault", "the next boat comes by itself")
	for i in 30:
		_battle.send_boat("landing_boat")
	check(_battle.boats.size() <= _battle.LANES * 2 + 1, "never two in one place")


func _check_loss() -> void:
	check(game.best_beach() > 30, "the record is saved during the battle (%d)" % game.best_beach())
	_battle.held = 754.0
	_battle.hq = 0.5
	_battle._lose()
	_play(4.0)
	await wait_frames(2)
	check(game.best_beach() == 754, "and at the end")
	var words := ""
	for label: Label in _battle.find_children("*", "Label", true, false):
		words += label.text + "\n"
	check(words.contains("12:34"), "the end shows how long the beach was held")
