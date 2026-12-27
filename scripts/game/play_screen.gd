class_name PlayScreen
extends Screen
## What all playable places have in common: the player's soldier, tanks to drive, the camera, the controls,
## building with foremen and their squads, and the pause. The places themselves say what is there (see "for the place").

## How long the aim stays after the finger is gone.
const AIM_KEPT := 2.0
const BOARD_FROM := 3.9
## People that come with every barracks, and how they look.
const NEWCOMERS := 4
const NEWCOMER_LOOKS: Array[String] = ["mechanic", "soldier", "carrier", "engineer"]
const NEWCOMER_NAMES := 24
## Foremen that come with the huts, one with each: name and looks.
const NEW_FOREMEN: Array[Array] = [["HELPER_WIESIEK", "machine_gunner"], ["HELPER_TADEK", "medic"], ["HELPER_ZDZICHU", "officer"],
	["HELPER_MANIEK", "cook"]]

var field := Battlefield.new()
var soldier: PlayerSoldier
var camera: PlayerCamera
var controls := BattleControls.new()
var hud := BattleHud.new()
var tanks: Array[Tank] = []
## The tank the player sits in, or null.
var tank: Tank
## The machine of the scrapyard that he drives, or null.
var machine: Machine
## Guns that the player can take over, and the one he stands at, or null.
var guns: Array[FieldGun] = []
var manned: FieldGun
var yard: Yard
## Everybody who works for the player; those without a boss are foremen.
var helpers: Array[Helper] = []
var _near: Tank
var _near_machine: Machine
var _near_gun: FieldGun
## What the soldier can do here with his hands (see Yard.what).
var _offer := {}
## The button for work was used up and has to be let go first.
var _spent := false
var _triggered := false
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
var _noise := make_noise()
var _sun: DirectionalLight3D
var _hidden: VoxelBuilding
var _doors_in := 0.0
var _ways: PathMap
## The bunker that comes down if the player asks for it once more before this time.
var _doomed: VoxelBuilding
var _doomed_until := 0.0
var _lorry: Lorry
## Barracks and huts whose people are still on their way.
var _awaited: Array[VoxelBuilding] = []
var _options: Screen
var lookout: Lookout

@onready var _hint: Label = %Hint
@onready var _prompt: Label = %Prompt
@onready var _frames: Label = %Frames
@onready var _pause: Control = %Pause
@onready var _content: SafeArea = %SafeArea


func _ready() -> void:
	# the screen itself runs during a pause (Escape must work), the world does not
	field.process_mode = PROCESS_MODE_PAUSABLE
	add_child(field)
	move_child(field, 0)
	field.setup(_chunks(), _height, _kind, _baked())
	_prepare_ground()
	_sun = field.add_light()
	_add_world()
	soldier = PlayerSoldier.new(field)
	field.add_child(soldier)
	soldier.position = _on_ground(_place("start"))
	yard = Yard.new(field)
	field.add_child(yard)
	yard.place(_on_ground(_place("scrap")), _on_ground(_place("fuel")), _on_ground(_place("pump")),
		_on_ground(_place("junk")))
	yard.guns = guns
	yard.tanks = tanks
	planner = Planner.new(yard)
	field.add_child(planner)
	planner.gun_wanted.connect(_on_gun_wanted)
	_fill_yard()
	yard.raised.connect(_on_raised)
	yard.assembled.connect(_on_assembled)
	yard.made.connect(_on_made)
	VoxelBuilding.warm_up(Yard.HOUSES)
	_ways = PathMap.new(field)
	yard.ways = _ways
	for one: Array in [["HELPER_ZENEK", "engineer", _place("scrap") + Vector3(1.5, 0, -2.5)], ["HELPER_MIETEK", "carrier", _place("fuel") + Vector3(0.6, 0, -2.5)]]:
		var man := PlayerSoldier.new(field, one[1])
		field.add_child(man)
		man.position = _on_ground(one[2])
		helpers.append(Helper.new(one[0], man, yard, _ways, soldier))
		helpers[-1].face = one[1]
	for helper in helpers:
		helper.mates = helpers
		helper._label.modulate = helper.color()
	camera = PlayerCamera.new(field)
	add_child(camera)
	camera.current = true
	add_child(controls)
	move_child(controls, _content.get_index())
	add_child(hud)
	move_child(hud, controls.get_index() + 1)
	controls.hud = hud
	hud.pressed.connect(_on_pressed)
	lookout = Lookout.new(self)
	hud.map_touched.connect(lookout.put_flag)
	for map: MapView in [hud.small_map, hud.large_map]:
		map.paper = _paper()
		map.reach = field.terrain.reach()
	controls.pressed.connect(_on_pressed)
	controls.drawn.connect(_on_drawn)
	%Resume.pressed.connect(_set_paused.bind(false))
	%Again.pressed.connect(_leave_for.bind(scene_file_path))
	var unstick: Button = %Again.duplicate(0)
	unstick.unique_name_in_owner = false
	unstick.name = "Unstick"
	unstick.text = "PAUSE_UNSTICK"
	%Again.add_sibling(unstick)
	%Again.get_parent().move_child(unstick, %Again.get_index())
	unstick.pressed.connect(func() -> void:
		_set_paused(false)
		_unstick())
	%Options.pressed.connect(_open_options)
	%AtOnce.set_pressed_no_signal(Game.build_at_once)
	%AtOnce.toggled.connect(func(on: bool) -> void: Game.build_at_once = on)
	%Menu.pressed.connect(_leave_for.bind(Game.MAIN_MENU))
	Game.quality_changed.connect(_apply_quality)
	_apply_quality()
	Sounds.flat(field, _ambience(), -12.0, true)
	_aim = soldier.position + Vector3(0, 1.2, -6)
	_process(0.0)


# --- for the place ---

## Size of the field in chunks of the terrain.
static func make_noise() -> FastNoiseLite:
	var out := FastNoiseLite.new()
	out.seed = 11
	out.frequency = 0.035
	return out


## The ground as it was worked out beforehand, if it was.
func _baked() -> BakedGround:
	return null


func _chunks() -> int:
	return 9


## What one hears all the time.
func _ambience() -> String:
	return "amb_meadow"


func _height(_x: float, _z: float) -> float:
	return 0.0


func _kind(_x: float, _z: float) -> int:
	return Terrain.GRASS


## Where the soldier starts and where the yard is: "start", "scrap" and "fuel" (the piles), "pump" or "junk".
func _place(_what: String) -> Vector3:
	return Vector3.ZERO


## The paper map of the place (tools/maps), or null.
func _paper() -> Texture2D:
	return null


## Enemies who are here, and their tanks.
func foes() -> Array[Node3D]:
	return []


## What has a sign on the map: {"at", "icon", "name": key}.
func landmarks() -> Array[Dictionary]:
	return []


## Digging that was done before the game.
func _prepare_ground() -> void:
	pass


func _add_world() -> void:
	pass


## What is in the piles, and lines that are already there.
func _fill_yard() -> void:
	pass


func _step_helper(helper: Helper, delta: float) -> void:
	helper.step(delta)


## Where the truck with new people comes from and where it stops; without a road they come out of their barracks.
func _lorry_way() -> PackedVector3Array:
	return PackedVector3Array()


## A new helper is on the field.
func _joined(_helper: Helper) -> void:
	pass


## Something worth telling the player about the base.
func _tell(_key: String) -> void:
	pass


## One frame of whatever goes on here.
func _tick(_delta: float) -> void:
	pass


# --- helping the place ---

## Where the player is, also in a vehicle, and which way he looks.
func whereabouts() -> Vector3:
	return tank.position if tank else machine.position if machine else soldier.position


func heading() -> Vector3:
	return _facing if camera.view == PlayerCamera.TOP else -camera.basis.z

func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)


func _apply_quality() -> void:
	_sun.shadow_enabled = Game.shadows()


func _prop(model: String, at: Vector3, yaw: float, half: Vector3, kind := "prop") -> void:
	field.add_solid(kind, SoldierRig.load_model(model, field), _on_ground(at), yaw, half)


# --- the game ---

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	delta = minf(delta, 0.05)
	field.now += delta
	_take_aim(delta)
	if manned and (soldier.down or manned.crew[0] != soldier):
		_leave_gun()
	if tank:
		_drive(delta)
	elif machine:
		_work_machine(delta)
	elif manned:
		manned.aim_by_hand = _aim
		manned.trigger = controls.trigger
	elif not _boarding and not soldier.down:
		_walk(delta)
	for helper in helpers:
		_step_helper(helper, delta)
	if yard.big:
		yard.big.step(delta, helpers, machine)
	if yard.plant:
		yard.plant.step(delta)
	if Game.build_at_once:
		var people := field.people.duplicate()
		people.append(soldier)
		for helper in helpers:
			people.append(helper.body)
		yard.conjure(people)
	_bring_people(delta)
	_tick(delta)
	lookout.step(delta)
	var at := tank.position if tank else soldier.position
	var eyes := tank.hatch() + Vector3(0, 0.62, 0) if tank else soldier.to_global(Vector3(0, 1.53, -0.10))
	if manned:
		# from above one sees more of what lies ahead; the eyes look over the shield
		at = manned.position - manned.basis.z * (5.5 if camera.view == PlayerCamera.TOP else 0.0)
		eyes = manned.to_global(Vector3(-0.3, 1.75, 0.35))
	if tank:
		soldier.position = tank.position
	if machine:
		soldier.position = machine.position
		at = machine.position
		eyes = machine.eyes()
		if machine is Crane:
			at = at.lerp((machine as Crane).under(), 0.6)
	camera.follow(delta, at, eyes, tank != null or manned != null or machine != null, 1.35 if controls.mode == "draw" else 1.0, _lead)
	_show_head(camera.view != PlayerCamera.EYES)
	_near = null
	_near_gun = null
	_near_machine = null
	if is_free() and not _boarding and not soldier.down:
		for one in tanks:
			if not one.wrecked and one.leaving <= 0.0 and one.position.distance_to(soldier.position) < BOARD_FROM + (0.5 if one.kind == "heavy_tank" else 0.0):
				_near = one
		if yard.big:
			for one in yard.big.machines:
				if one.door().distance_to(soldier.position) < 2.2:
					_near_machine = one
		for gun in guns:
			if not gun.rolling and gun.wants_crew() and soldier.cargo == "" and gun.spot(0).distance_to(soldier.position) < 1.9:
				_near_gun = gun
		if _near and _near.enlisted and (soldier.cargo == "fuel" and _near.wants_fuel() or soldier.cargo == "scrap" and _near in yard.broken()):
			_near = null  # with these hands there is something better to do
		if _near == null and _near_gun == null:
			_offer = yard.what(soldier.position, soldier.cargo, soldier)
			if _near_machine and _offer.get("do", "") != "load":
				_offer = {}
			else:
				_near_machine = null
	if _near or _near_gun or not is_free() or _boarding or soldier.down:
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
	var ignore: Node3D = tank if tank else machine if machine else manned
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
		_aim = from + _facing * (24.0 if manned else 9.0) + Vector3.UP * 1.2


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


## The stick for something with an engine: how much to the right and how much forward. With [param wheels] it has to
## roll to turn, and turns the other way round in reverse.
func _steering(ahead: Vector3, wheels := false) -> Vector2:
	var throttle := controls.move.y
	var steer := controls.move.x
	if controls.touch and camera.view == PlayerCamera.TOP and controls.move != Vector2.ZERO:
		# it turns to where the thumb points; a point behind it means reverse
		var way := Vector3(controls.move.x, 0, -controls.move.y)
		var off := ahead.signed_angle_to(way, Vector3.UP)
		var back := absf(off) > 2.2
		if back:
			off = wrapf(off + PI, -PI, PI)
		steer = clampf(-off * 2.0, -1.0, 1.0) * (-1.0 if back and wheels else 1.0)
		throttle = way.length() * (-1.0 if back else 1.0) * clampf(1.4 - absf(off), 0.45 if wheels else 0.0, 1.0)
	elif absf(throttle) < 0.25 and controls.touch:
		throttle = 0.0
	return Vector2(steer, throttle)


## Behind the wheel of a truck, or at the levers of the crane: there the stick moves the grab.
func _work_machine(delta: float) -> void:
	var tapped := controls.trigger and not _triggered
	_triggered = controls.trigger
	_facing = machine.ahead()
	if machine is Crane and yard.big.is_in_place(machine):
		var crane := machine as Crane
		var by := Vector3(controls.move.x, 0, -controls.move.y)
		if camera.view != PlayerCamera.TOP:
			by = by.rotated(Vector3.UP, camera.yaw)
		var out := Vector3.FORWARD.rotated(Vector3.UP, crane.yaw + crane.slew)
		var side := by.dot(out.rotated(Vector3.UP, -PI / 2))
		yard.big.operate(delta, crane, Vector2(clampf(side * 3.4 / crane.radius / Crane.SLEW, -1.0, 1.0), by.dot(out)), tapped)
		return
	var stick := _steering(machine.ahead(), machine.is_on_wheels())
	var before := machine.yaw
	machine.drive(delta, stick.y, stick.x)
	if camera.view != PlayerCamera.TOP:
		camera.yaw += angle_difference(before, machine.yaw)
	if machine is Crane:
		yard.big.put_in_place(machine)


## The next thing in the hands of the player: one gun after another, then the shovel.
func _next_tool() -> String:
	if soldier.tool == "shovel":
		return soldier.kit[0]
	var place := soldier.kit.find(soldier.gun)
	return soldier.kit[place + 1] if place + 1 < soldier.kit.size() else "shovel"


## Neither in a vehicle nor at a gun.
func is_free() -> bool:
	return tank == null and manned == null and machine == null


func _drive(delta: float) -> void:
	var stick := _steering(-tank.basis.z)
	if _aim_left <= 0.0:
		_facing = -tank.basis.z
	tank.step(delta, stick.y, stick.x, _aim, controls.trigger)


func _on_pressed(what: String) -> void:
	if ":" in what:
		_on_squad_pressed(what.split(":"))
		return
	if controls.mode == "map" and what != "map" and what != "cancel" and what != "menu" and what != "view":
		return  # both hands hold the map
	match what:
		"use":
			if tank or machine:
				_climb_out()
			elif _near and not _boarding:
				_spent = true
				_set_mode("play")
				soldier_drops()
				if _near.driver:
					_near.driver.leave_machine()
				_near.left_alone = 0.0
				_climb_in(_near)
			elif manned:
				_leave_gun()
			elif _near_gun:
				_spent = true
				_man_gun(_near_gun)
			elif _near_machine and not _boarding:
				_spent = true
				_set_mode("play")
				soldier_drops()
				if _near_machine.driver:
					_near_machine.driver.leave_machine()
				_near_machine.left_alone = 0.0
				_climb_in(_near_machine)
		"view":
			camera.view = (camera.view + 1) % 3
			if camera.view == PlayerCamera.BEHIND:
				var to := _aim - (tank.position if tank else soldier.position)
				if manned:
					to = -manned.basis.z
				camera.yaw = atan2(-to.x, -to.z)
				camera.pitch = -0.12
		"map":
			if hud.large_map.paper and controls.mode != "map":
				_set_mode("map")
		"build":
			if is_free() and not _boarding:
				_set_mode("choose")
		"cancel":
			if controls.mode == "draw" and not planner.ghosts.is_empty():
				planner.close()  # first the ghosts, then the drawing itself
				planner.open(_kind_drawn)
			else:
				_set_mode("choose" if controls.mode == "draw" else "play")
		"gun":
			var next := _gun_to_move()
			if controls.mode != "play" and next:
				_set_mode("draw", "heavy_gun" if next is HeavyGun else "gun")
		"sandbags", "wire", "trench", "barracks", "storehouse", "workshop", "foreman_hut", "armoury", "factory", "bunker", "gun_bunker", "nest", "mortar", "pit_mg", "pit_mortar", "pit_gun", "pit_tank":
			if controls.mode != "play" and yard.may(what) and (not what in ["nest", "mortar", "armoury"] or yard.arms and (what == "armoury" or yard.arms.is_open())):
				_set_mode("draw", what)
		"work_truck", "bulldozer", "crane":
			if controls.mode == "choose" and what in yard.on_offer():
				_tell("MACHINE_ORDERED" if yard.order(what) else "MACHINE_NO_PLACE")
				_set_mode("play")
				Sounds.at(field, "voice_yes", helpers[0].body.position, -6.0)
		"make_ammo", "make_smg", "make_grenades", "make_launcher", "make_mg", "make_mortar":
			if controls.mode == "choose" and yard.arms and yard.arms.may(what):
				yard.arms.order(what)
				Sounds.at(field, "hammer", soldier.position, -8.0)
		"make_gun", "make_heavy_gun", "medium_tank", "heavy_tank":
			if controls.mode == "choose" and yard.plant and yard.plant.order(what):
				Sounds.at(field, "hammer", soldier.position, -8.0)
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
			elif controls.mode == "choose" and _bunker_near():
				var bunker := _bunker_near()
				if bunker == _doomed and field.now < _doomed_until:
					_doomed = null
					yard.demolish(bunker)
					_ways.forget()
					_tell("BUNKER_GONE")
				else:  # not by accident
					_doomed = bunker
					_doomed_until = field.now + 6.0
					_tell("BUNKER_SURE")
		"unstick":
			_unstick()
		"to_0", "to_1":
			_send_to(foremen()[int(what.right(1))])
		"order_0", "order_1":
			var helper := foremen()[int(what.right(1))]
			helper.next_order()
			Sounds.at(field, "voice_yes", helper.body.position, -4.0)
		"squads":  # with a key: the next card, and after the last one none
			hud.press("squad:%d" % (hud.card + 1) if hud.card + 1 < foremen().size() else "close")
		"tool", "rifle", "shovel":
			if is_free():
				var next := what
				if what == "tool":
					next = _next_tool()
				if next in PlayerSoldier.GUNS:
					soldier.take_gun(next)
				soldier.tool = "shovel" if next == "shovel" else "rifle"
		"grenade":
			if is_free() and not _boarding:
				soldier.throw_grenade(_aim)
		"closer", "farther":
			camera.zoom = clampf(camera.zoom * (0.9 if what == "closer" else 1.1), 0.6, 1.9)
		"menu":
			_set_paused(true)


# --- the squads ---

func _on_raised(house: VoxelBuilding) -> void:
	Sounds.at(field, "voice_yes", house.position, -4.0)
	_ways.forget()
	if house.kind in ["barracks", "foreman_hut"]:
		_awaited.append(house)
	_tell("RAISED_" + house.kind.to_upper())


func _on_assembled(_machine: Machine) -> void:
	_ways.forget()
	var hands := helpers.any(func(h: Helper) -> bool: return h.boss != null and h.boss.order != "follow" and h.machine == null)
	_tell("MACHINE_READY" if hands else "MACHINE_NO_DRIVER")


## A gun or a tank leaves the factory.
func _on_made(thing: Node3D) -> void:
	_ways.forget()
	if thing is Tank:
		var one: Tank = thing
		tanks.append(one)
		one.bailed.connect(_on_bailed.bind(one))
		var hands := helpers.any(func(h: Helper) -> bool: return h.boss != null and h.boss.order != "follow")
		_tell("TANK_READY" if hands else "TANK_NO_DRIVER")
	else:
		guns.append(thing)
		_tell("HEAVY_GUN_READY" if thing is HeavyGun else "GUN_READY")


## Out of a burning tank, sooty but whole.
func _on_bailed(one: Tank) -> void:
	if tank == one:
		_climb_out()
	elif one.driver:
		one.driver.leave_machine()


func _bring_people(delta: float) -> void:
	if _lorry:
		_lorry.step(delta)
	if _lorry or _awaited.is_empty():
		return
	var house := _awaited[0]
	var count := 1 if house.kind == "foreman_hut" else NEWCOMERS
	var way := _lorry_way()
	if way.is_empty():
		_awaited.pop_front()
		for i in count:
			_welcome(house.to_global(Vector3(0.7 * i - 1.0, 0, -4.2)), house)
		return
	_lorry = Lorry.new(field, _on_ground(way[0]), _on_ground(way[1]), count)
	_lorry.jumped.connect(func(at: Vector3) -> void: _welcome(at, house))
	_lorry.gone.connect(func() -> void:
		_lorry = null
		_awaited.erase(house))


func foremen() -> Array[Helper]:
	var out: Array[Helper] = []
	out.assign(helpers.filter(func(h: Helper) -> bool: return h.boss == null))
	return out


## "give", squad or "all", order; or "move", number of a helper, squad.
func _on_squad_pressed(words: PackedStringArray) -> void:
	var all := foremen()
	if words[0] == "give":
		var called := all if words[1] == "all" else all.slice(int(words[1]), int(words[1]) + 1)
		for foreman in called:
			foreman.give_order(words[2])
		Sounds.at(field, "voice_yes", called[0].body.position, -4.0)
	elif words[0] == "kit":
		helpers[int(words[1])].wish(words[2])
		Sounds.at(field, "voice_yes", helpers[int(words[1])].body.position, -6.0)
	elif words[0] == "move":
		var man := helpers[int(words[1])]
		man.join(all[int(words[2])])
		Sounds.at(field, "voice_yes", man.body.position, -4.0)


## A new man jumps down and walks to his house. From a hut comes a foreman, others join the smallest squad.
func _welcome(at: Vector3, house: VoxelBuilding) -> void:
	var all := foremen()
	var leads := house.kind == "foreman_hut"
	var number := all.size() - 2 if leads else helpers.size() - all.size()
	var look: String = NEW_FOREMEN[number % NEW_FOREMEN.size()][1] if leads else NEWCOMER_LOOKS[number % NEWCOMER_LOOKS.size()]
	var called: String = NEW_FOREMEN[number % NEW_FOREMEN.size()][0] if leads else "HELPER_NEW_%d" % (number % NEWCOMER_NAMES + 1)
	var man := PlayerSoldier.new(field, look)
	field.add_child(man)
	man.position = _on_ground(at)
	var rig := man.rig
	rig.position.y = 0.9
	rig.create_tween().tween_property(rig, "position:y", 0.0, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var one := Helper.new(called, man, yard, _ways, soldier)
	one.home = _on_ground(house.to_global(Vector3(0.0 if leads else 1.1 * (number % NEWCOMERS) - 1.6, 0, -4.6)))
	one.face = look
	one.mates = helpers
	helpers.append(one)
	if leads:
		one._label.modulate = one.color()
		_tell("FOREMAN_CAME")
	else:
		var smallest := all[0]
		for foreman in all:
			if foreman.squad().size() < smallest.squad().size():
				smallest = foreman
		one.join(smallest)
		one.order = one.boss.order
	Sounds.at(field, "steps_grass", man.position, -8.0)
	_joined(one)


## The one of the largest other squad who came last changes over.
func _send_to(foreman: Helper) -> void:
	var others: Array[Helper] = []
	for one in foremen():
		if one != foreman and one.squad().size() > others.size():
			others = one.squad()
	if others.is_empty():
		return
	others[-1].join(foreman)
	Sounds.at(field, "voice_yes", others[-1].body.position, -4.0)


# --- the gun ---

func _man_gun(gun: FieldGun) -> void:
	_set_mode("play")
	gun.take_over(soldier)
	manned = gun
	_aim_left = 0.0
	_facing = -gun.basis.z
	camera.yaw = gun.rotation.y
	camera.pitch = -0.08
	Sounds.at(field, "voice_yes", gun.position, -6.0)
	_crew_changed()


func _leave_gun() -> void:
	var gun := manned
	manned = null
	if not is_instance_valid(gun):
		return
	gun.leave()
	if not soldier.down:
		soldier.position = _on_ground(gun.door())
	_crew_changed()


## Somebody came to a gun or left it.
func _crew_changed() -> void:
	pass


## The gun that goes where the player points: one that has no place yet, or else the one nearest to him.
func _gun_to_move() -> FieldGun:
	var best: FieldGun = null
	for one in guns:
		if not one.can_move() or one == manned:
			continue
		if one is HeavyGun:
			if not one.rolling:
				return one
		elif best == null or one.position.distance_to(soldier.position) < best.position.distance_to(soldier.position):
			best = one
	return best


func _on_gun_wanted(at: Vector3, yaw: float) -> void:
	var one := _gun_to_move()
	var ok := one != null and one.roll_to(_on_ground(at), yaw, helpers[0].ways)
	if ok:
		_set_mode("play")
	_gun_ordered(ok)


## The crew knows where to push the gun, or that there is no way.
func _gun_ordered(_ok: bool) -> void:
	pass


# --- plans of fortifications ---

func _set_mode(mode: String, kind := "") -> void:
	controls.mode = mode
	_kind_drawn = kind
	if mode != "play":
		hud.close_card()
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


func _bunker_near() -> VoxelBuilding:
	for house in yard.houses:
		if house.kind in Yard.SLITS and Machine.flat_far(house.position, soldier.position) < Vector3(Yard.PLANS[house.kind]["half"]).z + 2.5:
			return house
	return null


# --- for those who are stuck ---

## A place in the open from which everything can be reached.
func _safe_place() -> Vector3:
	return helpers[0].home


## Whether one of ours has got caught somewhere.
func _is_stuck(man: PlayerSoldier) -> bool:
	if not field.has_room(man.position) or not _ways.leads(man.position, _safe_place()):
		return true
	return helpers.any(func(h: Helper) -> bool: return h.body == man and h.is_stuck())


## The player is set down in the open in any case, the others if they are caught.
func _unstick() -> void:
	if soldier.down or _boarding or tank or machine:
		_tell("UNSTICK_NOT_NOW")
		return
	if manned:
		_leave_gun()
	_ways.forget()
	var count := 0
	for man: PlayerSoldier in field.people.duplicate():
		if man.side < 0 or man.down or guns.any(func(g: FieldGun) -> bool: return man in g.crew) or man != soldier and not _is_stuck(man):
			continue
		var place := _ways.way_out(man.position, _safe_place())
		if place != Vector3.INF:
			man.pull_to(place)
			count += 1
	for helper in helpers:
		helper._way.clear()
	Sounds.at(field, "voice_yes", soldier.position, -6.0)
	_tell("UNSTICK_DONE" if count < 2 else "UNSTICK_ALL")


## Nobody climbs into a tank with his arms full.
func soldier_drops() -> void:
	if soldier.cargo != "":
		yard.act(soldier, yard.offer("drop", null), 0.0)


## Up the side of the tank, over the edge of the hatch and in.
func _climb_in(into: Node3D) -> void:
	_boarding = true
	Sounds.at(field, "steps_grass", soldier.position, -12.0)
	var start := soldier.position
	var top: Vector3 = into.hatch() + Vector3(0, -0.1, 0)
	var side := Vector3(lerpf(start.x, top.x, 0.45), start.y + 1.4, lerpf(start.z, top.z, 0.45))
	var way := top - start
	soldier.rotation.y = atan2(-way.x, -way.z)
	var climb := func(k: float) -> void:
		soldier.position = start.lerp(side, minf(k, 1.0)) if k < 1.0 else side.lerp(top, k - 1.0)
		soldier.rig.pose_work(0.35, 0.0, Vector3(-0.25, 1.35 + 0.15 * sin(k * 9.0), -0.4), Vector3(0.25, 1.35 - 0.15 * sin(k * 9.0), -0.4))
	var tween := soldier.create_tween()
	tween.tween_method(climb, 0.0, 2.0, 0.9)
	tween.tween_callback(_sit_down.bind(into))


func _sit_down(into: Node3D) -> void:
	_boarding = false
	if soldier.down:
		return
	tank = into as Tank
	machine = into as Machine
	soldier.remove_child(soldier.rig)
	soldier.hide()
	if tank:
		tank.board(soldier.rig)
		tank.gunner = soldier
	else:
		machine.board(soldier.rig)
		if not machine is Crane:
			camera.yaw = machine.yaw
	if soldier in field.people:  # nobody shoots at a man in a cab
		soldier.set_meta("counted", true)
		field.people.erase(soldier)
	Sounds.at(field, "crate_drop", into.position, -4.0)
	Sounds.at(field, "voice_yes", into.position, -6.0)


func _climb_out() -> void:
	var left_solid := tank.solid if tank else machine.solid
	var rig := tank.leave() if tank else machine.leave()
	tank = null
	machine = null
	if soldier.has_meta("counted") and not soldier in field.people:
		field.people.append(soldier)
	soldier.add_child(rig)
	soldier.show()
	# the first free place around
	var half := left_solid.half
	for side: Vector3 in [Vector3(-half.x - 0.7, 0, 0), Vector3(half.x + 0.7, 0, 0), Vector3(0, 0, half.z + 0.8), Vector3(0, 0, -half.z - 0.8)]:
		var at := left_solid.at + side.rotated(Vector3.UP, left_solid.yaw)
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
	if tank == null and machine == null:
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
	if camera.view == PlayerCamera.TOP and tank == null and machine == null:
		over = field.roof_over(soldier.position)
	if over != _hidden:
		if _hidden:
			_hidden.roof_visible = true
		if over:
			over.roof_visible = false
		_hidden = over


func _refresh_hud() -> void:
	controls.insets = _content.insets
	controls.can_use = not is_free() or _near_gun != null or _near != null or _near_machine != null or not _offer.is_empty()
	controls.use_text = "TOUCH_LEAVE" if tank or machine else "TOUCH_LEAVE_GUN" if manned else "TOUCH_MAN_GUN" if _near_gun else str(_offer.get("text", "TOUCH_ENTER"))
	controls.has_ghosts = not planner.ghosts.is_empty()
	controls.can_turn = planner.chosen != null and (planner.chosen.kind == "trench" or Yard.is_spot(planner.chosen.kind))
	controls.has_tools = is_free()
	var crane := machine as Crane
	var grabs := crane != null and yard.big.is_in_place(crane)
	controls.has_trigger = machine == null or grabs
	controls.fire_text = "TOUCH_FIRE" if not grabs else "TOUCH_LET_GO" if crane.held > 0 else "TOUCH_GRAB"
	controls.has_grenades = is_free() and soldier.grenades >= 0 and soldier.cargo == ""
	controls.grenades = soldier.grenades
	controls.tool_icon = {"smg": "smg", "launcher": "launcher", "rifle": "rifle"}.get(_next_tool(), "shovel")
	controls.tool_text = "TOUCH_RIFLE" if soldier.tool == "shovel" else "TOUCH_SHOVEL"
	controls.ready_share = tank.ready_share() if tank else (manned.ready_share() if manned else soldier.ready_share())
	controls.gun_sight = Vector2.INF
	if machine:
		controls.sight = Vector2.INF
		controls.ready_share = 1.0
		if grabs and not camera.is_position_behind(crane.under()):
			controls.sight = camera.unproject_position(_on_ground(crane.under()))
	elif camera.view != PlayerCamera.TOP:
		controls.sight = controls.size * 0.5
	elif controls.aim_at != Vector2.INF:
		controls.sight = controls.aim_at
	elif _aim_left > 0.0:
		controls.sight = camera.unproject_position(_aim)
	else:
		controls.sight = Vector2.INF
	if tank or manned:
		var barrel := manned.muzzle() if manned else tank.rig.barrel_transform()
		var far := barrel.origin.distance_to(_aim)
		var spot := barrel.origin - barrel.basis.z.normalized() * far
		if not camera.is_position_behind(spot):
			controls.gun_sight = camera.unproject_position(spot)
	_show_line_of_fire()
	_show_flag()
	_prompt.visible = (_near != null or _near_machine != null or _near_gun != null or not _offer.is_empty()) and not controls.touch and controls.mode == "play"
	_prompt.text = tr("PROMPT_HOLD" if _offer.get("hold", false) else "PROMPT_USE") % tr(controls.use_text)
	_hint.visible = not controls.touch and controls.mode != "choose" or controls.mode == "draw" and (not controls.has_ghosts or _kind_drawn in Yard.HOUSES)
	var hint := "HINT_CRANE" if grabs else "HINT_CRANE_GO" if crane else "HINT_MACHINE" if machine else "HINT_TANK" if tank else "HINT_GUN" if manned else ("HINT_SHOVEL" if soldier.tool == "shovel" else "HINT_RIFLE")
	if controls.mode != "play":
		hint = "HINT_GHOST" if controls.has_ghosts else "HINT_DRAW_GUN" if Yard.is_spot(_kind_drawn) and not _kind_drawn in Yard.HOUSES else "HINT_DRAW"
	if controls.mode == "draw" and _kind_drawn == "heavy_gun" and not controls.has_ghosts:
		hint = "HINT_HEAVY_GUN"
	if controls.mode == "draw" and _kind_drawn in Yard.HOUSES:  # what it is good for
		var data: Dictionary = Yard.PLANS[_kind_drawn]
		hint = "%s (%s: %d)" % [tr("HINT_" + _kind_drawn.to_upper()), tr(Yard.NAMES[data["item"]]), data["need"]]
		if planner.chosen and not planner.chosen.good:
			hint = tr("HINT_BAD_HOUSE")
		elif controls.touch and _kind_drawn in Yard.SLITS and not controls.has_ghosts:
			hint = "HINT_DRAW_BUNKER"  # first of all, which side is the front
		if not controls.touch:
			hint += "\n" + tr("HINT_GHOST" if controls.has_ghosts else "HINT_DRAW_BUNKER" if _kind_drawn in Yard.SLITS else "HINT_DRAW_HOUSE")
	_hint.visible = _hint.visible and controls.mode != "map"
	_hint.text = tr(hint)
	_refresh_panels()
	_frames.text = tr("FRAMES") % Engine.get_frames_per_second()


## The panels: squads, piles, and what can be built.
func _refresh_panels() -> void:
	hud.insets = controls.insets
	hud.mode = controls.mode
	hud.keys = not controls.touch
	hud.stock = yard.stock.duplicate()
	hud.room = yard.room()
	var plan_here := _plan_near() != null
	hud.can_remove = controls.mode == "choose" and (plan_here or _bunker_near() != null)
	hud.remove_text = "TOUCH_REMOVE" if plan_here else "TOUCH_DEMOLISH"
	hud.squads.clear()
	for foreman in foremen():
		var people: Array[Dictionary] = []
		var squad: Array[Helper] = [foreman]
		squad.append_array(foreman.squad())
		for one in squad:
			people.append({"name": one.name, "face": one.face, "mood": "MOOD_HOSPITAL" if one.body.down else one.mood, "number": helpers.find(one),
				"gear": _gear_of(one)})
		hud.squads.append({"name": foreman.name, "face": foreman.face, "order": foreman.order, "count": squad.size(), "people": people})
	_refresh_arms()
	hud.free = Game.build_at_once
	hud.closed = _closed_kinds() if controls.mode == "choose" else {}
	hud.refresh()
	var here := whereabouts()
	hud.show_signs(lookout.signs, Vector2(here.x, here.z))


## The flag from the map: over its place, or at the edge of the view with an arrow.
func _show_flag() -> void:
	controls.flag_at = Vector2.INF
	if lookout.flag == Vector3.INF:
		return
	var here := whereabouts()
	controls.flag_far = here.distance_to(lookout.flag)
	var place := lookout.flag + Vector3(0, 1.5, 0)
	var middle := controls.size * 0.5
	if not camera.is_position_behind(place):
		var on_screen := camera.unproject_position(place)
		if Rect2(middle - controls.size * Vector2(0.33, 0.36), controls.size * Vector2(0.66, 0.72)).has_point(on_screen):
			controls.flag_at = on_screen
			controls.flag_way = Vector2.ZERO
			return
	var to := place - here
	var ahead := Vector2(0, -1) if camera.view == PlayerCamera.TOP else Vector2(-camera.basis.z.x, -camera.basis.z.z).normalized()
	controls.flag_way = Vector2(to.x, to.z).normalized().rotated(-PI / 2 - ahead.angle())
	controls.flag_at = middle + controls.flag_way * controls.size * Vector2(0.22, 0.27)


func _gear_of(one: Helper) -> Dictionary:
	var out := {}
	if yard.arms:
		for kind in Armoury.GEAR:
			out[kind] = one.gear(kind)
	return out


## What the armoury has and makes, and what the player holds.
func _refresh_arms() -> void:
	hud.hands = {}
	hud.rack = {}
	hud.made = {}
	if yard.arms == null:
		return
	if tank and tank.enlisted:
		hud.hands = {"icon": "fuel", "count": ceili(tank.fuel * 100.0), "short": tank.runs_dry()}
	elif manned:
		hud.hands = {"icon": "mg" if manned is GunNest else "mortar" if manned is Mortar else "gun", "count": manned.ammo, "short": manned.ammo * 4 < manned.full_load()}
	elif is_free():
		var count := int(soldier.ammo.get(soldier.gun, 0))
		hud.hands = {"icon": soldier.gun, "count": count, "short": count * 4 < int(PlayerSoldier.GUNS[soldier.gun]["load"])}
	if yard.arms.house:
		for kind in Armoury.GEAR:
			hud.rack[kind] = yard.arms.spare(kind)
		for kind in Armoury.MAKES:
			hud.made[kind] = [int(yard.stock[Armoury.made_of(kind)]), yard.arms.count_of(kind)]
	if yard.plant and yard.plant.house:
		for kind in Factory.MAKES:
			hud.made[kind] = [yard.plant.existing(kind), yard.plant.count_of(kind)]


## What cannot be built now, and why.
func _closed_kinds() -> Dictionary:
	var out := {}
	for kind in Yard.HOUSES:
		if not yard.may(kind):
			out[kind] = "CLOSED_ENOUGH"
	if yard.arms == null:
		out["armoury"] = "CLOSED_HERE"
	for kind: String in Yard.CARRIED + Armoury.MAKES:
		if yard.arms == null:
			out[kind] = "CLOSED_HERE"
		elif not yard.arms.is_open():
			out[kind] = "CLOSED_ARMOURY"
		elif kind in Yard.CARRIED and not yard.may(kind):
			out[kind] = "CLOSED_ENOUGH"
		elif not kind in Yard.CARRIED and not yard.arms.may(kind):
			out[kind] = "CLOSED_FULL"
	if yard.plant == null:
		out["factory"] = "CLOSED_HERE"
	for kind in Factory.MAKES:
		if yard.plant == null:
			out[kind] = "CLOSED_HERE"
		elif not yard.plant.is_open():
			out[kind] = "CLOSED_FACTORY"
		elif yard.plant.is_enough(kind):
			out[kind] = "CLOSED_ENOUGH"
		elif not yard.plant.may(kind):
			out[kind] = "CLOSED_QUEUE"
	if _gun_to_move() == null:
		out["gun"] = "CLOSED_GUN"
	for kind in Yard.MACHINES:
		if not kind in yard.on_offer():
			if yard.big == null:
				out[kind] = "CLOSED_HERE"
			elif yard.count_of("workshop") == 0:
				out[kind] = "CLOSED_WORKSHOP"
			elif kind == "crane" and not yard.big.has("work_truck"):
				out[kind] = "CLOSED_TRUCK"
			else:
				out[kind] = "CLOSED_ENOUGH"
	return out


## From above one sees where the bullet goes: the line ends at the first thing in its way.
func _show_line_of_fire() -> void:
	controls.line_from = Vector2.INF
	if camera.view != PlayerCamera.TOP or controls.mode != "play" or _boarding or machine:
		return
	var from: Vector3
	var way: Vector3
	if manned is Mortar:
		controls.line_from = camera.unproject_position(manned.muzzle().origin)
		controls.line_to = camera.unproject_position((manned as Mortar).landing(_aim))
		return
	if tank or manned:
		var barrel := manned.muzzle() if manned else tank.rig.barrel_transform()
		from = barrel.origin
		way = -barrel.basis.z.normalized() * from.distance_to(_aim)
	elif soldier.tool == "rifle" and soldier.cargo == "" and (_aim_left > 0.0 or controls.trigger):
		from = soldier.muzzle()
		way = _aim - from
	else:
		return
	# a little farther than the aim, which lies just on the surface
	var hit := field.cast(from, from + way + way.normalized() * 0.3, manned if manned else tank, false, manned.position if manned else Vector3.INF)
	controls.line_from = camera.unproject_position(from)
	controls.line_to = camera.unproject_position(hit.get("position", from + way))


# --- the pause ---

func go_back() -> void:
	if hud.card >= 0 and not get_tree().paused:
		hud.close_card()
		return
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
	hud.visible = not on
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
