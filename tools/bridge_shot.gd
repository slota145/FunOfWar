extends SceneTree
## Pictures of the defence of the bridge, for checking the look without a phone.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/bridge_shot.gd -- <folder> [pl|en]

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
	await _shot("1_start", 1.0)
	load("res://tools/bridge_sim.gd").fortify(_battle)
	_battle.soldier.position = _battle._on_ground(Vector3(0.5, 0, 14))
	await _shot("2_posts", 9.0)
	var eye := Camera3D.new()
	_battle.add_child(eye)
	eye.fov = 50.0
	eye.look_at_from_position(Vector3(16, 13, 22), Vector3(-1, 0, -3))
	eye.current = true
	await _shot("3_whole", 0.1)
	_battle.start_wave()
	await _shot("4_fight", 19.0)
	eye.look_at_from_position(Vector3(7, 3.2, 15.5), Vector3(1.0, 0.6, 5))
	await _shot("5_gun", 1.0)
	_battle.camera.current = true
	await _shot("6_top", 0.5)
	_battle.soldier.position = _battle._on_ground(Vector3(-2.5, 0, 8.2))
	_battle.camera.view = 1
	_battle.soldier.hurt(500.0, Vector3.ZERO, null)
	await _shot("7_hospital", 8.0)
	_battle._finish("won")
	await _shot("8_end", 0.1)
	quit()


## Plays on for some seconds, then takes the picture.
func _shot(named: String, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)
		if i % 60 == 0:
			await process_frame
	_battle.controls.queue_redraw()
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(_out.path_join(named + ".png"))
