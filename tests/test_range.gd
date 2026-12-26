extends "res://tests/test_base.gd"
## The training range as the player goes through it: walking, digging, shooting, houses and tanks.

const DT := 1.0 / 30.0

var _range: Control
var _field: Node3D
var _soldier: Node3D
var _far := Vector3(0, 1, -30)


func run() -> void:
	game.set_language("pl")
	change_scene_to_file(game.RANGE)
	await wait_frames(3)
	_range = current_scene
	_range.set_process(false)  # stepped by hand from here
	_range.controls.set_process(false)
	_field = _range.field
	_field.terrain.threaded = false
	for building: Node3D in _field.buildings:
		building.threaded = false
	_soldier = _range.soldier
	check(_range.camera.current and _soldier.position.distance_to(Vector3(0, 0, 14)) < 0.5, "the soldier stands at the start")
	_check_touch()
	_check_walking()
	_check_digging()
	_check_shooting()
	_check_house()
	await _check_tank()
	await _check_views_and_pause()


func _finger(index: int, at: Vector2, down := true) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = down
	_range.controls._unhandled_input(event)


func _slide(index: int, at: Vector2, by := Vector2.ZERO) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	event.relative = by
	_range.controls._unhandled_input(event)


## Several fingers at once: the left thumb walks while the right hand aims and presses buttons.
func _check_touch() -> void:
	var controls: Control = _range.controls
	var screen := Vector2(root.get_visible_rect().size)
	check(controls.size.is_equal_approx(screen), "the controls cover the screen (%s)" % controls.size)
	_finger(0, Vector2(180, screen.y - 180))
	_slide(0, Vector2(180, screen.y - 270))
	_finger(1, screen * 0.5)
	controls._process(DT)
	check(controls.touch and controls.move.y > 0.9 and not controls.trigger and controls.aim_at == screen * 0.5,
		"one finger walks, the other only aims at the ground")
	_check_tilt()
	_check_aiming()
	var places := {}
	for button: Array in controls.BUTTONS:
		var at: Vector2 = controls._place(button)
		places[button[0]] = at
		check(Rect2(Vector2.ZERO, screen).grow(-float(button[3])).has_point(at), "button %s fits on the screen" % button[0])
	_finger(2, places["tool"])
	check(_soldier.tool == "shovel", "the button changes the tool while walking")
	_finger(2, places["tool"], false)
	_finger(2, places["view"])
	_finger(2, places["view"], false)
	_range._process(DT)
	_finger(3, places["fire"])
	var yaw: float = _range.camera.yaw
	_slide(3, places["fire"] + Vector2(-50, 0), Vector2(-50, 0))
	controls._process(DT)
	_range._process(DT)
	check(controls.trigger and _range.camera.yaw > yaw + 0.1, "the finger that shoots can turn the view")
	controls.release()
	controls.touch = false
	_soldier.tool = "rifle"
	_soldier._dig = -1.0
	_range.camera.view = 0


## The finger 1 is on the ground. Aim, shoot with the left hand, then move the same thumb over to the right button.
func _check_tilt() -> void:
	var controls: Script = load("res://scripts/game/battle_controls.gd")
	check(controls.by_tilt(Vector3(0.004, 0.004, 0), 0.1) == Vector2.ZERO, "a resting phone keeps the view still")
	var camera: Node3D = load("res://scripts/game/player_camera.gd").new(_range.field)
	camera.look(controls.by_tilt(Vector3(0, 1, 0), 0.5))
	check(is_equal_approx(camera.yaw, 0.5), "turned to the left, the phone looks to the left by as much")
	camera.pitch = 0.0
	camera.look(controls.by_tilt(Vector3(1, 0, 0), 0.5))
	check(is_equal_approx(camera.pitch, 0.5), "its back raised, it looks up")
	# behind a tank or a man that looks up it stays above the ground
	camera.view = 1
	var lowest := 100.0
	for big: bool in [true, false]:
		for i in 12:
			var at: Vector3 = _range._on_ground(Vector3(-14 + i * 2.5, 0, 14))
			camera.yaw = i * 0.7
			camera.pitch = 0.9
			camera.follow(1.0, at, at + Vector3.UP, big)
			lowest = minf(lowest, camera.position.y - _range.field.terrain.height_at(camera.position.x, camera.position.z))
	check(lowest > 0.3, "from behind it never looks out of the ground (%.2f m above it)" % lowest)
	camera.free()


func _check_aiming() -> void:
	var controls: Control = _range.controls
	var camera: Camera3D = _range.camera
	var screen := Vector2(root.get_visible_rect().size)
	var places := {}
	for button: Array in controls.BUTTONS:
		places[button[0]] = controls._place(button)
	_finger(0, Vector2.ZERO, false)
	_slide(1, screen * Vector2(0.72, 0.3))
	_put(0, 14)
	_soldier._since = 10.0
	for i in 60:
		_step_all()
	var shift: Vector3 = camera.position - _soldier.position
	check(shift.x > 0.8 and shift.x < 3.4, "the view moves a little towards the aim (%.1f m)" % shift.x)
	check(not camera.is_position_behind(_soldier.position) and Rect2(Vector2.ZERO, screen).grow(-80).has_point(
		camera.unproject_position(_soldier.position)), "and the soldier stays on the screen")
	var still: Vector3 = camera.position
	for i in 30:
		_step_all()
	check(camera.position.distance_to(still) < 0.05, "it does not run away from a finger that keeps still")
	check(_soldier._since > 5.0, "aiming alone does not shoot")
	var hit: Vector2 = camera.unproject_position(_field.bullet(_soldier.muzzle(), _range._aim)["position"])
	check(controls.line_from != Vector2.INF and controls.line_to.distance_to(hit) < 3.0 and hit.distance_to(controls.aim_at) < 40.0,
		"the line ends where the bullet hits (%.1f px off)" % controls.line_to.distance_to(hit))
	_finger(2, places["fire_left"])
	_step_all()
	_step_all()
	check(_soldier._since < 0.2, "the left button shoots while the right hand aims")
	_finger(2, places["fire_left"], false)
	_finger(1, controls.aim_at, false)
	var aim: Vector3 = _range._aim
	_soldier._since = 10.0
	_finger(0, Vector2(180, screen.y - 180))
	_slide(0, Vector2(80, screen.y - 180))
	for i in 10:
		_step_all()
	check(_range._aim.is_equal_approx(aim) and _soldier._since > 5.0, "the aim stays for a moment, also while he walks")
	_finger(1, places["fire"])
	for i in 3:
		_step_all()
	check(_soldier._since < 0.2 and _range._aim.is_equal_approx(aim), "so the same thumb can go and shoot there")
	_finger(1, places["fire"], false)
	for i in 80:
		_step_all()
	check(_range._facing.x < -0.9 and controls.line_from == Vector2.INF, "then he looks where he goes, and the line is gone")
	_finger(0, Vector2.ZERO, false)
	# a wall between him and the aim ends the line
	_range._aim_left = 5.0
	var middle: Vector3 = _range.HOUSE
	_range._aim = middle + (middle - _soldier.position).normalized() * 12.0 + Vector3.UP
	_range._show_line_of_fire()
	var end: Vector2 = controls.line_to
	check(end.distance_to(camera.unproject_position(_range._aim)) > 40.0, "a house in the way ends the line")
	_range._aim_left = 0.0


func _step_all() -> void:
	_range.controls._process(DT)
	_range._process(DT)


func _walk(way: Vector3, seconds: float, trigger := false, aim := _far) -> void:
	for i in roundi(seconds / DT):
		_soldier.step(DT, way, aim, trigger)


func _put(x: float, z: float) -> void:
	_soldier.position = Vector3(x, _field.terrain.height_at(x, z), z)


func _check_walking() -> void:
	_put(-20, 4)
	_walk(Vector3(1, 0, 0), 2.0)
	check(_soldier.position.x > -14.0, "he walks (%.1f m in 2 s)" % (_soldier.position.x + 20.0))
	_put(-6, _range._trench(-6.0))
	var deep := _soldier.position.y
	_walk(Vector3(0, 0, 1), 1.5)
	check(_soldier.position.y > deep + 0.7, "he climbs out of the trench (%.2f m up)" % (_soldier.position.y - deep))
	_put(-9, 21)
	_walk(Vector3(0, 0, -1), 3.0)
	check(_soldier.position.z > 19.0, "a tent stops him (%.1f)" % _soldier.position.z)
	_put(33, 20)
	_walk(Vector3(1, 0, 0), 4.0)
	check(_soldier.position.x < _field.terrain.reach() - 1.0, "the field has an end")


func _check_digging() -> void:
	_put(-20, 6)
	_soldier.tool = "shovel"
	var at := Vector3(-20, 0, 4.8)
	var before: float = _field.terrain.height_at(at.x, at.z)
	_walk(Vector3.ZERO, 6.0, true, at)
	check(_field.terrain.height_at(at.x, at.z) <= before - 0.75, "the shovel digs a hole (%.2f m)" % (before - _field.terrain.height_at(at.x, at.z)))
	var heap := 0.0
	for x in range(-24, -15):
		for z in range(3, 9):
			heap = maxf(heap, _field.terrain.change_at(x, z))
	check(heap >= 0.25, "the soil lands on a heap")
	_walk(Vector3.ZERO, 2.0)
	_soldier.tool = "rifle"


func _check_shooting() -> void:
	var target: RefCounted = null
	for solid: RefCounted in _field.solids:
		if solid.kind == "target":
			target = solid
			break
	_put(target.at.x, target.at.z + 8.0)
	_walk(Vector3.ZERO, 1.0, true, target.at + Vector3(0, 0.9, 0))
	check(target.fallen, "a bullet knocks a target over")
	check(_field.effects.cases.size() > 0, "the case flies out")
	check(_soldier.ready_share() < 1.0, "the bolt takes time")


func _check_house() -> void:
	var house: Node3D = _field.buildings[0]
	var door: Vector3 = house.door_place(0)
	_put(door.x, door.z + (3.0 if door.z > house.position.z else -3.0))
	var way := Vector3(0, 0, signf(house.position.z - _soldier.position.z))
	# the hinge is at the side of the doorway: try both sides of it
	var inside := false
	for off: float in [0.45, -0.45]:
		_put(door.x + off, _soldier.position.z)
		var start := _soldier.position
		_walk(way, 1.4)
		inside = inside or _field.roof_over(_soldier.position) == house and _soldier.position.y > 0.05
		if not inside:
			_soldier.position = start
	check(inside, "he walks into the house (at %s)" % _soldier.position.snappedf(0.1))
	_put(house.position.x - 2.0, house.position.z + 9.0)
	_walk(Vector3(0, 0, -1), 3.0)
	check(_soldier.position.z > house.position.z + 2.0, "a wall stops him")


func _check_tank() -> void:
	var tank: Node3D = _range.tanks[0]
	_soldier.position = tank.position + Vector3(-2.6, 0, 0)
	_range._process(DT)
	check(_range._near == tank, "the tank can be entered from near")
	_range._on_pressed("use")
	await create_timer(1.3).timeout
	check(_range.tank == tank and tank.crew == _soldier.rig, "the soldier sits in the hatch")

	var from := tank.position
	for i in 60:
		tank.step(DT, 1.0, 0.0, _far, false)
	check(tank.position.z < from.z - 6.0, "the tank drives (%.1f m)" % from.distance_to(tank.position))
	check(_field.terrain.kind_at(tank.position.x - 1.2, tank.position.z + 5.0) != 0, "it leaves ruts")
	var links: Vector3 = tank.rig.skeleton.get_bone_pose_position(tank.rig._bones["track_l_3"])
	tank.step(DT, 1.0, 0.0, _far, false)
	check(not links.is_equal_approx(tank.rig.skeleton.get_bone_pose_position(tank.rig._bones["track_l_3"])), "its tracks run")

	var house: Node3D = _field.buildings[0]
	tank.position = house.position + Vector3(0, 0, 14)
	var before: float = house.integrity()
	var aim := house.position + Vector3(1.0, 1.6, 0)
	var shots := 0
	for i in 200:
		tank.step(DT, 0.0, 0.0, aim, true)
		_field._process(DT)
		shots += 1 if tank._since == 0.0 else 0
	house.flush()
	check(shots >= 2 and house.integrity() < before, "its gun hits the house (%d shots, %.3f left)" % [shots, house.integrity()])
	tank.step(DT, 0.0, 0.0, tank.position + Vector3(-5, -1.0, -8), false)
	_field.explode(Vector3(-20, _field.terrain.height_at(-20, -2), -2), Vector2(0.7, 12), 1.2)
	check(_field.terrain.change_at(-20, -2) < -0.4, "a blast leaves a crater")

	# with the whole weight against a wall
	before = house.integrity()
	tank._yaw = 0.0
	for i in 420:
		tank.step(DT, 1.0, 0.0, _far, false)
	house.flush()
	check(house.integrity() < before - 0.02 and tank.position.z < house.position.z + 3.0,
		"it goes through the wall (z %.1f from the middle, %.2f left)" % [tank.position.z - house.position.z, house.integrity()])
	var tree: RefCounted = null
	for solid: RefCounted in _field.solids:
		if solid.kind == "tree" and tree == null:
			tree = solid
	tank.position = tree.at + Vector3(0, 0, 6)
	for i in 60:
		tank.step(DT, 1.0, 0.0, _far, false)
	check(tree.fallen, "a tree falls before it")
	var wire: RefCounted = null
	for solid: RefCounted in _field.solids:
		if solid.kind == "wire":
			wire = solid
	tank.position = wire.at + Vector3(0, 0, 5)
	for i in 60:
		tank.step(DT, 1.0, 0.0, _far, false)
	check(wire.fallen and tank.position.z < wire.at.z, "barbed wire does not stop it")
	tank.position = Vector3(0, 0, 14)
	tank.step(DT, 0.0, 0.0, _far, false)
	_range._on_pressed("use")
	check(_range.tank == null and _soldier.rig.get_parent() == _soldier and _soldier.position.distance_to(tank.position) > 1.8,
		"the soldier gets out beside the tank")


func _check_views_and_pause() -> void:
	for view: String in ["behind", "eyes", "top"]:
		_range._on_pressed("view")
		_range._process(DT)
	check(_range.camera.view == 0, "three views in a circle")
	_range.go_back()
	check(paused and _range.get_node("%Pause").visible, "Escape pauses")
	_range.get_node("%Options").pressed.emit()
	await wait_frames(2)
	_range._options.go_back()
	await wait_frames(2)
	check(_range.get_node("%Pause").visible, "options return to the pause")
	_range.go_back()
	check(not paused and not _range.get_node("%Pause").visible, "Escape again goes on")
	_range.get_node("%Menu").pressed.emit()
	await wait_frames(4)
	check(current_scene.name == "MainMenu", "back to the menu")
	current_scene.get_node("%Range").pressed.emit()
	await wait_frames(6)
	check(current_scene != null and current_scene.name == "TrainingRange", "the menu leads to the range")
