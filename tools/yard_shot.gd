extends SceneTree
## Pictures of the rear base and the building of fortifications, for checking the look without a phone.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/yard_shot.gd -- <folder> [pl|en]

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
	controls.aim_at = middle + Vector2(150, -120)
	soldier.position = _range._on_ground(Vector3(1.0, 0, 19.6))
	await _shot("1_yard", 0.5)
	soldier.position = _range._on_ground(Vector3(-13, 0, 8))
	var yard: Node3D = _range.yard
	yard.add_plan("sandbags", Vector3(-17, 0, 6), 0.0)
	yard.add_plan("wire", Vector3(-16.5, 0, 3.5), 0.0)
	yard.add_plan("trench", Vector3(-12.5, 0, 5.6), 0.0)
	_range._on_pressed("build")
	_range._on_pressed("sandbags")
	await _shot("2_planning", 0.2)
	controls.touch = true
	await _shot("3_planning_touch", 0.1)
	_range._on_pressed("cancel")
	_range._on_pressed("build")
	await _shot("4_choosing_touch", 0.1)
	_range._on_pressed("cancel")
	await _shot("5_helper_works", 24.0)
	controls.touch = false
	var tree: RefCounted = null
	for solid: RefCounted in _range.field.solids:
		if solid.kind == "tree" and (tree == null or solid.at.distance_to(yard.pile_at["wood"]) < tree.at.distance_to(yard.pile_at["wood"])):
			tree = solid
	_range.helper.body.put_down()
	_range.helper.body.position = tree.at + Vector3(1.0, 0, -0.2)
	_range.helper.job = yard.offer("chop", tree)
	soldier.position = tree.at + Vector3(-0.6, 0, -2.6)
	soldier.pick_up("bags")
	_range.camera.view = 1
	_range.camera.yaw = PI - 0.35
	await _shot("6_chopping", 1.95)
	quit()


## Plays on for some seconds, then takes a picture.
func _shot(name: String, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_range._process(DT)
		_range.field.effects._process(DT)
		if i % 20 == 0:
			await process_frame
	_range.controls.queue_redraw()
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	print("saved %s" % name)
