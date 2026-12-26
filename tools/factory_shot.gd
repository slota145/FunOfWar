extends SceneTree
## Pictures of the factory: orders, a tank on its floor, the way out, the heavy gun, tanks in a battle and a repair.
## Run: xvfb-run godot --path . --resolution 1280x720 -s res://tools/factory_shot.gd -- <folder> [pl|en] [making|battle]

const DT := 1.0 / 30.0

var _battle: Control
var _yard: Node3D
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
	_yard = _battle.yard
	_yard.add_plan("factory", _battle._on_ground(Vector3(-22, 0, 24)), 0.0)
	_finish()
	var plant: Node3D = _yard.plant
	var hall: Vector3 = plant.house.position
	for i in 8:
		_battle._welcome(Vector3(-20.0 + i * 0.8, 0, 16.0), plant.house)
	_battle.soldier.position = _battle._on_ground(hall + Vector3(3.5, 0, -8))
	_battle.camera.current = true
	if not args.has("battle"):
		await _making(plant, hall)
	if not args.has("making"):
		await _fighting(plant)
	quit()


func _making(plant: Node3D, hall: Vector3) -> void:
	_battle._on_pressed("build")
	_battle.hud.press("tab:5")
	await _shot("1_orders", 1.0)
	_battle._on_pressed("medium_tank")
	_battle._on_pressed("make_heavy_gun")
	await _shot("2_ordered", 0.3)
	_battle._on_pressed("cancel")
	_yard.give("scrap", 20)
	await _play(0.6)
	_battle.soldier.position = hall + Vector3(2.9, 0.1, 1)
	while _yard.plans.is_empty() or _yard.plans[0].strokes < 52:
		await _play(0.5)
	await _shot("3_inside_from_above", 0.0)
	_look(hall + Vector3(5.0, 3.6, -11.5), hall + Vector3(0, 1.3, 0))
	await _shot("4_through_the_gate", 0.3)
	_finish()
	await _shot("5_leaves", 3.2)
	await _play(3.5)
	_yard.give("scrap", 10)
	while plant._made().is_empty():
		await _play(0.5)
	while plant._made()[0].strokes < 40:
		await _play(0.5)
	await _shot("6_heavy_gun_made", 0.0)
	_finish()
	var gun: Node3D = _battle.guns[-1]
	while not (gun.has_crew() and Vector2(gun.position.x - hall.x, gun.position.z - hall.z).length() > 6.5):
		await _play(0.3)
	_look(gun.position + Vector3(5, 2.8, -5), gun.position + Vector3(0, 0.9, 0))
	await _shot("7_heavy_gun_rolls", 0.0)


func _fighting(plant: Node3D) -> void:
	for kind: String in ["heavy_tank", "medium_tank", "make_heavy_gun"]:
		_yard.add_plan(kind, _battle._on_ground(Vector3(-13, 0, 17)), 0.0)
		_finish()
		if kind != "make_heavy_gun":
			_battle.tanks[-1].leaving = 0.0
			await _play(13.0)
	var gun: Node3D = _battle.guns[-1]
	gun.rolling = false
	gun.position = _battle._on_ground(Vector3(9, 0, 17))
	gun.rotation.y = 0.0
	gun._yaw = 0.0
	gun.placed = true
	gun._show_axles()
	_battle.wave = 5
	_battle.start_wave()
	await _play(21.0)
	_look(gun.to_global(Vector3(4.5, 3.0, 5.5)), gun.position + Vector3(0, 1.1, -1))
	await _shot("8_heavy_gun_fires", 0.0)
	_look(gun.to_global(Vector3(-4.0, 2.2, 2.5)), gun.position + Vector3(0, 1.0, 0.4))
	await _shot("8_heavy_gun_left", 0.6)
	for tank: Node3D in _battle.tanks:
		_look(tank.position + Vector3(5, 4.0, 7.5), tank.position + Vector3(0, 1.0, -3))
		await _shot("9_%s_fights" % tank.kind, 2.0)
	_battle.camera.current = true
	_battle.soldier.position = _battle._on_ground(Vector3(2, 0, 17))
	await _shot("10_from_above", 1.0)
	var one: Node3D = _battle.tanks[0]
	if one.driver:
		one.driver.leave_machine()
	_battle._sit_down(one)
	_battle.camera.view = 1
	await _shot("11_player_drives", 1.5)
	_battle._climb_out()
	for foe: Node3D in _battle.enemy_tanks:
		foe.hurt(100.0)
	_battle._coming.clear()
	_battle._tanks_coming = 0
	for head: RefCounted in _battle.enemies.duplicate():
		head.body.hurt(1000.0, Vector3.ZERO, null)
	await _play(1.0)
	one.health = one.strength * 0.4
	_yard.give("scrap", 5)
	for i in 80:
		if _battle.helpers.any(func(h: RefCounted) -> bool: return h.job.get("do", "") == "repair" and one.far(h.body.position) < 0.9):
			break
		await _play(0.5)
	_look(one.position + Vector3(-6, 3.0, 5), one.position + Vector3(0, 1.0, 0))
	await _shot("12_repair", 0.5)


func _finish() -> void:
	for plan: RefCounted in _yard.plans.duplicate():
		plan.got = int(plan.data()["need"])
		plan.strokes = plan.got * int(plan.data()["strokes"])
		_yard._show(plan)


func _look(from: Vector3, to: Vector3) -> void:
	_eye.look_at_from_position(from, to)
	_eye.current = true


func _play(seconds: float) -> void:
	RenderingServer.render_loop_enabled = false
	for i in ceili(seconds / DT):
		_battle._process(DT)
		_battle.field._process(DT)
	await process_frame


func _shot(called: String, seconds: float) -> void:
	await _play(seconds)
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(called + ".png"))
	print("saved ", called)
