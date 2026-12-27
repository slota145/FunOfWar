class_name BridgeBattle
extends PlayScreen
## The endless defence of the bridge. The enemy comes over it in ever greater waves and goes for our headquarters.
## Between the waves there is all the time in the world: the next one starts when the player says so.

## Enemies who are on the field at once; the others wait behind the hills.
const CROWD := 50
## What a beaten wave gives back to the headquarters, and scrap left by a wrecked tank.
const HQ_MENDED := 25.0
## Theirs: craters of the shells that one takes, and seconds between its shots.
const ENEMY_ARMOUR := {"enemy_medium_tank": {"health": 3.2, "reload": 6.5}, "enemy_heavy_tank": {"health": 8.5, "reload": 9.0}}
const WRECK_SCRAP := {"medium_tank": 5, "heavy_tank": 9}
## So many riflemen stay with their rifles; for more guns people are taken from the helpers.
const RIFLES_LEFT := 4
## A rifleman from farther away is not waited for: a helper goes to the gun, too, if there is one to spare.
const COMES_FROM := 9.0
const RIFLEMEN := 6
const HQ := BridgeMap.HQ
const HOSPITAL := BridgeMap.HOSPITAL
const BED := BridgeMap.BED
const GUN := BridgeMap.GUN
const RIVER := BridgeMap.RIVER
const BRIDGE_LONG := BridgeMap.BRIDGE_LONG
## The enemy comes out of the village in the north.
const ENEMY_FROM := -72.0
## Seconds until one wakes up in the hospital.
const NAP := 6.0
const HELPER_NAP := 14.0
const HQ_STRENGTH := 100.0
const LOOKS: Array[String] = ["soldier", "soldier", "engineer", "soldier", "machine_gunner", "officer"]

## "quiet", "assault" or "lost".
var phase := "quiet"
var map := _make_map()
## Waves beaten so far.
var wave := 0
var hq := HQ_STRENGTH
var gun: FieldGun
var squad: Array[Trooper] = []
var enemies: Array[Trooper] = []
var enemy_tanks: Array[Tank] = []
var knocked := 0
var knocked_by_player := 0
var naps := 0
var _hq_solid: Battlefield.Solid
## Heads of the helpers for the fight, in the order of [member helpers].
var _fighters: Array[Trooper] = []
var _coming: Array[float] = []
var _tanks_coming := 0
var _next_tank := 0.0
var _clock := 0.0
var _nap := 0.0
var _unhurt := 100.0
var _built_seen := -1
var _spots_in := 0.0
var _turn := 0
var _helmets: Array[Node3D] = []
var _helmet_meshes := {}
var _tank_minds := {}
var _armour: Armour
## Helpers on their way to a gun: helper -> [gun, place].
var _called := {}
var _news := ""
var _news_left := 0.0
## The most waves beaten before this battle.
var _record := 0
var _end := CenterContainer.new()


func _ready() -> void:
	field.deep = map.is_deep
	_record = _best()
	super()
	soldier.damage = 100.0
	_load(soldier)
	field.people.append(soldier)
	soldier.fell.connect(_on_player_fell)
	soldier.was_hurt.connect(func(_from: Vector3) -> void:
		_unhurt = 0.0
		camera.jolt(0.35))
	field.struck.connect(_on_struck)
	for helper in helpers:
		_joined(helper)
	yard.armed.connect(_on_armed)
	gun.ammo = gun.full_load()
	for i in RIFLEMEN:
		squad.append(_recruit(_on_ground(HQ + Vector3(3.5 + i % 3, 0, -4.0 - i / 3))))
	for i in 2:
		var man := _recruit(gun.spot(i), "soldier" if i == 0 else "carrier")
		squad.append(man)
		gun.crew[i] = man.body
	_give_posts()
	_welcome_player()
	_ways.find(BridgeMap.START, HQ)  # its first look at the country takes a moment


func _welcome_player() -> void:
	_say("BRIDGE_WELCOME", 14.0)


# --- the place ---

func _make_map() -> BridgeMap:
	return BridgeMap.new(_noise)


func _best() -> int:
	return Game.best_waves()


func _baked() -> BakedGround:
	return load(map.baked_file()) if ResourceLoader.exists(map.baked_file()) else null


func _paper() -> Texture2D:
	return load("res://assets/maps/bridge_paper.jpg")


func foes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for one in enemies:
		if is_instance_valid(one.body) and not one.body.down:
			out.append(one.body)
	for one in enemy_tanks:
		if not one.wrecked:
			out.append(one)
	return out


func landmarks() -> Array[Dictionary]:
	return [{"at": BridgeMap.BIG_JUNK, "icon": "scrap", "name": "SIGN_BIG_JUNK"}, {"at": BridgeMap.PUMP, "icon": "fuel", "name": "SIGN_FUEL"},
		{"at": BridgeMap.JUNK, "icon": "scrap", "name": "SIGN_JUNK"}, {"at": HOSPITAL, "icon": "sleep", "name": "SIGN_HOSPITAL"},
		{"at": HQ, "icon": "tent", "name": "SIGN_HQ"}]


func _chunks() -> int:
	return BridgeMap.CHUNKS


func _place(what: String) -> Vector3:
	return {"start": BridgeMap.START, "scrap": BridgeMap.SCRAP, "fuel": BridgeMap.FUEL, "pump": BridgeMap.PUMP, "junk": BridgeMap.JUNK}[what]


func _height(x: float, z: float) -> float:
	return map.height(x, z)


func _kind(x: float, z: float) -> int:
	return map.kind(x, z)


func _road(z: float) -> float:
	return BridgeMap.road(z)


## Metres to the road of the scrap truck, with its bends at both ends.
static func _haul_far(x: float, z: float) -> float:
	var at := Vector2(x, z)
	var far := 100.0
	var bay := BridgeMap.BAY
	var base := BridgeMap.UNLOADING
	for line: Array in [[Vector2(base.x - BridgeMap.BEND, BridgeMap.HAUL_Z), Vector2(bay.x + BridgeMap.BEND, BridgeMap.HAUL_Z)],
			[Vector2(base.x, base.z - 1.5), Vector2(base.x, BridgeMap.HAUL_Z)], [Vector2(bay.x, bay.z - 1.5), Vector2(bay.x, BridgeMap.HAUL_Z)]]:
		far = minf(far, Geometry2D.get_closest_point_to_segment(at, line[0], line[1]).distance_to(at))
	return far


## Nothing may be built where the machines work.
func _no_building(at: Vector3) -> bool:
	return _haul_far(at.x, at.z) < 1.9 or at.x > 22.5 and at.x < 42.0 and at.z > 13.0 and at.z < 34.0


## Buildings must not close the road, hide the headquarters from view or stand among the wounded.
func _keep_clear(at: Vector3) -> bool:
	return at.z < 9.0 or _closes_way(at)


## The same for bunkers, which may stand anywhere else.
func _safe_place() -> Vector3:
	return HQ + Vector3(0, 0, 5)


func _is_stuck(man: PlayerSoldier) -> bool:
	return super(man) or (squad + _fighters).any(func(t: Trooper) -> bool: return t.body == man and t.is_stuck())


func _closes_way(at: Vector3) -> bool:
	return absf(at.x - _road(at.z)) < 2.3 or _flat_far(at, HQ) < 7.0 or _flat_far(at, BED) < 2.6


func _lorry_way() -> PackedVector3Array:
	return PackedVector3Array([Vector3(_road(62.0), 0, 62.0), Vector3(_road(32.0), 0, 30.5)])


## Everybody starts with full pouches; from now on they get empty.
func _load(man: PlayerSoldier) -> void:
	man.ammo = {"rifle": PlayerSoldier.GUNS["rifle"]["load"]}


func _on_armed(one: FieldGun) -> void:
	one.ammo = one.full_load()
	if one is GunNest:
		(one as GunNest).lost.connect(func(_nest: GunNest) -> void: _built_seen = -1)
	_built_seen = -1
	_say("NEST_INSIDE" if one is GunNest and (one as GunNest).house else "NEST_READY" if one is GunNest else "MORTAR_READY", 6.0)


func _on_made(thing: Node3D) -> void:
	super(thing)
	if thing is Tank:
		(thing as Tank).destroyed.connect(_say.bind("OUR_TANK_DOWN", 7.0))
	else:
		var one: FieldGun = thing
		one.tanks = enemy_tanks
		one.ammo = one.full_load()
	_built_seen = -1


func _climb_out() -> void:
	var one := tank
	super()
	if one and not one.wrecked:
		_armour.left_by_player(one)


func _joined(helper: Helper) -> void:
	helper.body.damage = 34.0
	_load(helper.body)
	field.people.append(helper.body)
	helper.body.fell.connect(_on_ours_fell)
	_fighters.append(Trooper.new(helper.body, _ways))
	_fighters[-1].tanks = enemy_tanks
	_built_seen = -1


func _tell(key: String) -> void:
	_say(key, 8.0)


func _fill_yard() -> void:
	yard.keep_clear = _keep_clear
	yard.closes_way = _closes_way
	yard.no_building = _no_building
	var big := Scrapyard.new(yard, BridgeMap.scrap_places(_on_ground))
	field.add_child(big)
	big.changed.connect(_crew_changed)
	big.ran_dry.connect(_tell.bind("FUEL_EMPTY"))
	yard.arms = Armoury.new(yard)
	field.add_child(yard.arms)
	field.add_child(Factory.new(yard))
	for solid in field.solids:
		if solid.strength > 0.0:
			yard.works.append({"kind": "sandbags", "at": solid.at, "yaw": solid.yaw, "long": solid.half.x * 2.0, "solid": solid})
	_armour = Armour.new(field, tanks, enemy_tanks, yard.big.roads())
	_place_armour()
	_armour.dugouts = yard.dugouts
	_armour.keep_off = func(at: Vector3) -> bool: return _in_front_of_guns(at) or _flat_far(at, HQ) < 7.0 or _no_building(at)
	yard.give("scrap", 16)
	yard.give("fuel", 3)


func _place_armour() -> void:
	_armour.goals = PackedVector3Array([Vector3(0, 1.2, -1.0), Vector3(0, 1.5, RIVER), Vector3(0, 1.5, -26.0)])


func _scenery() -> Node3D:
	return BridgeScenery.new(field, map)


## Where our first gun stands.
func _gun_place() -> Vector3:
	return GUN


## Walls of bags that are there from the start: [place, turn].
func _first_bags() -> Array[Array]:
	return [[Vector3(-3.6, 0, 7.0), 0.0], [Vector3(-5.6, 0, 7.0), 0.0], [Vector3(6.0, 0, 8.4), 0.0]]


func _add_world() -> void:
	field.add_child(_scenery())
	_prop("big_tent", HQ, 0.25, Vector3(3.3, 1.5, 2.6), "hq")
	_hq_solid = field.solids[-1]
	_flag(HQ + Vector3(4.3, 0, -1.6))
	_prop("field_radio", HQ + Vector3(4.4, 0, 0.8), 1.1, Vector3(0.35, 0.5, 0.3))
	_prop("big_tent", HOSPITAL, -0.35, Vector3(3.3, 1.5, 2.6))
	_prop("stretcher", BED + Vector3(-0.2, 0, 1.6), 0.4, Vector3(0.4, 0.15, 1.0))
	Yard.make_sign(field, _on_ground(HQ) + Vector3(0, 3.9, 0)).text = tr("SIGN_HQ")
	Yard.make_sign(field, _on_ground(HOSPITAL) + Vector3(0, 3.9, 0)).text = tr("SIGN_HOSPITAL")
	_prop("field_kitchen", Vector3(1.5, 0, 31), -0.5, Vector3(0.6, 0.8, 1.0))
	_prop("ammo_crate", _gun_place() + Vector3(3.4, 0, 2.2), 0.3, Vector3(0.5, 0.2, 0.3))
	gun = FieldGun.new(field)
	gun.place(_on_ground(_gun_place()), 0.0)
	gun.tanks = enemy_tanks
	guns.append(gun)
	# a first wall of bags on each side of the road, the rest is up to the player
	for at in _first_bags():
		_prop("sandbags_straight", at[0], at[1], Vector3(1.0, 0.5, 0.23))
		field.solids[-1].strength = Yard.BAGS_STRENGTH


func _flag(at: Vector3) -> void:
	var s := LowPoly.new()
	s.prism(Vector3.ZERO, 0.05, 0.035, 4.6, 6, Color("8a6a43"))
	s.prism(Vector3(0, 4.6, 0), 0.07, 0.0, 0.14, 6, Color("d8b255"))
	for i in 4:
		s.box(Vector3(0.21 + i * 0.32, 4.1, 0.05 * sin(i * 1.7)), Vector3(0.33, 0.8 - i * 0.03, 0.03),
			Color("f1e6c4") if i == 1 else Color("6b7a3a"), Basis(Vector3.UP, 0.18 * cos(i * 1.7)))
	s.attach(field, _on_ground(at))


# --- people ---

func _recruit(at: Vector3, look := "soldier") -> Trooper:
	var man := PlayerSoldier.new(field, look)
	field.add_child(man)
	man.position = at
	field.people.append(man)
	man.fell.connect(_on_ours_fell)
	_load(man)
	var head := Trooper.new(man, _ways)
	head.tanks = enemy_tanks
	return head


## Whether he serves one of the big guns.
func _is_crew(man: PlayerSoldier) -> bool:
	return guns.any(func(g: FieldGun) -> bool: return man in g.crew)


func _in_front_of_guns(at: Vector3) -> bool:
	return guns.any(func(g: FieldGun) -> bool: return g.in_front(at))


## Places behind cover for everybody who has a head for it: the best ones first.
func _give_posts() -> void:
	_built_seen = yard.built + field.solids.size()
	var spots := _cover()
	var men: Array[Trooper] = []
	for one in squad:
		if not _is_crew(one.body):
			men.append(one)
	for i in _fighters.size():
		if helpers[i].machine == null and not _is_crew(helpers[i].body):
			men.append(_fighters[i])
	for i in 18:  # without cover they stand in the open
		var open := _on_ground(_open_place(i))
		if not _in_front_of_guns(open):
			spots.append(open)
	for one in men:
		one.post = Vector3.INF
	for one in men:
		var free := spots.filter(func(at: Vector3) -> bool:
			return men.all(func(m: Trooper) -> bool: return m.post == Vector3.INF or m.post.distance_to(at) > 0.9))
		one.post = free[0] if not free.is_empty() else one.body.position


func _open_place(i: int) -> Vector3:
	@warning_ignore("integer_division")
	return Vector3(-7.0 + (i % 6) * 2.6, 0, 13.0 + i / 6 * 2.0)


## Where the enemy comes from, as seen from behind some bags.
func _exit_for(_at: Vector3) -> Vector3:
	return Vector3(0, 0, RIVER)


## What one should see from a good place there.
func _goals_for(_at: Vector3) -> Array[Vector3]:
	return [Vector3(0, 1.3, -1.0), Vector3(0, 1.6, RIVER)]


## Whether somebody may wait for the enemy there at all, and how good the distance is (less is better).
func _is_post(at: Vector3) -> bool:
	return at.z >= 0.5 and Vector2(at.x, at.z).length() <= 26.0


func _off_line(at: Vector3) -> float:
	return absf(Vector2(at.x, at.z).length() - 10.0) * 0.08


## Spots in bunkers, in finished trenches and behind bags from which one can shoot at the bridge.
func _cover() -> Array[Vector3]:
	var found: Array[Dictionary] = []
	for line in yard.lines:
		if line["kind"] != "trench":
			continue
		var long := (line["b"] as Vector3).distance_to(line["a"])
		var count := maxi(1, floori(long / 1.35))
		for i in count:
			var at: Vector3 = (line["a"] as Vector3).lerp(line["b"], (i + 0.5) / count) \
					+ (line["front"] as Vector3) * -Yard.STEP_ROW  # on the step
			if field.terrain.change_at(at.x, at.z) < -0.4:
				found.append({"at": at, "worth": 2.0})
	for house in yard.houses:
		if house.kind in Yard.SLITS and house.integrity() > Yard.RUIN:
			for own: Vector3 in Yard.SLITS[house.kind]:
				if own == Yard.NEST_HALL and yard.has_nest(house.to_global(own)):
					continue
				found.append({"at": house.to_global(own), "worth": 10.0})
	for solid in field.solids:
		if solid.strength <= 0.0 or solid.has_meta("nest"):
			continue
		for x: float in [-0.5, 0.5]:
			var a := solid.at + Vector3(x * solid.half.x, 0, 0.62).rotated(Vector3.UP, solid.yaw)
			var b := solid.at + Vector3(x * solid.half.x, 0, -0.62).rotated(Vector3.UP, solid.yaw)
			var exit := _exit_for(solid.at)
			found.append({"at": a if a.distance_to(exit) > b.distance_to(exit) else b, "worth": 1.0})
	var out: Array[Vector3] = []
	for one in found:
		var at: Vector3 = one["at"]
		if not _is_post(at) or _in_front_of_guns(at) or field.is_deep(at.x, at.z) or _flat_far(field.push_out(at, PlayerSoldier.RADIUS), at) > 0.05:
			continue
		one["at"] = _on_ground(at)
		var from: Vector3 = one["at"] + Vector3(0, 1.45, 0)
		for goal in _goals_for(at):
			var hit := field.cast(from + (goal - from).normalized() * 1.7, goal)
			if hit.is_empty() or (hit["position"] as Vector3).distance_to(goal) < 1.5:
				one["worth"] = float(one["worth"]) + 1.5
		one["worth"] = float(one["worth"]) - _off_line(at)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["worth"] > b["worth"])
	for one in found:
		if float(one["worth"]) > 1.5:
			out.append(one["at"])
	return out


static func _flat_far(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## In a fight the helpers take their rifles, unless there is still something to build.
func _step_helper(helper: Helper, delta: float) -> void:
	var man := helper.body
	if helper.machine:
		helper.step(delta)
		return
	if man.down:
		var left: float = float(man.get_meta("nap", 0.0)) - delta
		man.set_meta("nap", left)
		if left <= 0.0:
			_wake(man)
			helper.job = {}
		return
	for one in guns:
		if man in one.crew:  # a gun is served as long as there is a battle, and pushed at any time
			if phase == "assault" and helper.order != "follow":
				helper.mood = "MOOD_FIGHT"
				return
			if one.rolling:
				helper.mood = "MOOD_GUN"
				return
			one.release(one.crew.find(man))
	if _called.has(helper) and _go_to_gun(helper, delta):
		return
	if phase != "assault" or _keeps_working(helper):
		helper.step(delta)
		return
	if man.cargo != "":
		yard.act(man, yard.offer("drop", null), 0.0)
	helper.job = {}
	helper.mood = "MOOD_FIGHT"
	var head := _fighters[helpers.find(helper)]
	var post := head.post
	if helper.order == "follow":
		var number := helpers.find(helper)
		@warning_ignore("integer_division")
		var beside := soldier.position + Vector3(1.3 if number % 2 == 0 else -1.3, 0, 0.8 + number / 2 * 0.9)
		head.post = beside if _flat_far(beside, man.position) > 2.5 else man.position
	head.step(delta)
	head.post = post


## Whether he has something better to do in a battle than to shoot.
func _keeps_working(helper: Helper) -> bool:
	return helper.wants_work()


## On the way to a gun that needs a second pair of hands. False once it does not need them any more.
func _go_to_gun(helper: Helper, delta: float) -> bool:
	var one: FieldGun = _called[helper][0]
	var place: int = _called[helper][1]
	if one.crew[place] and not one.crew[place].down or not one.wants_crew() or helper.order == "follow" or phase != "assault" and not one.rolling:
		_called.erase(helper)
		return false
	helper.mood = "MOOD_GUN"
	if _flat_far(helper.body.position, one.spot(place)) < 1.2:
		_called.erase(helper)
		one.crew[place] = helper.body
		_built_seen = -1
	elif not helper._walk(delta, one.spot(place)):
		helper._tries = 0
	return true


func _call_helper(at_gun: FieldGun, place: int) -> void:
	if not at_gun.rolling and phase != "assault" or _spare_helpers() < 2 \
			or _called.values().any(func(c: Array) -> bool: return c[0] == at_gun and c[1] == place):
		return
	var best: Helper = null
	for helper in helpers:
		if helper.boss and _may_serve(helper) and (best == null
				or helper.body.position.distance_to(at_gun.position) < best.body.position.distance_to(at_gun.position)):
			best = helper
	if best:
		if best.body.cargo != "":
			yard.act(best.body, yard.offer("drop", null), 0.0)
		best._start_afresh()
		_called[best] = [at_gun, place]


## Whether he is free to serve a gun or to drive a tank.
func _may_serve(helper: Helper) -> bool:
	return helper.order != "follow" and helper.machine == null and not helper.body.down and not _called.has(helper) and not _is_crew(helper.body)


func _wake(man: PlayerSoldier) -> void:
	man.revive(_on_ground(BED + Vector3(randf_range(-1.5, 1.0), 0, randf_range(-1.8, 0.4))))
	_plaster(man)


## A plaster on the nose is all that is left of a wound.
func _plaster(man: PlayerSoldier) -> void:
	if man.has_meta("plaster"):
		return
	man.set_meta("plaster", true)
	var hold := BoneAttachment3D.new()
	man.rig.skeleton.add_child(hold)
	hold.bone_name = "head"
	var s := LowPoly.new()
	s.box(Vector3(0, 0.13, -0.185), Vector3(0.13, 0.04, 0.03), Color("f6efe0"), Basis(Vector3.BACK, 0.25))
	s.box(Vector3(0, 0.13, -0.185), Vector3(0.13, 0.04, 0.028), Color("e8dcc2"), Basis(Vector3.BACK, -0.6))
	s.attach(hold)


func _helmet(man: PlayerSoldier) -> void:
	if not _helmet_meshes.has(man.side):
		var s := LowPoly.new()
		var color := Color("6b7143") if man.side > 0 else Color("59646c")
		s.prism(Vector3.ZERO, 0.19, 0.17, 0.06, 9, color.darkened(0.12))
		s.prism(Vector3(0, 0.06, 0), 0.165, 0.12, 0.08, 9, color)
		s.prism(Vector3(0, 0.14, 0), 0.12, 0.0, 0.035, 9, color.lightened(0.06))
		_helmet_meshes[man.side] = s.commit()
	if _helmets.size() >= 30:
		(_helmets.pop_front() as Node3D).queue_free()
	var node := MeshInstance3D.new()
	node.mesh = _helmet_meshes[man.side]
	field.add_child(node)
	_helmets.append(node)
	var from := man.position + Vector3.UP * 1.6
	var to := man.position + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
	to.y = field.floor_at(to.x, to.z, man.position.y) + 0.01
	node.position = from
	var spin := randf_range(-7.0, 7.0)
	node.create_tween().tween_method(func(k: float) -> void:
		node.position = from.lerp(to, k) + Vector3.UP * (sin(k * PI) * 0.5)
		node.rotation = Vector3(spin * (1.0 - k), spin * k, 0), 0.0, 1.0, 0.55)


func _on_ours_fell(man: PlayerSoldier, _by: PlayerSoldier) -> void:
	_helmet(man)
	man.set_meta("nap", HELPER_NAP)


func _on_player_fell(_man: PlayerSoldier, _by: PlayerSoldier) -> void:
	_helmet(soldier)
	naps += 1
	_nap = NAP
	_set_mode("play")


# --- the enemy ---

func _on_pressed(what: String) -> void:
	if what == "ready":
		start_wave()
		return
	if soldier.down and what in ["use", "build", "tool", "rifle", "shovel"]:
		return
	super(what)


## What comes in a wave (the first one is 0): {"men", "tanks", "within": seconds in which they arrive}.
static func wave_data(number: int) -> Dictionary:
	var men := 8 + 5 * mini(number, 2) + 4 * maxi(0, number - 2)
	@warning_ignore("integer_division")
	return {"men": men, "tanks": number / 2 if number >= 2 else 0, "within": minf(5.0 + 6.5 * number, 45.0)}


func start_wave() -> void:
	if phase != "quiet":
		return
	_set_mode("play")
	phase = "assault"
	yard.calm = false
	_armour.muster()
	_give_posts()
	var data := wave_data(wave)
	_clock = 0.0
	_coming.clear()
	for i in int(data["men"]):
		# they come in groups of four
		_coming.append(float(data["within"]) * (i / 4) / maxf(1.0, ceilf(int(data["men"]) / 4.0) - 1.0) + (i % 4) * 0.7)
	_tanks_coming = data["tanks"]
	_next_tank = 10.0
	Sounds.flat(field, "whistle", -4.0)
	_say("WAVE_COMES", 5.0)


static func enemy_man(field_: Battlefield) -> PlayerSoldier:
	var man := PlayerSoldier.new(field_, "enemy_" + LOOKS[randi() % LOOKS.size()])
	man.rig.take("enemy_rifle")
	man.side = -1
	man.damage = 25.0
	man.speed = randf_range(2.6, 3.2)
	return man


func _arrive() -> void:
	var man := enemy_man(field)
	field.add_child(man)
	man.position = _on_ground(Vector3(_road(ENEMY_FROM) + randf_range(-5, 5), 0, ENEMY_FROM + randf_range(-1.5, 1.5)))
	man.rotation.y = PI
	var lane := randf_range(-2.3, 2.3)
	_send_out(man, [Vector3(lane * 1.6, 0, RIVER - BRIDGE_LONG - 2.0), Vector3(lane, 0, RIVER + BRIDGE_LONG + 1.5)])


## A new enemy goes for our headquarters, first to these places.
func _send_out(man: PlayerSoldier, stages: Array[Vector3]) -> void:
	field.people.append(man)
	man.fell.connect(_on_enemy_fell)
	var head := Trooper.new(man, _ways)
	head.stages = stages
	head.post = _on_ground(HQ + Vector3(randf_range(-2.0, 4.0), 0, -4.5))
	head.prey = _hq_solid
	enemies.append(head)


func _enemy_tank(kind := "enemy_medium_tank") -> Tank:
	var one := Tank.new(field, kind)
	one.side = -1
	one.health = ENEMY_ARMOUR[kind]["health"]
	one.set_reload(ENEMY_ARMOUR[kind]["reload"])
	return one


## It is on the field now and goes this way.
func _send_tank(one: Tank, way: Array[Vector3]) -> void:
	one.board(SoldierRig.new("enemy_tanker"))
	enemy_tanks.append(one)
	one.destroyed.connect(func() -> void:
		knocked += 1
		if manned or tank:
			knocked_by_player += 1
		_say("TANK_DOWN", 4.0))
	_tank_minds[one] = {"way": way, "look": 0.0, "aim": Vector3.INF, "stuck": 0.0, "yaw": 0.0}


func _arrive_tank() -> void:
	var one := _enemy_tank()
	one.place(_on_ground(Vector3(_road(ENEMY_FROM), 0, ENEMY_FROM)), PI)
	# down the road through the village and over the bridge
	var way: Array[Vector3] = []
	for z in range(int(ENEMY_FROM) + 8, -20, 8):
		way.append(Vector3(_road(z), 0, z))
	way.append_array([Vector3(0, 0, -16), Vector3(0, 0, 2), Vector3(-0.5, 0, 14), Vector3(-3, 0, 19)])
	_send_tank(one, way)


## It rolls slowly to the headquarters and shoots at whatever it sees.
func _lead_tank(one: Tank, delta: float) -> void:
	var mind: Dictionary = _tank_minds[one]
	var way: Array = mind["way"]
	mind["look"] = float(mind["look"]) - delta
	if float(mind["look"]) <= 0.0:
		mind["aim"] = _tank_target(one)
		mind["look"] = 4.0 if mind["aim"] != Vector3.INF else 0.7
	var aim: Vector3 = mind["aim"]
	var throttle := 0.0
	var steer := 0.0
	if not way.is_empty():
		var to := (way[0] as Vector3) - one.position
		to.y = 0.0
		if to.length() < 2.0:
			way.pop_front()
		var off := (-one.basis.z).signed_angle_to(to, Vector3.UP)
		steer = clampf(-off * 2.0, -1.0, 1.0)
		throttle = clampf(1.2 - absf(off), 0.0, 1.0) * (0.16 if aim != Vector3.INF else 0.34)
		# neither driving nor turning
		var turned := absf(angle_difference(float(mind["yaw"]), one.rotation.y))
		mind["yaw"] = one.rotation.y
		mind["stuck"] = float(mind["stuck"]) + delta if absf(one.speed) < 0.1 and turned < 0.0005 else maxf(0.0, float(mind["stuck"]) - delta)
		if float(mind["stuck"]) > 2.0:
			mind["stuck"] = 0.0
			_clear_way(one)
			_look_for_way(one)
	one.step(delta, throttle, steer, aim if aim != Vector3.INF else one.position - one.basis.z * 12.0 + Vector3.UP, aim != Vector3.INF)


func _tank_target(one: Tank) -> Vector3:
	var from := one.position + Vector3(0, 2.1, 0)
	var goals := PackedVector3Array()
	for ours in tanks:
		if not ours.wrecked and randf() < 0.8:
			goals.append(ours.position + Vector3(0, 1.3, 0))
	if randf() < 0.4:  # the gun is not the only thing it can see
		for one_gun in guns:
			for man in one_gun.crew:
				if man and not man.down:
					goals.append(man.position + Vector3.UP)
	if _flat_far(_hq_solid.at, one.position) < 26.0:
		goals.append(_hq_solid.at + Vector3(0, 1.2, 0))
	var nearest := 24.0
	var near := Vector3.INF
	for man in field.people:
		var far := man.position.distance_to(one.position)
		if man.side > 0 and not man.down and far < nearest and far > 6.5:  # the barrel does not go down to those beside it
			nearest = far
			near = man.position + Vector3(0, 0.7, 0)
	if near != Vector3.INF:
		goals.append(near)
	for house in yard.houses:  # at the slit
		if house.kind in Yard.SLITS and _flat_far(house.position, one.position) < 30.0 and randf() < 0.5 and house.integrity() > Yard.RUIN:
			goals.append(house.to_global(Vector3(randf_range(-1.0, 1.0), 1.3, house.model.origin.z * VoxelModel.VOXEL * 0.7)))
	for goal in goals:
		if from.distance_to(goal) > 34.0:
			continue
		var hit := field.cast(from, goal, one)
		if hit.is_empty() or hit.get("solid") == _hq_solid or hit.get("node") is Tank and (hit["node"] as Tank).side > 0 or (hit["position"] as Vector3).distance_to(goal) < 3.0:
			return goal
	return Vector3.INF


func _look_for_way(_one: Tank) -> void:
	pass


## Bags in front of the tracks are crushed after a while.
func _clear_way(one: Tank) -> void:
	for solid: Battlefield.Solid in field.solids.duplicate():
		if solid.strength > 0.0 and solid.at.distance_to(one.position - one.basis.z * 2.8) < 2.6:
			field.break_up(solid)
	for other: Tank in enemy_tanks.duplicate():
		if other != one and other.wrecked and _flat_far(other.position, one.position) < 8.0:
			_salvage(other)


## A wreck falls apart into scrap for whoever wants to fetch it.
func _salvage(wreck: Tank) -> void:
	field.effects.burst("smoke", wreck.position + Vector3.UP, Vector3.UP, Color(0.45, 0.42, 0.38, 0.8))
	Sounds.at(field, "wall_collapse", wreck.position, -6.0)
	var count: int = WRECK_SCRAP[wreck.kind.trim_prefix("enemy_")]
	for i in count:
		yard.drop("scrap", wreck.position + Vector3(1.1 + 0.4 * (i % 2), 0, 0).rotated(Vector3.UP, TAU * i / count), i * 1.3)
	enemy_tanks.erase(wreck)
	tanks.erase(wreck)
	_armour.forget(wreck)
	_tank_minds.erase(wreck)
	field.solids.erase(wreck.solid)
	wreck.queue_free()


func _on_enemy_fell(man: PlayerSoldier, by: PlayerSoldier) -> void:
	_helmet(man)
	knocked += 1
	if by == soldier:
		knocked_by_player += 1


func _on_struck(solid: Battlefield.Solid, damage: float, side: int) -> void:
	if solid != _hq_solid or side >= 0 or phase != "assault":
		return
	hq = maxf(0.0, hq - damage * 1.2)
	if hq <= 0.0:
		_lose()


func enemies_left() -> int:
	return _coming.size() + _tanks_coming + enemies.size() + enemy_tanks.filter(func(t: Tank) -> bool: return not t.wrecked).size()


# --- every frame ---

func _tick(delta: float) -> void:
	_news_left -= delta
	_unhurt += delta
	if soldier.down:
		_nap -= delta
		if _nap <= 0.0:
			_wake(soldier)
			_facing = Vector3.FORWARD
			_say("HOSPITAL_WAKE", 5.0)
	elif _unhurt > 5.0 and soldier.health < 100.0:
		soldier.health = minf(100.0, soldier.health + delta * 9.0)
	for one in squad:
		if not one.body.down and not _is_crew(one.body):
			one.step(delta)
	for one: FieldGun in guns.duplicate():
		one.step(delta)
	for one in guns:
		_man_the_gun(one)
	_armour.step(delta, phase == "assault", tank, helpers.filter(func(h: Helper) -> bool: return h.boss != null and _may_serve(h)))
	_hand_out_ammo(delta)
	if phase == "assault":
		_run_assault(delta)
	_spots_in -= delta
	if _spots_in <= 0.0 and _built_seen != yard.built + field.solids.size():
		_spots_in = 1.5
		_give_posts()
	_keep_apart(delta)
	_show_state()


func _run_assault(delta: float) -> void:
	_clock += delta
	while not _coming.is_empty() and _coming[0] <= _clock and enemies.size() < CROWD:
		_coming.pop_front()
		_arrive()
	if _tanks_coming > 0 and _clock > _next_tank:
		_tanks_coming -= 1
		_next_tank = _clock + 16.0
		_arrive_tank()
	_step_enemies(delta)
	if phase == "assault" and enemies_left() == 0:
		_beat_wave()


func _step_enemies(delta: float) -> void:
	for head: Trooper in enemies.duplicate():
		if head.gave_up:
			field.effects.burst("smoke", head.body.position + Vector3.UP, Vector3.UP, Color(0.96, 0.95, 0.90, 0.9))
			head.body.down = true
		if head.body.down:
			enemies.erase(head)
			field.people.erase(head.body)
			head.body.queue_free()
		else:
			head.step(delta)
	for one in enemy_tanks:
		if not one.wrecked:
			_lead_tank(one, delta)


func _crew_changed() -> void:
	_built_seen = -1  # whoever had to go needs a place


func _gun_ordered(ok: bool) -> void:
	_say("GUN_ROLLS" if ok else "GUN_NO_WAY", 4.0)
	_built_seen = -1


func _hand_out_ammo(delta: float) -> void:
	var men: Array[PlayerSoldier] = []
	var posts: Array[Vector3] = []
	for man in field.people:
		if man.side > 0:
			men.append(man)
	for one in squad:
		if one.post != Vector3.INF and not _is_crew(one.body):
			posts.append(one.post)
	for i in _fighters.size():
		if phase == "assault" and _fighters[i].post != Vector3.INF and helpers[i].order != "follow" and helpers[i].machine == null:
			posts.append(_fighters[i].post)
	yard.arms.step(delta, men, posts, guns)


func _spare_helpers() -> int:
	return helpers.filter(func(h: Helper) -> bool:
		return h.order != "follow" and h.machine == null and not h.body.down and not _is_crew(h.body)).size()


## Whoever is nearest takes an empty place at a gun; in a battle the helpers serve the nests, too.
func _man_the_gun(at_gun: FieldGun) -> void:
	var place := at_gun.free_place()
	if place < 0 or not at_gun.wants_crew():
		return
	var best: Trooper = null
	var nearest := 1000.0
	var rifles := squad.filter(func(t: Trooper) -> bool: return not t.body.down and not _is_crew(t.body))
	for one: Trooper in rifles if at_gun == gun or at_gun.is_light() or rifles.size() > RIFLES_LEFT else []:
		var far := one.body.position.distance_to(at_gun.position)
		if not one.body.down and not _is_crew(one.body) and far < nearest:
			nearest = far
			best = one
	var nest: FieldGun = at_gun if at_gun.is_light() else null
	if nest == null and best and nearest > COMES_FROM and phase == "assault":  # he is far away, or busy shooting
		_call_helper(at_gun, place)
	if nest and phase == "assault" and _spare_helpers() > 1:  # somebody has to carry the ammunition
		for i in _fighters.size():
			var helper := helpers[i]
			var far := helper.body.position.distance_to(nest.position) - 3.0  # rather they than the riflemen
			if far < nearest and helper.order != "follow" and helper.machine == null and not helper.body.down and helper.job.is_empty() \
					and not _is_crew(helper.body):
				nearest = far
				best = _fighters[i]
	if best == null:
		if nest == null:
			_call_helper(at_gun, place)
		return
	best.post = nest.door() if nest else at_gun.spot(place)
	if _flat_far(best.body.position, best.post) < (1.3 if nest else 0.9):
		at_gun.crew[place] = best.body
		_built_seen = -1


func _beat_wave() -> void:
	wave += 1
	if not yard.conjured:
		Game.beat_waves(wave)
	for one in squad:
		if one.body.down:
			_wake(one.body)
		one.body.health = 100.0
	for helper in helpers:
		if not helper.body.down:
			helper.body.health = 100.0
	for man in field.people:
		if man.side > 0:
			man.fill_up()
	for one in guns:
		one.ammo = one.full_load()
	_built_seen = -1
	hq = minf(HQ_STRENGTH, hq + HQ_MENDED)
	for one: Tank in enemy_tanks.duplicate():
		_salvage(one)
	for one: Tank in tanks.duplicate():
		if one.wrecked:
			_salvage(one)
	phase = "quiet"
	yard.calm = true
	var mended := yard.count_of("foreman_hut") > 0 and yard.mend() > 0
	_say("WAVE_RECORD" if not yard.conjured and _record > 0 and wave == _record + 1 else "WAVE_MENDED" if mended else "WAVE_BEATEN", 8.0)


func _lose() -> void:
	field.effects.burst("blast", _hq_solid.at + Vector3.UP, Vector3.UP, Color("6d6a4a"))
	field.effects.burst("smoke", _hq_solid.at + Vector3.UP * 1.5)
	Sounds.at(field, "explosion_big", _hq_solid.at)
	var tent := _hq_solid.node
	tent.create_tween().tween_property(tent, "scale:y", 0.12, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_finish()


## A third of the people in each frame.
func _keep_apart(delta: float) -> void:
	_turn = (_turn + 1) % 3
	var all := field.people
	for i in range(_turn, all.size(), 3):
		var man := all[i]
		if man.down or man == soldier or _is_crew(man):
			continue
		var others: Array[Vector3] = []
		for other in all:
			if other != man and not other.down and absf(other.position.x - man.position.x) < Trooper.APART \
					and absf(other.position.z - man.position.z) < Trooper.APART:
				others.append(other.position)
		if not others.is_empty():
			man.keep_apart(others, Trooper.APART, delta * 3.0)


# --- what the player reads ---

func _say(key: String, seconds: float) -> void:
	_news = key
	_news_left = seconds


func _show_state() -> void:
	var tanks := _tanks_coming + enemy_tanks.filter(func(t: Tank) -> bool: return not t.wrecked).size()
	var next := wave_data(wave)
	var quiet := phase == "quiet"
	hud.battle = {"wave": wave + 1, "hq": hq / HQ_STRENGTH, "health": tank.health / tank.strength if tank else soldier.health / 100.0,
		"men": int(next["men"]) if quiet else enemies_left() - tanks, "tanks": int(next["tanks"]) if quiet else tanks}
	hud.can_start = quiet
	hud.news = tr("HOSPITAL_WAIT") % ceili(_nap) if soldier.down else tr(_news) if _news_left > 0.0 else ""


func _score() -> String:
	return tr("END_SCORE") % [wave, knocked, knocked_by_player, gun.shots, naps]


func _record_line() -> String:
	if wave == 0 and _record == 0:
		return ""
	return tr("END_CONJURED") if yard.conjured else tr("END_RECORD") if wave > _record else (tr("MENU_RECORD") % _record).replace("\n", " ")


func _finish() -> void:
	phase = "lost"
	_set_mode("play")
	controls.release()
	controls.hide()
	hud.hide()
	controls.set_process_unhandled_input(false)
	_prompt.hide()
	_end.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_end)
	var panel := PanelContainer.new()
	_end.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	panel.add_child(rows)
	var head := Label.new()
	head.theme_type_variation = &"HeaderLabel"
	head.text = "END_LOST"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(head)
	var words := Label.new()
	words.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.text = _score()
	rows.add_child(words)
	var best := Label.new()
	best.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	best.add_theme_color_override("font_color", Color("ffd15a"))
	best.add_theme_font_size_override("font_size", 30)
	best.text = _record_line()
	best.visible = best.text != ""
	rows.add_child(best)
	for button: Array in [["END_AGAIN", scene_file_path], ["PAUSE_MENU", Game.MAIN_MENU]]:
		var one := Button.new()
		one.text = button[0]
		one.custom_minimum_size = Vector2(340, 64)
		one.pressed.connect(_leave_for.bind(button[1]))
		rows.add_child(one)
		if button[0] == "END_AGAIN":
			one.grab_focus.call_deferred()


func go_back() -> void:
	if phase == "lost":
		_leave_for(Game.MAIN_MENU)
	else:
		super()
