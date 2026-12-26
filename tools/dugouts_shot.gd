extends SceneTree
## Pictures of the pits for guns and tanks, with everything in them, and of the mortar at work.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/dugouts_shot.gd -- <folder> [pl|en] [first picture]

const DT := 1.0 / 30.0
const NOBODY: Array[PlayerSoldier] = []

var _battle: Control
var _yard: Node3D
var _out := ""
var _eye := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(4)
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var game: Node = root.get_node("Game")
	game.settings_path = "user://screenshot_settings.cfg"
	game.set_language(args[1] if args.size() > 1 else "pl")
	game.set_quality("high")
	change_scene_to_file(game.BRIDGE)
	RenderingServer.render_loop_enabled = false
	await process_frame
	await process_frame
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.field.terrain.threaded = false
	_battle.controls.touch = true
	_battle.add_child(_eye)
	_eye.fov = 50.0
	_yard = _battle.yard
	for i in 4:
		_battle._welcome(Vector3(2.0 + i, 0, 20.0), _battle.field.buildings[1])
	_battle.soldier.position = _battle._on_ground(Vector3(8, 0, 21))
	_battle.camera.current = true
	_battle._on_pressed("build")
	_battle.hud.press("tab:1")
	await _shot("1_panel", 0.6)
	_battle._on_pressed("pit_tank")
	_battle.planner.down(Vector3(9, 0, 15), 1.0)
	_battle.planner.up()
	await _shot("2_ghost", 0.3)
	_battle._on_pressed("accept")
	_battle._on_pressed("cancel")
	_battle._on_pressed("cancel")
	await _play(34.0)
	var tank_pit: Vector3 = _yard.plans[0].at if not _yard.plans.is_empty() else Vector3(9, 0, 15)
	_look(tank_pit + Vector3(6, 4.5, 6), tank_pit)
	await _shot("3_digging", 0.0)
	var man: Node3D = _battle.soldier
	man.position = _battle._on_ground(Vector3(3, 0, 20))
	_yard.conjure(NOBODY)
	var places := {}
	for kind: String in ["pit_gun", "pit_mg", "pit_mortar"]:
		var near: Vector3 = {"pit_gun": Vector3(-9, 0, 14), "pit_mg": Vector3(3.6, 0, 9), "pit_mortar": Vector3(16, 0, 19)}[kind]
		places[kind] = _place(kind, near)
		_yard.add_plan(kind, places[kind], 0.0)
		while not _yard.plans.is_empty():
			_yard.conjure(NOBODY)
	_look(places["pit_gun"] + Vector3(4, 4, 5), places["pit_gun"])
	await _shot("4_empty_pit", 0.3)
	for kind: String in ["nest", "mortar"]:
		_yard.add_plan(kind, places["pit_mg" if kind == "nest" else "pit_mortar"], 0.0)
		_yard.conjure(NOBODY)
	_yard._refresh()
	var gun: Node3D = _battle.guns[0]
	gun.roll_to(places["pit_gun"], 0.0, _battle._ways)
	var tank := Tank.new(_battle.field, "medium_tank")
	tank.place(_battle._on_ground(Vector3(2.5, 0, 24)), 0.0)
	tank.enlist()
	_battle._on_made(tank)
	await _play(40.0)
	_battle.wave = 4
	_battle.start_wave()
	for i in 6:  # climbing in takes real time
		await _play(3.0)
		await create_timer(0.8).timeout
	await _play(12.0)
	_look(places["pit_gun"] + Vector3(3.6, 3.0, 4.6), places["pit_gun"] + Vector3(0, 0.2, -0.6))
	await _shot("5_gun", 0.0)
	_look(tank_pit + Vector3(-5.5, 3.0, -6), tank_pit + Vector3(0, 0.6, 0))
	await _shot("6_tank", 0.0)
	_look(places["pit_mg"] + Vector3(2.6, 2.4, 3.4), places["pit_mg"] + Vector3(0, 0.2, -0.5))
	await _shot("7_machine_gun", 0.0)
	var mortar: Node3D = _battle.guns[-1]
	var shots: int = mortar.shots
	for i in 300:
		if mortar.shots > shots:
			break
		await _play(DT)
	_look(places["pit_mortar"] + Vector3(1.6, 1.7, 2.4), places["pit_mortar"] + Vector3(0, -0.4, 0))
	await _shot("8_mortar_fires", 0.05)
	await _shot("9_mortar_loads", 1.6)
	_battle.camera.current = true
	_battle.soldier.position = _battle._on_ground(Vector3(3, 0, 15))
	await _shot("10_from_above", 1.0)
	_battle._man_gun(mortar)
	await _shot("11_player_at_mortar", 0.6)
	quit()


func _place(kind: String, near: Vector3) -> Vector3:
	for ring in 14:
		for i in 12:
			var at: Vector3 = _battle._on_ground(near + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0) * ring * 0.7)
			if _yard.fits(kind, at, 0.0):
				return at
	return near


func _look(from: Vector3, to: Vector3) -> void:
	_eye.look_at_from_position(from, to)
	_eye.current = true


func _play(seconds: float) -> void:
	for i in ceili(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)
	await process_frame


func _shot(called: String, seconds: float) -> void:
	await _play(seconds)
	if OS.get_cmdline_user_args().size() > 2 and int(called) < int(OS.get_cmdline_user_args()[2]):
		return
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(called + ".png"))
	RenderingServer.render_loop_enabled = false
	print("saved ", called)
