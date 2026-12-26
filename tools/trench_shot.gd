extends SceneTree
## Pictures of boarded trenches, a tank from below and a rolled drum, for checking the look without a phone.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/trench_shot.gd -- <folder> [pl|en]

const DT := 1.0 / 30.0

var _range: Control
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	RenderingServer.render_loop_enabled = false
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
	var yard: Node3D = _range.yard
	for line: Array in [[Vector3(-9, 0, 3.75), Vector3(-13, 0, 5.5)], [Vector3(-13, 0, 5.5), Vector3(-17.5, 0, 3.6)], [Vector3(-15.5, 0, 8.2), Vector3(-15.5, 0, 4.7)]]:
		yard.add_line("trench", line[0], line[1], 1.0)
	var nobody: Array[PlayerSoldier] = []
	while not yard.plans.is_empty():
		yard.conjure(nobody)
	for helper: Object in _range.helpers:
		helper.order = "follow"
	soldier.position = _range._on_ground(Vector3(-13.0, 0, 5.4))
	await _shot("1_top", 1.5)
	_range.camera.view = 1
	_range.camera.yaw = 1.15
	_range.camera.pitch = -0.25
	await _shot("2_behind", 0.8)
	soldier.position = _range._on_ground(Vector3(-6.2, 0, 2.4 if _range._trench(-6.2) < 3.1 else 3.15))
	_range.camera.yaw = 0.0
	_range.camera.pitch = -0.1
	await _shot("8_step", 0.8)
	_range.camera.view = 2
	_range.camera.pitch = -0.05
	await _shot("9_step_eyes", 0.5)
	soldier.position = _range._on_ground(Vector3(-13.0, 0, 5.4))
	_range.camera.view = 2
	_range.camera.yaw = 1.9
	_range.camera.pitch = -0.2
	await _shot("3_eyes", 0.5)
	_range.field.explode(_range._on_ground(Vector3(-11.4, 0, 4.9)), Vector2(1, 1), 1.0)
	_range.camera.view = 0
	await _shot("4_blast", 2.5)
	_range.camera.view = 1
	soldier.position = _range._on_ground(Vector3(-2, 0, 12))
	soldier.pick_up("fuel")
	_range.camera.yaw = 0.9
	_range.camera.pitch = -0.3
	await _shot("5_drum", 0.6)
	soldier.put_down()
	soldier.position = _range.tanks[0].door() if _range.tanks[0].has_method("door") else _range.tanks[0].position + Vector3(2.6, 0, 0)
	await _shot("6_beside", 0.3)
	_range._on_pressed("use")
	await create_timer(2.5).timeout
	_range.camera.pitch = 0.9
	_range.camera.yaw = 0.5
	await _shot("7_tank_below", 2.0)
	quit()


func _shot(name_: String, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		_range._process(DT)
		t += DT
		if fmod(t, 1.0) < DT:
			await process_frame
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_out.path_join(name_ + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false
