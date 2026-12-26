extends SceneTree
## Pictures of the small and the large map in a wave, and of the way to the flag.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/staff_map_shot.gd -- <folder> [pl|en]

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
	RenderingServer.render_loop_enabled = false
	_battle = current_scene
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle.field.set_process(false)
	_battle.controls.touch = true
	load("res://tools/bridge_sim.gd").fortify(_battle)
	_battle.yard.conjured = false
	_battle.wave = 2
	_battle.start_wave()
	_battle.lookout.put_flag(Vector2(-20, 12), 1.0)
	await _shot("1_small", 24.0)
	_battle._on_pressed("map")
	await _shot("2_large", 1.0)
	_battle._on_pressed("cancel")
	_battle.lookout.put_flag(Vector2(33, 24), 1.0)
	_battle.camera.view = 1
	_battle.camera.yaw = 0.4
	await _shot("3_behind", 0.3)
	_battle.lookout.put_flag(Vector2(3, 14), 1.0)
	_battle.camera.view = 0
	_battle.controls.touch = false
	await _shot("4_flag", 0.6)
	change_scene_to_file(game.TRAINING_RANGE if "TRAINING_RANGE" in game else "res://scenes/training_range.tscn")
	await process_frame
	await process_frame
	_battle = current_scene
	_battle.controls.touch = true
	_battle.set_process(false)
	_battle.controls.set_process(false)
	_battle._on_pressed("map")
	await _shot("5_range", 0.3)
	quit()


func _shot(named: String, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)
	_battle._refresh_hud()
	_battle.controls.queue_redraw()
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_jpg(_out.path_join(named + ".jpg"), 0.92)
	RenderingServer.render_loop_enabled = false
