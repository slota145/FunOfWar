extends SceneTree
## Pictures of the growing base: planning a building, its scaffolds, the truck with new helpers and the finished yard.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/base_shot.gd -- <folder> [pl|en]

const DT := 1.0 / 30.0

var _battle: Control
var _out := ""
var _eye := Camera3D.new()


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
	_battle.add_child(_eye)
	_eye.fov = 50.0
	var yard: Node3D = _battle.yard
	_battle.soldier.position = _battle._on_ground(Vector3(2, 0, 23.5))
	yard.give("scrap", 6)
	_battle._on_pressed("build")
	await _shot("1_choose", 1.0)
	_battle._on_pressed("barracks")
	_battle.planner.down(_battle._on_ground(Vector3(4.8, 0, 18)), 1.0)
	_battle.planner.up()
	await _shot("2_ghost", 1.0)
	_battle._on_pressed("accept")
	_battle._on_pressed("cancel")
	_battle._on_pressed("cancel")
	var plan: RefCounted = yard.plans[0]
	while plan.got < 7:
		await _play(1.0)
	_look(Vector3(10, 4.5, 26), Vector3(4.8, 0.8, 18.5))
	await _shot("3_scaffolds", 0.5)
	while not yard.plans.is_empty():
		await _play(1.0)
	_look(Vector3(3.5, 3.2, 27), Vector3(-3.2, 1.0, 33))
	await _shot("4_truck", 4.6)
	_look(Vector3(-9, 14, 41), Vector3(-2, 0, 20))
	for one: Array in [["workshop", Vector3(-17, 0, 14.5)], ["storehouse", Vector3(12, 0, 17)], ["foreman_hut", Vector3(-22, 0, 20)]]:
		var next: RefCounted = yard.add_plan(one[0], _battle._on_ground(one[1]), PI)
		next.got = next.data()["need"]
		next.strokes = next.got * next.data()["strokes"]
		yard._show(next)
	yard.add_line("trench", Vector3(5, 0, 8), Vector3(11, 0, 9), -1.0)
	yard.add_line("sandbags", Vector3(-9.6, 0, 6.0), Vector3(-1.8, 0, 6.0), 1.0)
	await _shot("5_base", 12.0)
	_look(Vector3(-26, 6, 27), Vector3(-15, 0.5, 15))
	await _shot("6_west", 1.0)
	_battle.camera.current = true
	_battle.camera.view = 0
	await _shot("7_play", 1.0)
	_battle._on_pressed("build")
	await _shot("8_choose_full", 1.0)
	quit()


func _look(from: Vector3, to: Vector3) -> void:
	_eye.look_at_from_position(from, to)
	_eye.current = true


func _play(seconds: float) -> void:
	for i in roundi(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)
	await process_frame


func _shot(named: String, seconds: float) -> void:
	await _play(seconds)
	_battle.controls.queue_redraw()
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(_out.path_join(named + ".png"))
