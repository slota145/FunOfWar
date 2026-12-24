extends SceneTree
## Screenshots of the menu screens, for checking the look without a phone. Run through tools/screenshot.sh.
## Arguments after "--": <output folder> [language].


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://screenshots"
	DirAccess.make_dir_recursive_absolute(out)
	var game: Node = root.get_node("Game")
	game.settings_path = "user://screenshot_settings.cfg"
	game.set_language(args[1] if args.size() > 1 else "pl")
	game.set_quality("high")
	change_scene_to_file(game.MAIN_MENU)
	await process_frame
	await process_frame
	var menu := current_scene
	var diorama: Node3D = menu.get_node("Diorama")
	# the moments worth seeing, stepped by hand because software rendering is slow
	diorama.set_process(false)
	var shots := {2.4: "1_menu_loading", 4.12: "2_menu_shot"}
	var t := 0.0
	for at: float in shots:
		while t < at:
			diorama._process(0.02)
			t += 0.02
		await _shot(out, shots[at])
	menu.get_node("%UpdateBar").show()
	menu.get_node("%UpdateNote").text = menu.tr("UPDATE_AVAILABLE") % 42
	menu._show_soon(true)
	await _shot(out, "3_menu_panels")
	menu._show_soon(false)
	for step: Array in [["%Options", "4_options"], ["%Changelog", "5_changelog"], ["%Roadmap", "6_roadmap"]]:
		menu.get_node(step[0]).pressed.emit()
		await _shot(out, step[1])
		menu._overlay.go_back()
		await process_frame
	quit()


func _shot(out: String, name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("saved %s" % name)
