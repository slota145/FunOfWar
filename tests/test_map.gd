extends "res://tests/test_base.gd"
## The small and the large map: what is on them, which enemies are seen, and the flag.

const DT := 1.0 / 30.0

var _battle: Control


func run() -> void:
	seed(4)
	change_scene_to_file(game.BRIDGE)
	await wait_frames(3)
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.field.terrain.threaded = false
	_battle.controls.touch = true
	_play(0.3)
	_check_signs()
	_check_flag()
	_check_hands()
	await _check_lookout()


func _play(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)


func _count(kind: String) -> int:
	return _battle.lookout.signs.filter(func(s: Dictionary) -> bool: return s["kind"] == kind).size()


func _check_signs() -> void:
	check(_battle.hud.shows("map") and _battle.hud.small_map.visible, "the small map is on the screen")
	check(_count("me") == 1 and _count("man") == _battle.squad.size() + _battle.helpers.size(), "the player and all of ours are on it (%d)" % _count("man"))
	check(_count("house") == _battle.field.buildings.size() - 1 and _count("icon") >= 6, "houses and places are on it")
	var at: Vector2 = _battle.hud.place_of("map")
	for button: Array in _battle.controls.BUTTONS:
		check(_battle.controls._place(button).distance_to(at) > float(button[3]) + 59.0, "it leaves the button %s free" % button[0])
	check(_battle.hud.place_of("ready").distance_to(at) > 59.0 + 40.0, "and the whistle")


func _tap(at: Vector2) -> void:
	for down: bool in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.pressed = down
		tap.position = at
		_battle.controls._on_touch(tap)


func _check_flag() -> void:
	_tap(_battle.hud.place_of("map"))
	_play(0.2)
	var map: Control = _battle.hud.large_map
	check(_battle.controls.mode == "map" and map.visible and not _battle.hud.small_map.visible, "a touch opens the large map")
	var goal := Vector2(-30, 40)
	var place: Vector2 = map.position + map.on_paper(goal)
	_tap(place)
	_play(0.2)
	check(Vector2(_battle.lookout.flag.x, _battle.lookout.flag.z).distance_to(goal) < 0.5, "a touch on the map plants the flag there %s" % _battle.lookout.flag)
	check(_count("flag") == 1, "it is on the map")
	_tap(place + Vector2(6, 4))
	check(_battle.lookout.flag == Vector3.INF, "a touch on the flag takes it away")
	_tap(place)
	_tap(Vector2(60, 700))
	_play(0.2)
	check(_battle.controls.mode == "play" and not map.visible, "a touch beside the map closes it")
	check(_battle.controls.flag_way.x < -0.3 and _battle.controls.flag_way.y > 0.3, "the arrow shows the way %s" % _battle.controls.flag_way)
	check(absf(_battle.controls.flag_far - _battle.soldier.position.distance_to(_battle.lookout.flag)) < 0.5, "and how far it is")
	_battle.camera.view = 1
	_battle.camera.yaw = PI
	_play(0.2)
	check(_battle.controls.flag_way == Vector2.ZERO or _battle.controls.flag_way.y < 0.0, "looking that way it is ahead %s" % _battle.controls.flag_way)
	_battle.camera.view = 0
	_battle.camera.yaw = 0.0
	_battle.soldier.position = _battle._on_ground(Vector3(goal.x + 1.0, 0, goal.y))
	_play(0.1)
	check(_battle.lookout.flag == Vector3.INF, "whoever arrives needs no flag any more")
	_battle.soldier.position = _battle._on_ground(Vector3(-1, 0, 19))


func _check_hands() -> void:
	_battle._on_pressed("map")
	_battle._on_pressed("sandbags")
	_battle._on_pressed("build")
	check(_battle.controls.mode == "map", "nobody builds with a map in his hands")
	_battle.go_back()
	check(_battle.controls.mode == "play", "back closes the map")


func _check_lookout() -> void:
	_battle.start_wave()
	_play(3.0)
	check(not _battle.enemies.is_empty() and _count("foe") == 0, "nobody knows of enemies far away (%d on their way)" % _battle.enemies.size())
	var foe: Node3D = _battle.enemies[0].body
	foe.position = _battle._on_ground(_battle.soldier.position + Vector3(2.5, 0, -14))
	for i in 60:
		_battle.field.now += DT
		_battle.lookout.step(DT)
	check(_battle.lookout.is_seen(foe) and _count("foe") >= 1, "one in the open is seen")
	foe.position = _battle._on_ground(Vector3(17, 0, -75))
	for i in 180:
		_battle.field.now += DT
		_battle.lookout.step(DT)
	check(not _battle.lookout.is_seen(foe), "and forgotten when he is gone")
	var before := Time.get_ticks_usec()
	for i in 200:
		_battle.lookout.step(DT)
	var cost := (Time.get_ticks_usec() - before) / 200000.0
	check(cost < 2.0, "the lookout is quick (%.3f ms a frame)" % cost)
	await wait_frames(1)
