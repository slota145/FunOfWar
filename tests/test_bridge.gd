extends "res://tests/test_base.gd"
## The defence of the bridge: the place, the squad finding cover, the assault, the hospital, winning and losing.

const DT := 1.0 / 30.0

var _battle: Control


func run() -> void:
	seed(5)
	await _open()
	_check_place()
	_check_quiet()
	_check_cover()
	_check_duel()
	_check_hospital()
	_check_gun()
	_check_bags_and_gun()
	_check_by_hand()
	_check_moving_the_gun()
	_check_words()
	_check_waves()
	await _open()
	_check_loss()


func _open() -> void:
	change_scene_to_file(game.BRIDGE)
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


func _check_place() -> void:
	var field: Node3D = _battle.field
	check(field.is_deep(12.0, _battle.map.river(12.0)) and not field.is_deep(0.0, -7.0), "the river is deep, the bridge is not")
	var highest := 0.0
	for i in 30:
		var z := 1.0 - i * 0.55
		highest = maxf(highest, absf(field.floor_at(0.0, z, 0.3)))
	check(highest < 0.9, "one can walk over the bridge without climbing (%.2f)" % highest)
	var way: PackedVector3Array = _battle._ways.find(Vector3(0, 0, -20), Vector3(0, 0, 10))
	check(way.size() > 0 and Array(way).any(func(p: Vector3) -> bool: return absf(p.z + 7.0) < 1.0 and absf(p.x) < 3.2),
		"the way to the other bank leads over the bridge")
	var man: Node3D = _battle.soldier
	man.position = _battle._on_ground(Vector3(12, 0, 4))
	for i in 200:
		man.step(DT, Vector3.FORWARD, Vector3(12, 1, -30), false)
	check(not field.is_deep(man.position.x, man.position.z), "nobody walks into deep water")
	field.explode(Vector3(0, 0.6, -7), VoxelBuilding.SHELL, 1.2)
	check(not field.is_deep(0.0, -7.0) and field.floor_at(0.0, -7.0, 0.6) > 0.0, "shells do not break the bridge")
	man.position = _battle._on_ground(Vector3(0, 0, 25))


func _check_quiet() -> void:
	_play(20.0)
	check(_battle.phase == "quiet" and _battle.enemies.is_empty(), "the enemy waits until the player is ready")
	check(_battle.hud.shows("ready") and _battle.squad.size() == 8, "the squad and the button are there")
	var whistle: Vector2 = _battle.hud.place_of("ready")
	var screen: Vector2 = _battle.hud.size
	check(whistle.x > screen.x * 0.85 and whistle.y < screen.y * 0.45, "the whistle is in the corner, away from the view and the thumbs %s" % whistle)


func _check_cover() -> void:
	var before: Array = _battle.squad.map(func(m: RefCounted) -> Vector3: return m.post)
	load("res://tools/bridge_sim.gd").fortify(_battle)
	_play(10.0)
	var inside := 0
	for one: RefCounted in _battle.squad:
		if _battle.field.terrain.change_at(one.body.position.x, one.body.position.z) < -0.4:
			inside += 1
	check(before != _battle.squad.map(func(m: RefCounted) -> Vector3: return m.post) and inside >= 1, "men take the new trenches (%d)" % inside)
	var crowded := false
	var posts: Array = _battle.squad.filter(func(m: RefCounted) -> bool: return not m.body in _battle.gun.crew).map(
		func(m: RefCounted) -> Vector3: return m.post)
	for i in posts.size():
		for j in i:
			crowded = crowded or posts[i].distance_to(posts[j]) < 0.85
	check(posts.all(func(p: Vector3) -> bool: return not _battle.gun.in_front(p)), "nobody stands in front of the barrel")
	check(not crowded, "everybody has a place of his own")


func _check_duel() -> void:
	var from: Vector3 = _battle._on_ground(Vector3(0, 0, 14))
	var man: Node3D = _battle.soldier
	man.position = from
	_battle._arrive()
	var foe: Node3D = _battle.enemies[0].body
	foe.position = _battle._on_ground(Vector3(0, 0, 9))
	var bar: float = foe.health
	_battle.field.bullet(from + Vector3(0, 1.27, 0), foe.position + Vector3(0, 1.1, 0), man)
	check(foe.health < bar and foe.down, "the player's bullet knocks an enemy out")
	check(_battle.knocked_by_player == 1 and _battle._helmets.size() == 1, "it counts and a helmet is left")
	_battle.enemies.clear()
	_battle.field.people.erase(foe)
	foe.queue_free()
	var friend: Node3D = _battle.squad[0].body
	bar = friend.health
	_battle.field.bullet(friend.position + Vector3(0, 1.27, 4), friend.position + Vector3(0, 1.1, 0), man)
	check(friend.health == bar, "no harm to our own people")


func _check_hospital() -> void:
	var man: Node3D = _battle.soldier
	man.hurt(30.0, Vector3.ZERO, null)
	_play(12.0)
	check(man.health == 100.0, "small wounds heal with time")
	man.hurt(500.0, Vector3.ZERO, null)
	check(man.down and not man.visible, "the player falls")
	_play(_battle.NAP + 0.5)
	check(not man.down and man.visible and man.health == 100.0 and man.position.distance_to(_battle.BED) < 4.0, "and wakes up in the hospital")
	check(man.has_meta("plaster") and _battle.naps == 1, "with a plaster on the nose")


func _check_gun() -> void:
	var gun: Node3D = _battle.gun
	check(gun.free_place() < 0, "the gun has its crew")
	gun.crew[1].hurt(500.0, Vector3.ZERO, null)
	_play(12.0)
	check(gun.free_place() < 0 and not gun.crew[1].down, "a rifleman takes the empty place")


func _check_waves() -> void:
	_battle.knocked = 0
	_battle.hq = 100000.0  # this check is about the waves, not about the balance
	for wave in 4:
		_battle._on_pressed("ready")
		_play(DT)
		check(_battle.phase == "assault" and not _battle.hud.shows("ready"), "wave %d starts on demand" % (wave + 1))
		var met := 0
		var waited := 0.0
		while _battle.phase == "assault" and waited < 200.0:
			_play(1.0)
			waited += 1.0
			met = maxi(met, _battle.enemies.size())
			# whoever is left after a while is dealt with by hand
			if waited > 45.0:
				for one: RefCounted in _battle.enemies.duplicate():
					one.body.hurt(500.0, Vector3.ZERO, null)
				for tank: Node3D in _battle.enemy_tanks:
					if not tank.wrecked:
						tank.hurt(50.0)
		check(met > 4 and _battle.wave == wave + 1, "wave %d came and was beaten (%d at once)" % [wave + 1, met])
	check(_battle.phase == "quiet" and _battle.enemy_tanks.is_empty(), "after the last tank there is always another wave")
	check(_battle.yard.loose.size() == 2 * int(_battle.WRECK_SCRAP["medium_tank"]), "wrecks are left as scrap (%d)" % _battle.yard.loose.size())
	check(_battle.knocked == 8 + 13 + 18 + 1 + 22 + 1, "every enemy is counted (%d)" % _battle.knocked)
	var before: Dictionary = _battle.wave_data(40)
	check(before["men"] > 100 and before["tanks"] > 10 and before["within"] <= 45.0, "and they grow without end")
	check(_battle.field.people.all(func(m: Node3D) -> bool: return m.side > 0), "nobody is left behind")


func _check_loss() -> void:
	_battle.start_wave()
	_play(3.0)
	_battle.field.explode(_battle.HQ + Vector3(0, 1, 0), VoxelBuilding.SHELL, 1.0, {}, 1)
	check(_battle.hq == 100.0, "our own shells do not harm the headquarters")
	var tent: RefCounted = _battle._hq_solid
	_battle.field.struck.emit(tent, 30.0, -1)
	check(_battle.hq < 100.0 and _battle.phase == "assault", "the enemy harms the headquarters")
	_battle.field.struck.emit(tent, 100.0, -1)
	check(_battle.phase == "lost" and _battle._end.is_inside_tree(), "without the headquarters the battle is lost")
	_play(1.0)
	check(_battle.phase == "lost", "and stays lost")


func _check_words() -> void:
	for language: String in ["pl", "en"]:
		game.set_language(language)
		_battle.soldier.hurt(500.0, Vector3.ZERO, null)
		_battle._nap = 4.2
		_battle._show_state()
		check(_battle.hud.news.contains("5") and not _battle.hud.news.contains("HOSPITAL"), "the hospital says how long it takes (%s)" % language)
		_battle.soldier.revive(_battle.BED)


func _enemy(at: Vector3) -> Node3D:
	_battle._arrive()
	var foe: Node3D = _battle.enemies[-1].body
	_battle.enemies.pop_back()  # he just stands there
	foe.position = _battle._on_ground(at)
	return foe


func _gone(foe: Node3D) -> void:
	_battle.field.people.erase(foe)
	foe.queue_free()


## Bags right in front of the gun must not silence it.
func _check_bags_and_gun() -> void:
	var gun: Node3D = _battle.gun
	var bags: Array = []
	for far: float in [2.7, 6.0]:
		_battle._prop("sandbags_straight", gun.position + Vector3(0, 0, -far), 0.0, Vector3(1.0, 0.5, 0.23))
		_battle.field.solids[-1].strength = 2.2
		bags.append(_battle.field.solids[-1])
	var others: Array = _battle.squad.map(func(m: RefCounted) -> Node3D: return m.body)
	for man: Node3D in others:  # only the gun may shoot now
		if not man in gun.crew:
			man.down = true
	var foe := _enemy(Vector3(0.5, 0, -14))
	var shots: int = gun.shots
	_play(14.0)
	check(gun.shots > shots and foe.down, "the gun fires over the bags in front of it (%d shots)" % (gun.shots - shots))
	check(bags.all(func(b: RefCounted) -> bool: return b.strength == 2.2), "and does not blow them up")
	check(bags[0].half.y < 0.4 and bags[1].half.y == 0.5, "the nearest ones become an embrasure")
	for man: Node3D in others:
		man.down = false
	_gone(foe)


func _check_by_hand() -> void:
	var gun: Node3D = _battle.gun
	var man: Node3D = _battle.soldier
	var controls: Control = _battle.controls
	man.position = gun.spot(0) + Vector3(0, 0, 0.6)
	_play(0.1)
	check(controls.can_use and controls.use_text == "TOUCH_MAN_GUN", "next to the gun one can man it")
	_battle._on_pressed("use")
	_play(8.0)
	check(_battle.manned == gun and gun.crew[0] == man and gun.crew[1] != null, "the player is the gunner, somebody loads")
	var shots: int = gun.shots
	_play(2.0)
	check(gun.shots == shots and gun.ready_share() == 1.0, "the gun waits for his order")
	_battle.camera.view = 1
	_battle.camera.yaw = 0.6
	_play(3.0)
	check(absf(angle_difference(gun.rotation.y, 0.6)) < 0.15, "it turns to where he looks (%.2f)" % gun.rotation.y)
	_battle.camera.yaw = 0.0
	_play(3.0)
	var foe := _enemy(Vector3(gun.position.x, 0, 0.5))
	var knocked: int = _battle.knocked_by_player
	gun.aim_by_hand = foe.position + Vector3.UP * 0.6
	for i in 60:
		gun.trigger = false
		gun._turn(DT)
	gun.trigger = true
	gun._turn(DT)
	gun.trigger = false
	for i in 40:
		_battle.field._process(DT)
	check(gun.shots == shots + 1 and foe.down and _battle.knocked_by_player == knocked + 1, "his shot, his score")
	_gone(foe)
	_battle._on_pressed("use")
	_play(8.0)
	check(_battle.manned == null and gun.crew[0] != man and gun.free_place() < 0, "he leaves and the crew is whole again")
	_battle._on_pressed("use")
	man.position = gun.spot(0)
	_play(0.1)
	_battle._on_pressed("use")
	_play(0.1)
	man.hurt(500.0, Vector3.ZERO, null)
	_play(_battle.NAP + 1.0)
	check(_battle.manned == null and not man.down, "a wounded gunner leaves the gun")
	_battle.camera.view = 0


func _check_moving_the_gun() -> void:
	var gun: Node3D = _battle.gun
	var goal: Vector3 = _battle._on_ground(Vector3(-1.5, 0, 16))
	_battle._on_pressed("build")
	_play(0.1)
	check(not _battle.hud.closed.has("gun"), "the gun can be chosen")
	_battle._on_pressed("gun")
	var planner: Node3D = _battle.planner
	planner.down(goal, 1.0)
	planner.up()
	check(planner.ghosts.size() == 1 and planner.ghosts[0].good, "a tap leaves a ghost of the gun")
	planner.down(goal + Vector3(6, 0, 0), 0.5)
	planner.move(goal + Vector3(6, 0, -2))
	planner.up()
	check(planner.ghosts.size() == 1, "there is only one")
	planner.undo()
	planner.down(goal, 1.0)
	planner.move(goal + Vector3(-2, 0, -2))
	planner.up()
	_battle._on_pressed("accept")
	check(gun.rolling and _battle.controls.mode == "play", "the crew starts to push")
	_play(25.0)
	check(not gun.rolling and gun.position.distance_to(goal) < 0.4 and absf(gun._yaw - PI / 4) < 0.05, "and gets there (%s)" % gun.position)
	check(gun.solid.at.distance_to(gun.position) < 0.01 and not gun.solid.fallen, "it stands firmly again")
	check(_battle.field.solids.all(func(s: RefCounted) -> bool: return s.strength <= 0.0 or s.half.y == 0.5 or s.at.distance_to(gun.position) < 4.0),
		"the embrasure at the old place is closed")
	check(not _battle.yard.fits("gun", _battle.HQ, 0.0) and not _battle.yard.fits("gun", Vector3(15, 0, -7), 0.0), "not in a tent or in the river")
	check(not gun.roll_to(Vector3(0, 0, -90), 0.0, _battle._ways) or gun.rolling, "no way, no pushing")
	gun.rolling = false
	gun.solid.fallen = false
	_battle.camera.view = 0
