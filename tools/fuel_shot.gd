extends SceneTree
## Pictures of the truck that fetches fuel: at the pump, on its way and at the base.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/fuel_shot.gd -- <folder> [pl|en]

const DT := 1.0 / 30.0

var _battle: Control
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	RenderingServer.render_loop_enabled = false
	seed(4)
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
	var yard: Node3D = _battle.yard
	for i in 3:
		_battle._welcome(Vector3(-3.0 + i, 0, 21.5), _battle.field.buildings[1])
	yard.stock["fuel"] = 0
	yard._refresh()
	var truck: Node3D = yard.big.add("work_truck", _battle._on_ground(Vector3(14, 0, 36)), -PI / 2)
	truck.fuel = 1.0
	_battle.soldier.position = _battle._on_ground(Vector3(6.6, 0, 40.2))
	_battle.camera.view = 0
	await _play(90.0, func() -> bool: return truck.carries("fuel") and truck.cargo == 2 and truck.driver.body.cargo == "fuel")
	await _shot("1_pump")
	await _play(60.0, func() -> bool: return truck.cargo == 6 and truck.speed > 0.3)
	await _shot("2_leaves")
	_battle.soldier.position = _battle._on_ground(Vector3(-19, 0, 36.5))
	await _play(90.0, func() -> bool: return truck.carries("fuel") and truck.cargo == 5)
	for i in 80:  # the drums roll in real time
		_battle._process(DT)
		await process_frame
	await _shot("3_base")
	quit()


func _play(seconds: float, done := Callable()) -> void:
	var t := 0.0
	while t < seconds and not (done.is_valid() and done.call()):
		_battle._process(DT)
		t += DT
		if fmod(t, 1.0) < DT:
			await process_frame
	print("%.0f s" % t)


func _shot(name_: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6:
		_battle._process(DT)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_out.path_join(name_ + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false
