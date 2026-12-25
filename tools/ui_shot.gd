extends SceneTree
## Pictures of the interface in the battle: the game, the card of a squad, building, six squads, a wave, and the mouse.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/ui_shot.gd -- <folder> [pl|en]

const DT := 1.0 / 30.0

var _battle: Control
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(3)
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var game: Node = root.get_node("Game")
	game.settings_path = "user://screenshot_settings.cfg"
	game.set_language(args[1] if args.size() > 1 else "pl")
	game.set_quality("high")
	change_scene_to_file(game.BRIDGE)
	await process_frame
	await process_frame
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.controls.touch = true
	var hud: Control = _battle.hud
	_battle.soldier.position = _battle._on_ground(Vector3(-16, 0, 28.5))
	await _shot("1_play", 3.0)
	var house: Node3D = VoxelBuilding.create("barracks")
	_battle.field.add_child(house)
	house.position = _battle._on_ground(Vector3(4, 0, 22))
	for i in 7:  # people without a truck
		_battle._welcome(Vector3(-14 + i, 0, 29), house)
	await _shot("2_people", 3.0)
	hud.press("squad:0")
	await _shot("3_card", 0.5)
	hud.press("man:%d" % hud.squads[0]["people"][2]["number"])
	await _shot("4_chosen", 0.1)
	hud.press("squad:all")
	await _shot("5_all", 0.1)
	hud.press("close")
	_battle._on_pressed("build")
	for i in 3:
		hud.press("tab:%d" % i)
		await _shot("6_build_%d" % i, 0.1)
	_battle.controls.touch = false
	hud.press("tab:0")
	await _shot("7_build_mouse", 0.1)
	_battle.controls.touch = true
	_battle._on_pressed("foreman_hut")
	_battle.planner.down(_battle._on_ground(Vector3(4.8, 0, 18)), 1.0)
	_battle.planner.up()
	await _shot("8_ghost", 1.0)
	_battle._set_mode("play")
	house.kind = "foreman_hut"
	for i in 4:
		_battle._welcome(Vector3(-19 + i * 1.6, 0, 31.5), house)
		_battle._on_pressed("give:%d:%s" % [2 + i, ["build", "gather", "follow"][i % 3]])
	await _shot("9_six", 1.0)
	_battle._on_pressed("move:3:4")
	_battle._refresh_hud()
	hud.press("squad:4")
	await _shot("10_six_card", 0.1)
	hud.press("close")
	_battle.wave = 4
	_battle.start_wave()
	_battle.hq = 30.0
	_battle.soldier.health = 60.0
	await _shot("11_wave", 6.0)
	_battle.controls.touch = false
	_battle.camera.view = 1
	await _shot("12_mouse", 0.5)
	_battle._finish()
	await _shot("13_end", 0.1)
	_battle._end.hide()
	_battle._pause.show()
	await _shot("14_pause", 0.0)
	quit()


func _shot(named: String, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)
	_battle._refresh_hud()
	_battle.controls.queue_redraw()
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png(_out.path_join(named + ".png"))
