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
	controls.touch = true
	controls.aim_at = Vector2.INF
	_range._on_pressed("build")
	_range._on_pressed("trench")
	await _shot("2_drawing", 1.5)
	_drag(Vector3(-9.3, 0, 3.9), Vector3(-13, 0, 5.5))
	_drag(Vector3(-13, 0, 5.5), Vector3(-17.5, 0, 3.6))
	_drag(Vector3(-15.5, 0, 8.2), Vector3(-15.5, 0, 4.7))
	_drag(Vector3(-20, 0, 9), Vector3(-19, 0, 14))
	await _shot("3_ghosts", 0.1)
	_range._on_pressed("undo")
	_range._on_pressed("accept")
	_range._on_pressed("cancel")
	_range._on_pressed("wire")
	_drag(Vector3(-19, 0, 0.3), Vector3(-9, 0, 0.3))
	await _shot("4_wire", 0.1)
	_range._on_pressed("accept")
	_range._on_pressed("cancel")
	_range._on_pressed("cancel")
	await _shot("5_helper_works", 100.0)
	controls.touch = false
	var tree: RefCounted = null
	for solid: RefCounted in _range.field.solids:
		if solid.kind == "tree" and (tree == null or solid.at.distance_to(yard.pile_at["wood"]) < tree.at.distance_to(yard.pile_at["wood"])):
			tree = solid
	_range.helpers[0].body.put_down()
	_range.helpers[0].body.position = tree.at + Vector3(1.0, 0, -0.2)
	_range.helpers[0].job = yard.offer("chop", tree)
	soldier.position = tree.at + Vector3(-0.6, 0, -2.6)
	soldier.pick_up("bags")
	_range.camera.view = 1
	_range.camera.yaw = PI - 0.35
	await _shot("6_chopping", 1.95)
	quit()


func _drag(from: Vector3, to: Vector3) -> void:
	for k: float in [0.0, 0.3, 1.0]:
		var at: Vector3 = _range._on_ground(from.lerp(to, k))
		_range._on_drawn("down" if k == 0.0 else "move", _range.camera.unproject_position(at))
	_range._on_drawn("up", _range.camera.unproject_position(_range._on_ground(to)))


## Plays on for some seconds, then takes a picture.
func _shot(name: String, seconds: float) -> void:
	for i in roundi(seconds / DT):
		_range._process(DT)
		_range.field.effects._process(DT)
		if i % 60 == 0:
			await process_frame
	_range.controls.queue_redraw()
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	print("saved %s" % name)
