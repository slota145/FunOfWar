extends SceneTree
## Pictures of the machines of the scrapyard: ordering, assembly, the truck, the bulldozer and the crane at work.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/machines_shot.gd -- <folder> [pl|en]

const DT := 1.0 / 30.0

var _battle: Control
var _big: Node3D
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
	_big = _battle.yard.big
	_look(Vector3(19, 9, 38), Vector3(29, 0.5, 25))
	await _shot("1_scrapyard", 0.5)
	var yard: Node3D = _battle.yard
	var shop: Node3D = _battle.field.add_building("workshop", _battle._on_ground(Vector3(6, 0, 20)), PI)
	yard.houses.append(shop)
	var house: Node3D = _battle.field.add_building("barracks", _battle._on_ground(Vector3(-22, 0, 17)), PI)
	for i in 8:
		_battle._welcome(Vector3(-2.0 + i * 0.8, 0, 27.0), house)
	_battle.soldier.position = _battle._on_ground(Vector3(1, 0, 26))
	_battle.camera.current = true
	_battle._on_pressed("build")
	await _shot("2_order", 1.0)
	yard.stock["scrap"] = 16
	_battle._on_pressed("bulldozer")
	var plan: RefCounted = yard.plans[0]
	var near: Vector3 = plan.at + Vector3(5, 3.2, 5)
	_look(near, plan.at + Vector3(0, 0.8, 0))
	while plan.strokes < 40:
		await _play(0.5)
	await _shot("3_assembly", 0.0)
	while not yard.plans.is_empty():
		await _play(0.5)
	var truck: Node3D = _big.add("work_truck", _battle._on_ground(Vector3(10, 0, 35.5)), -PI / 2)
	_big.add("crane", _battle._on_ground(Vector3(24, 0, 33)), 0.0)
	while truck.cargo < 9:
		await _play(0.5)
	_look(Vector3(19.5, 6.5, 37), Vector3(28.5, 1.0, 26))
	await _shot("4_work", 1.0)
	_look(Vector3(20.5, 3.0, 31.0), Vector3(27, 1.0, 26.5))
	await _shot("5_near", 2.0)
	_look(Vector3(37, 7, 38), Vector3(29, 1.5, 27))
	await _shot("6_crane", 3.0)
	while truck.position.x > 4.0:
		await _play(0.2)
	_look(truck.position + Vector3(-6, 3.0, -4.5), truck.position + Vector3(0, 0.8, 0))
	await _shot("7_haul", 0.0)
	while truck.cargo > 9 or truck.position.x > -20.0:
		await _play(0.2)
	_look(Vector3(-13, 5.5, 38), Vector3(-22, 0.8, 31.5))
	await _shot("8_unload", 0.2)
	# the player takes over
	var crane: Node3D = _big.find("crane")
	if crane.driver:
		crane.driver.leave_machine()
	_battle.camera.current = true
	_battle._sit_down(crane)
	await _shot("9_player_crane", 2.0)
	_battle.camera.view = 1
	await _shot("10_player_crane_behind", 1.0)
	_battle._climb_out()
	if truck.driver:
		truck.driver.leave_machine()
	_battle._sit_down(truck)
	_battle.camera.pitch = -0.2
	await _shot("11_player_truck", 1.5)
	_battle.camera.view = 2
	_battle.camera.pitch = -0.1
	await _shot("12_eyes", 1.0)
	_battle._climb_out()
	_battle._sit_down(crane)
	_battle.camera.yaw = crane.slew
	await _shot("13_crane_eyes", 1.0)
	_battle.camera.view = 0
	_look(Vector3(35, 4.5, 33.5), Vector3(31.6, 1.8, 29))
	await _shot("14_cabin", 0.2)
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
