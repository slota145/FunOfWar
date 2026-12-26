extends SceneTree
## Pictures of the armoury: the house with its rack and crates, people at the benches, the card with guns, the nest,
## grenades and rockets in a battle.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/armoury_shot.gd -- <folder> [pl|en]

const DT := 1.0 / 30.0

var _battle: Control
var _out := ""
var _camera := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(4)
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
	_battle.add_child(_camera)
	_camera.fov = 45.0
	var yard: Node3D = _battle.yard
	var hud: Control = _battle.hud
	var house: Node3D = VoxelBuilding.create("barracks")
	_battle.field.add_child(house)
	for i in 5:
		_battle._welcome(_battle._on_ground(Vector3(-14 + i, 0, 29)), house)
	house.free()
	_finish("armoury", Vector3(-20, 0, 20))
	yard.give("scrap", 40)
	for kind: String in ["ammo", "smg", "grenades", "launcher", "mg"]:
		yard.give(kind, 3 if kind != "ammo" else 8)
	for i in 2:
		for kind: String in ["make_smg", "make_ammo"]:
			yard.arms.order(kind)
	await _play(24.0)
	await _look("1_house", Vector3(-23.5, 3.4, 11.5), Vector3(-20, 1.2, 19))
	await _look("2_rack", Vector3(-25.5, 1.9, 18.0), Vector3(-22.8, 0.7, 20.3))
	await _look("3_bench", Vector3(-20.0, 2.3, 14.2), Vector3(-21.2, 0.9, 17.3))
	_battle.soldier.position = _battle._on_ground(Vector3(-23.8, 0, 20.3))
	hud.press("squad:0")
	_battle._on_pressed("kit:1:smg")
	await _play(0.3)
	await _shot("4_card")
	hud.press("close")
	_battle._on_pressed("build")
	for tab in [0, 1, 4]:
		hud.press("tab:%d" % tab)
		await _shot("5_build_%d" % tab)
	_battle._on_pressed("cancel")
	for i in 5:
		for kind: String in ["smg", "grenades"]:
			_battle.helpers[i].body.equip(kind)
	_battle.helpers[2].body.equip("launcher")
	for at: Vector3 in [Vector3(-5.5, 0, 13.5), Vector3(5, 0, 14)]:
		_finish("nest", at)
	_battle.soldier.equip("smg")
	_battle.soldier.equip("grenades")
	_battle.soldier.position = _battle._on_ground(Vector3(0, 0, 16))
	_battle.wave = 3
	_battle.start_wave()
	var nest: Node3D = _battle.guns[-1]
	for i in 40:
		await _play(0.5)
		if nest.shots > 12 and nest._left > 0:
			break
	await _look("6_nest", nest.position + Vector3(2.2, 2.0, 2.6), nest.position + Vector3(-0.2, 0.8, -0.3))
	await _look("7_nest_side", nest.position + Vector3(-3.4, 1.7, -1.4), nest.position + Vector3(0, 0.8, 0))
	await _shot("8_wave")
	_battle.soldier.throw_grenade(Vector3(0, 0, 4))
	for i in 11:
		_battle.soldier.step(DT, Vector3.ZERO, Vector3(0, 1, 2), false)
	await _look("9_throw", _battle.soldier.position + Vector3(2.2, 1.8, -2.4), _battle.soldier.position + Vector3(0, 1.1, 0))
	await _play(10.0)
	if not _battle.manned:
		_battle._man_gun(nest)
	await _play(1.0)
	await _shot("10_manned")
	quit()


func _finish(kind: String, at: Vector3) -> void:
	var yard: Node3D = _battle.yard
	var plan: RefCounted = yard.add_plan(kind, _battle._on_ground(at), 0.0)
	plan.got = plan.data()["need"]
	plan.strokes = plan.got * plan.data()["strokes"]
	yard._show(plan)


func _play(seconds: float) -> void:
	RenderingServer.render_loop_enabled = false
	for i in roundi(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)
	await process_frame


func _look(named: String, from: Vector3, to: Vector3) -> void:
	var ground: float = _battle._on_ground(to * Vector3(1, 0, 1)).y if from.y < 5.0 and to.y < 2.5 and named.begins_with("1") else 0.0
	var usual := root.get_camera_3d()
	_camera.look_at_from_position(from + Vector3.UP * ground, to + Vector3.UP * ground)
	_camera.make_current()
	_battle.hud.hide()
	_battle.controls.hide()
	await _save(named)
	_battle.hud.show()
	_battle.controls.show()
	usual.make_current()


func _shot(named: String) -> void:
	_battle._refresh_hud()
	_battle.controls.queue_redraw()
	await _save(named)


func _save(named: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png(_out.path_join(named + ".png"))
