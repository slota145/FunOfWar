extends Screen
## The training range, the first playable place: walk, dig, shoot at targets, take a tank for a ride,
## pull houses down, and build fortifications with two helpers. No enemy and no way to lose.

## How long the aim stays after the finger is gone.
const AIM_KEPT := 2.0
const CHUNKS := 9
const START := Vector3(0, 0, 14)
const HOUSE := Vector3(13, 0, -11)
const BARN := Vector3(-16, 0, -13)
const SHED := Vector3(24, 0, 4)
const CAMP := Vector3(-9, 0, 17)
## Piles of wood and sandbags, and the sand pit.
const WOOD := Vector3(-3.0, 0, 21.5)
const BAGS := Vector3(0.2, 0, 21.5)
const SAND := Vector3(5.2, 0, 21.5)
const TANKS := {"medium_tank": Vector3(7, 0, 13), "heavy_tank": Vector3(13.5, 0, 13)}
const TARGETS: Array[Vector3] = [Vector3(-6, 0, -9), Vector3(-2.5, 0, -12), Vector3(1, 0, -8), Vector3(3.5, 0, -14), Vector3(0, 0, -19)]
const BOARD_FROM := 3.9

var field := Battlefield.new()
var soldier: PlayerSoldier
var camera: PlayerCamera
var controls := BattleControls.new()
var tanks: Array[Tank] = []
## The tank the player sits in, or null.
var tank: Tank
var yard: Yard
var helpers: Array[Helper] = []
var _near: Tank
## What the soldier can do here with his hands (see Yard.what).
var _offer := {}
## The button for work was used up and has to be let go first.
var _spent := false
var planner: Planner
## The view to return to after drawing, which is done from above.
var _view_before := -1
var _kind_drawn := ""
var _aim := Vector3.ZERO
## Seconds for which he still aims after the finger has left the ground, so that the same thumb can go and shoot.
var _aim_left := 0.0
var _lead := Vector2.ZERO
var _facing := Vector3.FORWARD
var _boarding := false
var _noise := FastNoiseLite.new()
var _sun: DirectionalLight3D
var _hidden: VoxelBuilding
var _doors_in := 0.0
var _options: Screen

@onready var _hint: Label = %Hint
@onready var _prompt: Label = %Prompt
@onready var _frames: Label = %Frames
@onready var _pause: Control = %Pause
@onready var _content: SafeArea = %SafeArea


func _ready() -> void:
	_noise.seed = 11
	_noise.frequency = 0.035
	# the screen itself runs during a pause (Escape must work), the world does not
	field.process_mode = PROCESS_MODE_PAUSABLE
	add_child(field)
	move_child(field, 0)
	field.setup(CHUNKS, _height, _kind)
	_dig_trench()
	_sun = field.add_light()
	_add_world()
	soldier = PlayerSoldier.new(field)
	field.add_child(soldier)
	soldier.position = _on_ground(START)
	yard = Yard.new(field)
	field.add_child(yard)
	yard.place(_on_ground(WOOD), _on_ground(BAGS), _on_ground(SAND))
	# new trenches can join the one that is already here
	for run: Array in [[-9.0, -7.5], [-7.5, -5.0], [-5.0, -2.5], [-2.5, 0.0], [0.0, 2.5], [2.5, 4.5]]:
		var z := _trench((run[0] + run[1]) * 0.5)
		yard.lines.append({"kind": "trench", "a": Vector3(run[0], 0, z), "b": Vector3(run[1], 0, z), "front": Vector3.FORWARD,
			"built": true})
	planner = Planner.new(yard)
	field.add_child(planner)
	yard.give("wood", 4)
	yard.give("bags", 6)
	var ways := PathMap.new(field)
	for one: Array in [["HELPER_ZENEK", "engineer", WOOD + Vector3(1.5, 0, -2.5)], ["HELPER_MIETEK", "carrier", BAGS + Vector3(0.6, 0, -2.5)]]:
		var man := PlayerSoldier.new(field, one[1])
		field.add_child(man)
		man.position = _on_ground(one[2])
		helpers.append(Helper.new(one[0], man, yard, ways, soldier))
	for helper in helpers:
		helper.mates = helpers
	camera = PlayerCamera.new(field)
	add_child(camera)
	camera.current = true
	add_child(controls)
	move_child(controls, _content.get_index())
	controls.pressed.connect(_on_pressed)
	controls.drawn.connect(_on_drawn)
	%Resume.pressed.connect(_set_paused.bind(false))
	%Again.pressed.connect(_leave_for.bind(Game.RANGE))
	%Options.pressed.connect(_open_options)
	%Menu.pressed.connect(_leave_for.bind(Game.MAIN_MENU))
	Game.quality_changed.connect(_apply_quality)
	_apply_quality()
	Sounds.flat(field, "amb_meadow", -12.0, true)
	_aim = soldier.position + Vector3(0, 1.2, -6)
	_process(0.0)


# --- the place ---

func _height(x: float, z: float) -> float:
	var h := _noise.get_noise_2d(x, z) * 1.3 + 0.35
	var edge := maxf(absf(x), absf(z))
	h += smoothstep(26.0, 36.0, edge) * 1.6
	for flat: Array in [[HOUSE, 7.5], [BARN, 8.5], [SHED, 5.5], [CAMP, 6.0], [START, 5.0], [BAGS, 7.0], [TANKS["medium_tank"], 5.0], [TANKS["heavy_tank"], 5.0]]:
		var far := Vector2(x - flat[0].x, z - flat[0].z).length()
		h = lerpf(0.0, h, smoothstep(float(flat[1]), float(flat[1]) + 5.0, far))
	h += 0.5 * smoothstep(1.9, 0.6, Vector2(x - SAND.x, z - SAND.z).length())
	return h


## A stretch of trench to start with, its soil thrown forward.
func _dig_trench() -> void:
	for i in 54:
		var x := -8.9 + i * 0.25
		for k in 9:
			var off := -1.25 + k * 0.25 - 0.1
			if absf(off) < 0.6:
				field.terrain.shift(x, _trench(x) + off, -4)
			elif off < -0.6:
				field.terrain.shift(x, _trench(x) + off, 2)


static func _trench(x: float) -> float:
	return 3.0 + (0.75 if fposmod(x, 5.0) < 2.5 else 0.0)


func _kind(x: float, z: float) -> int:
	if x > -10.0 and x < 5.5 and absf(z - _trench(x) + 0.3) < 1.3:
		return Terrain.SOIL
	if Vector2(x - SAND.x, z - SAND.z).length() < 2.1 + _noise.get_noise_2d(x * 9.0, z * 9.0) * 0.6:
		return Terrain.ROAD
	var road := 9.5 + _noise.get_noise_1d(x * 3.0) * 4.0
	return Terrain.ROAD if absf(z - road) < 1.5 else Terrain.GRASS


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)


func _apply_quality() -> void:
	_sun.shadow_enabled = Game.shadows()


func _prop(model: String, at: Vector3, yaw: float, half: Vector3, kind := "prop") -> void:
	field.add_solid(kind, SoldierRig.load_model(model, field), _on_ground(at), yaw, half)


func _add_world() -> void:
	field.add_building("house", HOUSE, PI)
	field.add_building("barn", BARN, PI)
	field.add_building("shed", SHED, PI / 2)
	field.add_building("outhouse", HOUSE + Vector3(8.5, 0, 1.0), PI)
	for kind: String in TANKS:
		var one := Tank.new(field, kind)
		one.place(_on_ground(TANKS[kind]), 0.0)
		tanks.append(one)
	var board := _target_mesh()
	for at in TARGETS:
		var node := MeshInstance3D.new()
		node.mesh = board
		field.add_solid("target", node, _on_ground(at), _noise.get_noise_2d(at.x * 9.0, at.z) * 0.8, Vector3(0.36, 0.85, 0.07))
	_prop("big_tent", CAMP, 0.3, Vector3(3.3, 1.5, 2.6))
	_prop("truck", CAMP + Vector3(-9, 0, -3), 1.2, Vector3(1.15, 1.2, 2.9))
	_prop("field_kitchen", CAMP + Vector3(6.2, 0, -1.5), 2.6, Vector3(0.75, 0.9, 0.9))
	for i in 4:
		_prop("ammo_crate", CAMP + Vector3(4.6 + 0.95 * (i % 2), 0, 1.4 + 0.6 * (i / 2)), 0.08 * i, Vector3(0.4, 0.17, 0.2))
	for i in 3:
		_prop("sandbags_straight", Vector3(-7.5 + i * 2.05, 0, -2.5), 0.0, Vector3(1.0, 0.5, 0.23))
	for i in 3:
		_prop("barbed_wire", Vector3(5.6 + i * 2.0, 0, 0.5), 0.0, Vector3(1.0, 0.5, 0.35), "wire")
	_prop("hedgehog", Vector3(6.5, 0, -3.5), 0.5, Vector3(0.6, 0.6, 0.6))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var kinds := ["tree_spruce", "tree_oak", "tree_birch"]
	for i in 44:
		var angle := TAU * i / 44.0 + rng.randf_range(-0.05, 0.05)
		var far := rng.randf_range(27.0, 33.5)
		var at := Vector3(cos(angle), 0, sin(angle)) * far
		if i % 9 == 0:
			at *= 0.72
		if at.distance_to(CAMP) < 9.0 or at.distance_to(BAGS) < 7.0 or at.distance_to(BARN) < 10.0 or at.distance_to(SHED) < 8.0 or at.distance_to(HOUSE) < 10.0:
			continue
		var tree := SoldierRig.load_model(kinds[rng.randi() % 3], field)
		field.add_solid("tree", tree, _on_ground(at) - Vector3(0, 0.1, 0), rng.randf() * TAU, Vector3(0.22, 1.6, 0.22))
		tree.scale = Vector3.ONE * rng.randf_range(0.65, 0.95)
	_add_far_ground()


## Meadow behind the edge of the field, up to the horizon.
func _add_far_ground() -> void:
	var reach := field.terrain.reach()
	for side: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var plane := PlaneMesh.new()
		plane.size = Vector2(120, 2.0 * reach + 240) if side.x != 0.0 else Vector2(2.0 * reach, 120)
		var look := StandardMaterial3D.new()
		look.albedo_color = Color("6c7b40")
		look.roughness = 1.0
		plane.material = look
		var node := MeshInstance3D.new()
		node.mesh = plane
		node.position = Vector3(side.x * (reach + 60), 1.3, side.y * (reach + 60))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		field.add_child(node)


## A wooden fellow with a painted ring on his chest.
static func _target_mesh() -> ArrayMesh:
	var s := LowPoly.new()
	var wood := Color("b08a57")
	for x: float in [-0.14, 0.14]:
		s.box(Vector3(x, 0.3, 0.03), Vector3(0.07, 0.6, 0.05), wood.darkened(0.3))
	s.box(Vector3(0, 0.88, 0), Vector3(0.62, 0.72, 0.06), wood, Basis.IDENTITY, 0.94)
	s.box(Vector3(0, 1.43, 0), Vector3(0.30, 0.34, 0.06), wood.lightened(0.05))
	s.box(Vector3(0, 1.60, 0), Vector3(0.42, 0.13, 0.08), Color("5b6a78"), Basis.IDENTITY, 0.7)
	var flat := Basis(Vector3.RIGHT, PI / 2)
	for ring: Array in [[0.23, Color("efe6cc")], [0.16, Color("b8402e")], [0.08, Color("efe6cc")]]:
		s.prism(Vector3(0, 0.92, 0.031 + 0.004 * (0.23 - ring[0]) * 20.0), ring[0], ring[0], 0.006, 12, ring[1], flat)
		s.prism(Vector3(0, 0.92, -0.037 - 0.004 * (0.23 - ring[0]) * 20.0), ring[0], ring[0], 0.006, 12, ring[1], flat)
	return s.commit()


# --- the game ---

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	delta = minf(delta, 0.05)
	_take_aim(delta)
	if tank:
		_drive(delta)
	elif not _boarding:
		_walk(delta)
	for helper in helpers:
		helper.step(delta)
	var at := tank.position if tank else soldier.position
	var eyes := tank.hatch() + Vector3(0, 0.62, 0) if tank else soldier.to_global(Vector3(0, 1.53, -0.10))
	camera.follow(delta, at, eyes, tank != null, 1.35 if controls.mode == "draw" else 1.0, _lead)
	_show_head(camera.view != PlayerCamera.EYES)
	_near = null
	if tank == null and not _boarding:
		for one in tanks:
			if one.position.distance_to(soldier.position) < BOARD_FROM:
				_near = one
		if _near == null:
			_offer = yard.what(soldier.position, soldier.cargo)
	if _near or tank or _boarding:
		_offer = {}
	_doors_in -= delta
	if _doors_in <= 0.0:
		_doors_in = 0.25
		_open_doors()
	_hide_roof()
	_refresh_hud()


## The point the player means, found before anybody moves.
func _take_aim(delta: float) -> void:
	var above := camera.view == PlayerCamera.TOP
	controls.from_above = above
	camera.look(controls.take_look())
	var ignore: Node3D = tank
	var from := tank.position if tank else soldier.position
	if not controls.trigger:
		_aim_left -= delta
	if not above or controls.mode != "play":
		_aim_left = 0.0
	if not above:
		_aim = camera.point_under(get_viewport().get_visible_rect().size * 0.5, ignore)
	elif controls.aim_at != Vector2.INF:
		_aim = camera.point_under(controls.aim_at, ignore)
		if controls.mode == "play":
			_aim_left = AIM_KEPT
			_lead = (controls.aim_at / controls.size - Vector2(0.5, 0.5)) * 2.0
	if _aim_left > 0.0:
		var to := _aim - from
		if Vector2(to.x, to.z).length() > 0.3:
			_facing = Vector3(to.x, 0, to.z).normalized()
	else:
		_lead = Vector2.ZERO
	if above and _aim_left <= 0.0 and controls.aim_at == Vector2.INF:
		_aim = from + _facing * 9.0 + Vector3.UP * 1.2


func _walk(delta: float) -> void:
	var by := controls.move
	var way := Vector3(by.x, 0, -by.y)
	if camera.view != PlayerCamera.TOP:
		way = way.rotated(Vector3.UP, camera.yaw)
	if way.length() > 0.2 and controls.aim_at == Vector2.INF and _aim_left <= 0.0:
		_facing = way.normalized()
	_spent = _spent and controls.using
	if controls.using and not _spent and not _offer.is_empty() and way.length() < 0.2:
		_spent = yard.act(soldier, _offer, delta)
		return
	soldier.always_aims = camera.view != PlayerCamera.TOP or _aim_left > 0.0 and soldier.tool == "rifle" and soldier.cargo == ""
	soldier.step(delta, way, _aim, controls.trigger)


func _drive(delta: float) -> void:
	var throttle := controls.move.y
	var steer := controls.move.x
	if controls.touch and camera.view == PlayerCamera.TOP and controls.move != Vector2.ZERO:
		# the tank turns to where the thumb points; a point behind it means reverse
		var way := Vector3(controls.move.x, 0, -controls.move.y)
		var off := (-tank.basis.z).signed_angle_to(way, Vector3.UP)
		var back := absf(off) > 2.2
		if back:
			off = wrapf(off + PI, -PI, PI)
		steer = clampf(-off * 2.0, -1.0, 1.0)
		throttle = way.length() * (-1.0 if back else 1.0) * clampf(1.4 - absf(off), 0.0, 1.0)
	elif absf(throttle) < 0.25 and controls.touch:
		throttle = 0.0
	if _aim_left <= 0.0:
		_facing = -tank.basis.z
	tank.step(delta, throttle, steer, _aim, controls.trigger)


func _on_pressed(what: String) -> void:
	match what:
		"use":
			if tank:
				_climb_out()
			elif _near and not _boarding:
				_spent = true
				_set_mode("play")
				soldier_drops()
				_climb_in(_near)
		"view":
			camera.view = (camera.view + 1) % 3
			if camera.view == PlayerCamera.BEHIND:
				var to := _aim - (tank.position if tank else soldier.position)
				camera.yaw = atan2(-to.x, -to.z)
				camera.pitch = -0.12
		"build":
			if tank == null and not _boarding:
				_set_mode("choose")
		"cancel":
			if controls.mode == "draw" and not planner.ghosts.is_empty():
				planner.close()  # first the ghosts, then the drawing itself
				planner.open(_kind_drawn)
			else:
				_set_mode("choose" if controls.mode == "draw" else "play")
		"sandbags", "wire", "trench":
			if controls.mode != "play":
				_set_mode("draw", what)
		"turn":
			planner.turn_round()
		"undo":
			planner.undo()
		"accept":
			if planner.accept() > 0:
				Sounds.at(field, "hammer", soldier.position, -8.0)
				Sounds.at(field, "voice_yes", helpers[0].body.position, -6.0)
		"remove":
			var old := _plan_near()
			if old and controls.mode == "choose":
				yard.remove_line(old)
		"order_0", "order_1":
			var helper := helpers[int(what.right(1))]
			helper.next_order()
			Sounds.at(field, "voice_yes", helper.body.position, -4.0)
		"tool", "rifle", "shovel":
			if tank == null:
				var next := what
				if what == "tool":
					next = "rifle" if soldier.tool == "shovel" else "shovel"
				soldier.tool = next
		"closer", "farther":
			camera.zoom = clampf(camera.zoom * (0.9 if what == "closer" else 1.1), 0.6, 1.9)
		"menu":
			_set_paused(true)


# --- plans of fortifications ---

func _set_mode(mode: String, kind := "") -> void:
	controls.mode = mode
	_kind_drawn = kind
	if mode == "draw":
		planner.planner_at = soldier.position
		planner.open(kind)
		if _view_before < 0:
			_view_before = camera.view
		camera.view = PlayerCamera.TOP
	else:
		planner.close()
		if _view_before >= 0:
			camera.view = _view_before
			_view_before = -1


func _on_drawn(phase: String, place: Vector2) -> void:
	planner.planner_at = soldier.position
	var at := _ground_under(place)
	match phase:
		"down":
			var beside := _ground_under(place + Vector2(Planner.GRIP, 0))
			planner.down(at, at.distance_to(beside) if beside != Vector3.INF and at != Vector3.INF else 1.0)
		"move":
			planner.move(at)
		"up":
			planner.move(at)
			planner.up()


func _ground_under(place: Vector2) -> Vector3:
	var from := camera.project_ray_origin(place)
	return field.terrain.raycast(from, from + camera.project_ray_normal(place) * 130.0)


func _plan_near() -> Yard.Plan:
	for plan in yard.plans:
		if plan.far(soldier.position) < 2.5:
			return plan
	return null


## Nobody climbs into a tank with a log.
func soldier_drops() -> void:
	if soldier.cargo != "":
		yard.act(soldier, yard.offer("drop", null), 0.0)


## Up the side of the tank, over the edge of the hatch and in.
func _climb_in(into: Tank) -> void:
	_boarding = true
	Sounds.at(field, "steps_grass", soldier.position, -12.0)
	var start := soldier.position
	var top := into.hatch() + Vector3(0, -0.1, 0)
	var side := Vector3(lerpf(start.x, top.x, 0.45), start.y + 1.4, lerpf(start.z, top.z, 0.45))
	var way := top - start
	soldier.rotation.y = atan2(-way.x, -way.z)
	var climb := func(k: float) -> void:
		soldier.position = start.lerp(side, minf(k, 1.0)) if k < 1.0 else side.lerp(top, k - 1.0)
		soldier.rig.pose_work(0.35, 0.0, Vector3(-0.25, 1.35 + 0.15 * sin(k * 9.0), -0.4), Vector3(0.25, 1.35 - 0.15 * sin(k * 9.0), -0.4))
	var tween := soldier.create_tween()
	tween.tween_method(climb, 0.0, 2.0, 0.9)
	tween.tween_callback(_sit_down.bind(into))


func _sit_down(into: Tank) -> void:
	_boarding = false
	tank = into
	soldier.remove_child(soldier.rig)
	soldier.hide()
	tank.board(soldier.rig)
	Sounds.at(field, "crate_drop", tank.position, -4.0)
	Sounds.at(field, "voice_yes", tank.position, -6.0)


func _climb_out() -> void:
	var rig := tank.leave()
	var left := tank
	tank = null
	soldier.add_child(rig)
	soldier.show()
	# the first free place around
	var half := left.solid.half
	for side: Vector3 in [Vector3(-half.x - 0.7, 0, 0), Vector3(half.x + 0.7, 0, 0), Vector3(0, 0, half.z + 0.8), Vector3(0, 0, -half.z - 0.8)]:
		var at := left.solid.at + side.rotated(Vector3.UP, left.solid.yaw)
		var free := field.push_out(at, PlayerSoldier.RADIUS)
		at.y = field.terrain.height_at(at.x, at.z)
		soldier.position = at
		if free.distance_to(Vector3(at.x, free.y, at.z)) < 0.05 and not field.blocked(at.x, at.z, at.y):
			break
	Sounds.at(field, "crate_drop", soldier.position, -6.0)


## In the view from the eyes one does not look at the inside of one's own head.
func _show_head(on: bool) -> void:
	var bones := soldier.rig.skeleton
	bones.set_bone_pose_scale(bones.find_bone("head"), Vector3.ONE if on else Vector3.ONE * 0.01)


func _open_doors() -> void:
	var people: Array[Vector3] = []
	for helper in helpers:
		people.append(helper.body.position)
	if tank == null:
		people.append(soldier.position)
	for building in field.buildings:
		for i in building.door_count():
			var door := building.door_place(i)
			var open := people.any(func(one: Vector3) -> bool: return door.distance_to(one) < 2.0)
			if building.has_meta("door%d" % i) != open:
				if open:
					building.set_meta("door%d" % i, true)
				else:
					building.remove_meta("door%d" % i)
				building.set_door_open(i, open)


## From above one sees the soldier also under a roof.
func _hide_roof() -> void:
	var over: VoxelBuilding = null
	if camera.view == PlayerCamera.TOP and tank == null:
		over = field.roof_over(soldier.position)
	if over != _hidden:
		if _hidden:
			_hidden.roof_visible = true
		if over:
			over.roof_visible = false
		_hidden = over


func _refresh_hud() -> void:
	controls.insets = _content.insets
	controls.can_use = tank != null or _near != null or not _offer.is_empty()
	controls.use_text = "TOUCH_LEAVE" if tank else str(_offer.get("text", "TOUCH_ENTER"))
	controls.has_ghosts = not planner.ghosts.is_empty()
	controls.can_turn = planner.chosen != null and planner.chosen.kind == "trench"
	controls.can_remove = controls.mode == "choose" and _plan_near() != null
	controls.has_tools = tank == null
	controls.tool_text = "TOUCH_RIFLE" if soldier.tool == "shovel" else "TOUCH_SHOVEL"
	controls.ready_share = tank.ready_share() if tank else soldier.ready_share()
	controls.gun_sight = Vector2.INF
	if camera.view != PlayerCamera.TOP:
		controls.sight = controls.size * 0.5
	elif controls.aim_at != Vector2.INF:
		controls.sight = controls.aim_at
	elif _aim_left > 0.0:
		controls.sight = camera.unproject_position(_aim)
	else:
		controls.sight = Vector2.INF
	if tank:
		var barrel := tank.rig.barrel_transform()
		var far := barrel.origin.distance_to(_aim)
		var spot := barrel.origin - barrel.basis.z.normalized() * far
		if not camera.is_position_behind(spot):
			controls.gun_sight = camera.unproject_position(spot)
	_show_line_of_fire()
	_prompt.visible = (_near != null or not _offer.is_empty()) and not controls.touch and controls.mode == "play"
	_prompt.text = tr("PROMPT_HOLD" if _offer.get("hold", false) else "PROMPT_USE") % tr(controls.use_text)
	_hint.visible = not controls.touch or controls.mode == "draw" and not controls.has_ghosts
	var hint := "HINT_TANK" if tank else ("HINT_SHOVEL" if soldier.tool == "shovel" else "HINT_RIFLE")
	if controls.mode != "play":
		hint = "HINT_CHOOSE" if controls.mode == "choose" else ("HINT_GHOST" if controls.has_ghosts else "HINT_DRAW")
	_hint.text = tr(hint) + ("\n" + tr("HINT_REMOVE") if controls.can_remove else "")
	var words := PackedStringArray()
	for helper in helpers:
		words.append("%s (%s): %s" % [tr(helper.name), tr("ORDER_" + helper.order.to_upper()), tr(helper.mood)])
	%Helper.text = "\n".join(words)
	_frames.text = tr("FRAMES") % Engine.get_frames_per_second()


## From above one sees where the bullet goes: the line ends at the first thing in its way.
func _show_line_of_fire() -> void:
	controls.line_from = Vector2.INF
	if camera.view != PlayerCamera.TOP or controls.mode != "play" or _boarding:
		return
	var from: Vector3
	var way: Vector3
	if tank:
		var barrel := tank.rig.barrel_transform()
		from = barrel.origin
		way = -barrel.basis.z.normalized() * from.distance_to(_aim)
	elif soldier.tool == "rifle" and soldier.cargo == "" and (_aim_left > 0.0 or controls.trigger):
		from = soldier.muzzle()
		way = _aim - from
	else:
		return
	# a little farther than the aim, which lies just on the surface
	var hit := field.cast(from, from + way + way.normalized() * 0.3, tank)
	controls.line_from = camera.unproject_position(from)
	controls.line_to = camera.unproject_position(hit.get("position", from + way))


# --- the pause ---

func go_back() -> void:
	if controls.mode != "play" and not get_tree().paused:
		_on_pressed("cancel")
		return
	if is_instance_valid(_options) and not _options.is_queued_for_deletion():
		return  # the options close themselves
	_set_paused(not get_tree().paused)


func _set_paused(on: bool) -> void:
	controls.release()
	get_tree().paused = on
	_pause.visible = on
	controls.visible = not on
	if on:
		%Resume.grab_focus()


func _open_options() -> void:
	_options = load(Game.OPTIONS).instantiate()
	_options.closed.connect(func() -> void:
		_pause.show()
		%Options.grab_focus())
	_pause.hide()
	add_child(_options)


func _leave_for(scene: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(scene)
