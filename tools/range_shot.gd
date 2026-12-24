extends SceneTree
## Pictures of the training range in all views, for checking the look without a phone.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/range_shot.gd -- <folder> [pl|en]

const DT := 1.0 / 30.0

var _range: Control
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
	change_scene_to_file(game.RANGE)
	await process_frame
	await process_frame
	_range = current_scene
	_range.set_process(false)
	_range.controls.set_process(false)
	var soldier: Node3D = _range.soldier
	var controls: Control = _range.controls
	var middle := Vector2(root.get_visible_rect().size) * 0.5
	controls.aim_at = middle + Vector2(120, -160)
	soldier.position = Vector3(3.5, 0, 12.5)
	await _shot("1_top", 0.5)

	soldier.position = Vector3(-4, 0.5, 5.5)
	soldier.tool = "shovel"
	controls.aim_at = middle + Vector2(70, 0)
	controls.trigger = true
	await _shot("2_digging", 6.4)
	controls.trigger = false
	soldier.tool = "rifle"

	soldier.position = Vector3(-1, 0.5, 1)
	_range.camera.view = 1
	_range.camera.yaw = -0.25
	_range.camera.pitch = -0.05
	await _shot("3_behind", 1.0)
	_range.camera.view = 2
	_range.camera.yaw = 0.3
	controls.trigger = true
	await _shot("4_eyes", 0.10)
	controls.trigger = false

	var tank: Node3D = _range.tanks[0]
	_range._sit_down(tank)
	_range.camera.view = 0
	controls.move = Vector2(0.25, 1)
	controls.aim_at = middle + Vector2(260, -260)
	await _shot("5_tank_top", 2.0)
	_range.camera.view = 1
	_range.camera.yaw = -0.35
	_range.camera.pitch = -0.08
	controls.move = Vector2.ZERO
	controls.trigger = true
	await _shot("6_tank_fires", 6.0)
	controls.trigger = false
	tank.position = Vector3(12, 0.3, -4)
	tank._yaw = 0.0
	controls.move = Vector2(0, 1)
	_range.camera.yaw = 0.7
	_range.camera.pitch = -0.35
	await _shot("7_through_the_house", 4.0)
	_range.camera.view = 2
	_range.camera.pitch = -0.1
	await _shot("8_hatch", 0.2)
	controls.touch = true
	_range.camera.view = 0
	controls.move = Vector2.ZERO
	controls.aim_at = Vector2.INF
	tank.position = Vector3(6, 0.3, 6)
	await _shot("9_touch", 1.0)
	_range._set_paused(true)
	await _shot("10_pause", 0.0)
	paused = false
	quit()


## Plays on for some seconds, then takes a picture.
func _shot(name: String, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_range._process(DT)
		_range.field._process(DT)
		_range.field.effects._process(DT)
		if i % 15 == 0:
			await process_frame
	_range.controls.queue_redraw()
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	print("saved %s: %d draw calls, %d thousand triangles" % [name, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0])
