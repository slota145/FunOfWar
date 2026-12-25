extends SceneTree
## Pictures of the country around the bridge from many places, with the time that it takes to make it.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/map_shot.gd -- <folder> [names of views]

## Name -> where the camera is and what it looks at.
const VIEWS := {
	"a_all": [Vector3(0, 95, 105), Vector3(0, 0, 8)], "b_village": [Vector3(-6, 16, -14), Vector3(2, 0, -46)],
	"c_bridge": [Vector3(17, 13, 14), Vector3(0, 0, -5)], "d_west": [Vector3(-22, 14, 12), Vector3(-46, 0, -10)],
	"e_farm": [Vector3(44, 14, 66), Vector3(59, 0, 48)], "f_depot": [Vector3(16, 9, 30), Vector3(9, 0, 42)],
	"g_eyes_north": [Vector3(1, 1.7, 6), Vector3(3, 2.6, -40)], "h_eyes_river": [Vector3(-10, 2.2, 1), Vector3(-50, 1, -8)],
	"i_base": [Vector3(-4, 22, 48), Vector3(-4, 0, 26)], "j_eyes_south": [Vector3(3, 1.7, 9), Vector3(14, 2.2, 60)],
	"k_east": [Vector3(20, 14, 4), Vector3(50, 0, -12)], "l_far": [Vector3(0, 9, -30), Vector3(40, 6, -80)],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	var game: Node = root.get_node("Game")
	game.settings_path = "user://screenshot_settings.cfg"
	game.set_language("pl")
	game.set_quality("high")
	var before := Time.get_ticks_msec()
	change_scene_to_file(game.BRIDGE)
	await process_frame
	await process_frame
	print("made in %d ms" % (Time.get_ticks_msec() - before))
	var battle: Control = current_scene
	battle.set_process(false)
	battle.field.terrain.flush()
	for one: Control in battle.find_children("*", "Control", true, false):
		one.hide()
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.far = 420.0
	eye.fov = 55.0
	eye.current = true
	for view: String in VIEWS:
		if args.size() > 1 and not Array(args.slice(1)).any(func(a: String) -> bool: return view.begins_with(a)):
			continue
		eye.look_at_from_position(VIEWS[view][0], VIEWS[view][1])
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0].path_join(view + ".png"))
		print("%s: %d draws, %d k triangles" % [view, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	quit()
