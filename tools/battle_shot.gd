extends SceneTree
## Pictures of the big battle test, for checking the look without a phone.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/battle_shot.gd -- <folder> [pl|en]

var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var game: Node = root.get_node("Game")
	game.settings_path = "user://screenshot_settings.cfg"
	game.set_language(args[1] if args.size() > 1 else "pl")
	game.set_quality("high")
	change_scene_to_file(game.BATTLE_TEST)
	for i in 3:
		await process_frame
	var bench: Control = current_scene
	await _shot("1_intro")
	# a big battle, stepped by hand
	bench.settle = 1000.0
	bench.sizes.assign([100])
	bench.start()
	bench.set_process(false)
	for i in 110:
		bench._fight(1.0 / 25.0)
	bench._show_progress()
	await _shot("2_battle")
	bench._variant = "closeup"
	bench._place_camera()
	await _shot("3_closeup")
	bench._variant = ""
	for i in 9:
		var fps: float = [120.0, 97.0, 72.0, 58.0, 47.0, 36.0, 24.0, 17.0, 9.0][i]
		bench.results.append({"men_count": [10, 20, 40, 60, 80, 100, 150, 200, 300][i], "fps": fps, "low": fps * 0.7})
	bench._finish()
	await _shot("4_done")
	quit()


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	print("saved %s" % name)
