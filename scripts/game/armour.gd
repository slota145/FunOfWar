class_name Armour
extends RefCounted
## Our tanks and the helpers who drive them: they run to them when the whistle blows, hold a place by the bridge,
## and go back to their work when it is over.

const FREE_SEAT := 4.0
const SEES := 46.0
## Room that a tank needs around the middle of its place, and between two of them.
const ROOM := 3.0
const APART := 6.5

var field: Battlefield
var tanks: Array[Tank]
var enemy_tanks: Array[Tank]
var ways: PathMap
## (point) -> whether no tank may stand there.
var keep_off: Callable
## What they look at from their places.
var goals := PackedVector3Array()
var _minds := {}
var _look_in := 0.0


func _init(on: Battlefield, ours: Array[Tank], theirs: Array[Tank], map: PathMap) -> void:
	field = on
	tanks = ours
	enemy_tanks = theirs
	ways = map


## [param players]: the tank that the player drives, or null. [param free]: helpers who may drive.
func step(delta: float, fighting: bool, players: Tank, free: Array[Helper]) -> void:
	_look_in -= delta
	var looks := _look_in <= 0.0
	if looks:
		_look_in = 0.7
	for one in tanks:
		if not one.enlisted:
			continue
		var called := fighting or not _is_home(one)
		one.tend(delta, fighting and one.driver == null and one != players and one.crew == null)
		if one.wrecked or one == players or one.leaving > 0.0:
			continue
		if looks and called and one.driver == null and one.left_alone > FREE_SEAT:
			_find_driver(one, free)
		if one.driver and one.driver.at_wheel:
			_lead(one, delta, fighting)
			if not called and one.driver.at_wheel:
				one.driver.leave_machine()
		elif one.driver and not called:
			one.driver.leave_machine()


func forget(one: Tank) -> void:
	_minds.erase(one)


func _mind(one: Tank) -> Dictionary:
	if not _minds.has(one):
		_minds[one] = {"post": Vector3.INF, "way": PackedVector3Array(), "look": 0.0, "aim": Vector3.INF, "stuck": 0.0, "back": 0.0, "tries": 0}
	return _minds[one]


## The player may have parked it anywhere: in peace it stays there until the next wave.
func left_by_player(one: Tank) -> void:
	var mind := _mind(one)
	mind["post"] = one.position
	mind["way"] = PackedVector3Array()


## Before a wave: whoever stands somewhere in the rear looks for a better place.
func muster() -> void:
	for one in tanks:
		var mind := _mind(one)
		if one.position.z > 25.0:
			mind["post"] = Vector3.INF


func _is_home(one: Tank) -> bool:
	var mind := _mind(one)
	return mind["post"] != Vector3.INF and Machine.flat_far(mind["post"], one.position) < 2.0


func _find_driver(one: Tank, free: Array[Helper]) -> void:
	var best: Helper = null
	for helper in free:
		if helper.machine == null and (best == null or helper.body.position.distance_to(one.position) < best.body.position.distance_to(one.position)):
			best = helper
	if best:
		best.take_machine(one)


# --- places ---

## The best free place near the bridge with a view of it.
func _choose_post(one: Tank) -> Vector3:
	var best := Vector3.INF
	var most := 0.0
	for x in range(-15, 16, 3):
		for z in range(10, 23, 3):
			var at := Vector3(x, 0, z)
			if not _is_free(at, one):
				continue
			at.y = field.terrain.height_at(at.x, at.z)
			var worth := 3.0 - at.distance_to(Vector3(0, at.y, 11)) * 0.06 - Machine.flat_far(at, one.position) * 0.01
			for goal in goals:
				var hit := field.cast(at + Vector3.UP * 2.1, goal, one)
				if hit.is_empty() or (hit["position"] as Vector3).distance_to(goal) < 2.0:
					worth += 1.5
			if worth > most and _way_to(one, at).size() > 0:
				most = worth
				best = at
	return best if best != Vector3.INF else one.position


func _is_free(at: Vector3, one: Tank) -> bool:
	if keep_off.is_valid() and keep_off.call(at):
		return false
	for other in tanks:
		if other != one and not other.wrecked and (Machine.flat_far(other.position, at) < APART or Machine.flat_far(_mind(other)["post"], at) < APART):
			return false
	for i in 9:
		var p := at if i == 8 else at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0) * (ROOM - 0.4)
		if field.is_deep(p.x, p.z) or field.terrain.change_at(p.x, p.z) < -0.3 or field.blocked(p.x, p.z, field.terrain.height_at(p.x, p.z)):
			return false
	for solid in field.solids_near(at, ROOM + 3.0):
		if solid.node != one and not solid.fallen and solid.kind != "tree" and solid.holds(Vector3(at.x, solid.at.y + 0.1, at.z), ROOM):
			return false
	return true


func _way_to(one: Tank, at: Vector3) -> PackedVector3Array:
	var way := ways.find(one.position, at)
	return way if not way.is_empty() and Machine.flat_far(way[-1], at) < 1.6 or Machine.flat_far(one.position, at) < 2.0 else PackedVector3Array()


# --- driving ---

func _lead(one: Tank, delta: float, fighting: bool) -> void:
	var mind := _mind(one)
	mind["look"] = float(mind["look"]) - delta
	if float(mind["look"]) <= 0.0:
		mind["aim"] = _target(one) if fighting else Vector3.INF
		mind["look"] = 1.6 if mind["aim"] != Vector3.INF else 0.6
	if mind["post"] == Vector3.INF:
		mind["post"] = _choose_post(one)
		mind["way"] = _way_to(one, mind["post"])
		mind["tries"] = 0
	var aim: Vector3 = mind["aim"]
	var way: PackedVector3Array = mind["way"]
	var throttle := 0.0
	var steer := 0.0
	while not way.is_empty() and Machine.flat_far(way[0], one.position) < (1.0 if way.size() == 1 else 1.8):
		way.remove_at(0)
	mind["way"] = way
	mind["back"] = float(mind["back"]) - delta
	var ahead := -one.basis.z
	if float(mind["back"]) > 0.0:
		throttle = -0.5
	elif not way.is_empty():
		var to := way[0] - one.position
		to.y = 0.0
		var off := ahead.signed_angle_to(to, Vector3.UP)
		steer = clampf(-off * 2.0, -1.0, 1.0)
		throttle = clampf(1.2 - absf(off), 0.0, 1.0) * (0.35 if aim != Vector3.INF else 0.75)
		var nose := one.position + ahead * 3.9
		if throttle > 0.0 and field.people.any(func(m: PlayerSoldier) -> bool: return m.side > 0 and not m.down and Machine.flat_far(m.position, nose) < 1.6):
			throttle = 0.0
			mind["stuck"] = float(mind["stuck"]) + delta * 0.4
		elif absf(one.speed) < 0.1 and throttle > 0.1:
			mind["stuck"] = float(mind["stuck"]) + delta
		else:
			mind["stuck"] = 0.0
		if float(mind["stuck"]) > 1.8:
			mind["stuck"] = 0.0
			mind["back"] = 1.1
			mind["tries"] = int(mind["tries"]) + 1
			mind["way"] = _way_to(one, mind["post"])
			if int(mind["tries"]) > 4 or (mind["way"] as PackedVector3Array).is_empty():  # then here
				mind["post"] = one.position
				mind["way"] = PackedVector3Array()
	else:
		if Machine.flat_far(mind["post"], one.position) > 2.0:
			mind["post"] = one.position
		var off := ahead.signed_angle_to(Vector3(-one.position.x * 0.5, 0, -one.position.z - 4.0), Vector3.UP)
		if absf(off) > 0.12:
			steer = clampf(-off * 1.5, -0.6, 0.6)
	one.mood = "MOOD_TANK_FIGHT" if aim != Vector3.INF else "MOOD_TANK"
	one.step(delta, throttle, steer, aim if aim != Vector3.INF else one.position + ahead * 14.0 + Vector3.UP, aim != Vector3.INF)


## Tanks first, then the thickest of the crowd; only what the shell can really reach.
func _target(one: Tank) -> Vector3:
	var from := one.position + Vector3(0, 2.1, 0)
	var nearest := SEES
	var best := Vector3.INF
	for tank in enemy_tanks:
		var at := tank.position + Vector3(0, 1.3, 0)
		if not tank.wrecked and from.distance_to(at) < nearest and _reaches(one, from, at, tank):
			nearest = from.distance_to(at)
			best = at
	if best != Vector3.INF:
		return best
	var tried := 0
	var most := 0
	for man in field.people:
		var far := man.position.distance_to(one.position)
		if man.side >= 0 or man.down or far > SEES or far < 7.0 or tried >= 6:
			continue
		tried += 1
		var count := field.people.filter(func(m: PlayerSoldier) -> bool:
			return m.side < 0 and not m.down and m.position.distance_squared_to(man.position) < 6.0).size()
		if count > most and _reaches(one, from, man.position + Vector3(0, 0.6, 0), null):
			most = count
			best = man.position + Vector3(0, 0.6, 0)
	return best


func _reaches(one: Tank, from: Vector3, to: Vector3, node: Node3D) -> bool:
	var hit := field.cast(from, to, one)
	return hit.is_empty() or node != null and hit.get("node") == node or (hit["position"] as Vector3).distance_to(to) < 0.9
