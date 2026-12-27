extends SceneTree
## Pictures of the beach and of the landing, for checking the look without a phone.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/beach_shot.gd -- <folder> [pl|en] [land|landing|bunkers|heavy|front]

const DT := 1.0 / 30.0

var _battle: Control
var _eye := Camera3D.new()
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(3)
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var game: Node = root.get_node("Game")
	game.settings_path = "user://screenshot_settings_%d.cfg" % OS.get_process_id()
	game.set_language(args[1] if args.size() > 1 else "pl")
	game.set_quality("high")
	change_scene_to_file(game.BEACH)
	await process_frame
	await process_frame
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.controls.touch = true
	_battle.add_child(_eye)
	var what := args[2] if args.size() > 2 else ""
	if what in ["", "land"]:
		await _land()
	if what in ["", "bunkers"]:
		await _bunkers()
	if what in ["", "landing"]:
		await _landing()
	if what in ["", "front"]:
		await _front()
	if what in ["", "heavy"]:
		await _heavy()
	quit()


## Which side of a bunker is the front, how it is turned and taken down, and the pause.
func _front() -> void:
	_battle.camera.current = true
	_put(Vector3(-20, 0, -4))
	for kind: String in ["bunker", "gun_bunker"]:
		_battle._set_mode("draw", kind)
		_battle.planner.down(Vector3(-24, 0, -9), 1.0)
		_battle.planner.up()
		await _shot("1_" + kind, 0.5)
		if kind == "bunker":
			_battle._set_mode("play")
	_battle.planner.turn_round()
	await _shot("2_turned", 0.3)
	_battle._set_mode("play")
	load("res://tools/bridge_sim.gd")._finish_house(_battle, "bunker", Vector3(-24, 0, -9), PI)
	_put(Vector3(-24, 0, -5.8))
	_battle._on_pressed("build")
	_battle.hud.press("tab:1")
	_battle._on_pressed("remove")
	await _shot("3_take_down", 0.3)
	_battle._on_pressed("cancel")
	_battle._set_paused(true)
	await _shot("4_pause", 0.0)
	_battle._set_paused(false)


## A machine gun in a bunker and a heavy tank of theirs.
func _heavy() -> void:
	await load("res://tools/beach_sim.gd").new().prepare(_battle, PackedStringArray(["bunkers"]))
	_battle.camera.current = true
	_put(Vector3(-10, 0, -5.0))
	_battle._on_pressed("build")
	_battle._set_mode("draw", "nest")
	await _shot("1_marks", 0.5)
	_battle.planner.down(Vector3(-10.5, 0, -10.0), 1.0)
	_battle.planner.up()
	await _shot("2_drawn", 0.3)
	_battle._on_pressed("cancel")
	_battle._set_mode("play")
	await load("res://tools/beach_sim.gd").new().prepare(_battle, PackedStringArray(["nests"]))
	_play(20.0)
	_battle.start_wave()
	_battle.held = 481.0
	_battle._next_ferry = 0.0
	_play(1.0)
	var boat: Node3D = _battle.boats.filter(func(b: Node3D) -> bool: return b.tank != null)[0]
	_play(15.0)
	_battle.hq = 1e6
	_look(boat.position + Vector3(5, 5, 9), boat.position + Vector3(0, 1, 0), 50)
	await _shot("3_ferry", 0.1)
	_look(Vector3(-10.5, 5.0, -10.3), Vector3(-10.5, 4.4, -20), 80)
	await _shot("4_slit", 0.1)
	var house: Node3D = _battle.yard.houses.filter(func(h: Node3D) -> bool: return h.kind == "bunker")[0]
	_look(house.to_global(Vector3(1.25, 2.1, -1.1)), house.to_global(Vector3(-0.3, 1.1, 1.2)), 80)
	await _shot("5_crew", 0.1)
	_look(house.to_global(Vector3(3.5, 1.8, 6)), house.to_global(Vector3(0, 1.4, 1.2)), 45)
	await _shot("6_outside", 0.1)
	var t := 0.0
	while _battle.enemy_tanks.is_empty() and t < 40.0:
		_play(0.5)
		t += 0.5
	_play(6.0)
	var tank: Node3D = _battle.enemy_tanks[0]
	_look(tank.position + Vector3(5, 3, 8), tank.position + Vector3(0, 1.4, 0), 55)
	await _shot("7_heavy", 0.1)
	var nest: Node3D = _battle.guns.filter(func(g: Node3D) -> bool: return g is GunNest)[0]
	_battle.soldier.position = nest.door()
	_battle.camera.current = true
	_battle._man_gun(nest)
	for view in 3:
		await _shot("8_manned_%d" % view, 1.0)
		_battle._on_pressed("view")


func _land() -> void:
	await _shot("1_start", 1.0)
	_look(Vector3(-30, 10, 3), Vector3(6, 0, -34), 58)
	await _shot("3_from_the_cliff", 0.1)
	_look(Vector3(-4, 1.6, 10), Vector3(3, 2.2, -20), 66)
	await _shot("4_gap", 0.1)
	_look(Vector3(9, 1.2, -33), Vector3(-6, 3, -12), 66)
	await _shot("5_from_the_sea", 0.1)
	_battle.camera.current = true
	_put(Vector3(12, 0, -8.5))
	await _shot("6_gun_top", 2.0)
	_battle._on_pressed("view")
	await _shot("7_gun_behind", 1.0)
	_battle._on_pressed("view")
	_battle._on_pressed("view")
	RenderingServer.render_loop_enabled = false
	for i in 40:  # the far parts of the ground need a moment
		await create_timer(0.1).timeout
	_look(Vector3(-46, 46, 62), Vector3(2, 0, -14), 46)
	await _shot("8_whole", 0.1)
	_look(Vector3(-10, 40, 14), Vector3(-10, 0, -34), 50)
	await _shot("9_from_above", 0.1)


func _bunkers() -> void:
	await load("res://tools/beach_sim.gd").new().prepare(_battle, PackedStringArray(["forts", "bunkers"]))
	_play(14.0)
	_look(Vector3(-12, 7.5, -24), Vector3(-15, 3, -9), 60)
	await _shot("1_from_the_beach", 0.1)
	_look(Vector3(-19, 9.0, 0), Vector3(-14, 3.4, -13), 60)
	await _shot("2_from_behind", 0.1)
	_look(Vector3(-5.4, 1.6, -6.3), Vector3(-5.4, 1.3, -20), 70)
	await _shot("3_inside", 0.1)
	_look(Vector3(-24.5, 5.4, -7.6), Vector3(-21, 4.2, -14), 80)
	await _shot("4_gun_inside", 0.1)
	_battle.camera.current = true
	_put(Vector3(-10, 0, -5.5))
	await _shot("5_top", 1.0)
	_battle._on_pressed("build")
	_battle.hud.press("tab:1")
	await _shot("6_cards", 0.5)
	_battle._on_pressed("bunker")
	_battle.planner.down(Vector3(-12, 0, -5), 1.0)
	_battle.planner.up()
	await _shot("7_drawing", 0.5)
	_battle._on_pressed("cancel")


func _landing() -> void:
	_battle._on_pressed("ready")
	_play(15.5)
	_battle.send_boat("tank_ferry")
	_look(Vector3(-16, 7, -15), Vector3(2, 0, -42), 60)
	await _shot("a_boats", 0.1)
	for i in 6:
		_play(4.0)
		_look(Vector3(-14, 5, -20), Vector3(2, 0, -42), 60)
		await _shot("b_landing_%d" % i, 0.1)


	var boat: Node3D = _battle.send_boat("landing_boat")
	_play(9.0)
	for k in 3:
		boat.hurt(1.2)
	_play(1.6)
	_look(boat.position + Vector3(-9, 5, 8), boat.position, 50)
	await _shot("c_sunk", 0.1)
	_play(2.0)
	await _shot("d_sunk", 0.1)
	_battle.held = 754.0
	_battle.sunk = 9
	_battle._lose()
	await _shot("e_end", 4.0)
	await create_timer(1.0).timeout
	await _shot("f_end", 0.5)


func _put(at: Vector3) -> void:
	_battle.soldier.position = _battle._on_ground(at)
	_battle.camera._centre = Vector3.INF


func _look(from: Vector3, at: Vector3, fov: float) -> void:
	_eye.fov = fov
	_eye.look_at_from_position(from, at)
	_eye.current = true


func _play(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)


func _shot(named: String, seconds: float) -> void:
	RenderingServer.render_loop_enabled = false
	for i in roundi(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)
		if i % 10 == 0:
			await process_frame
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await process_frame
	root.get_texture().get_image().save_png(_out.path_join(named + ".png"))
	print("saved ", named)
