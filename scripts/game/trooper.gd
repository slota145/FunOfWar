class_name Trooper
extends RefCounted
## The head of a soldier in a battle. Ours hold a place behind cover; theirs cross the bridge, stop to shoot,
## and go for the headquarters. What they see and hit depends on real lines through the voxels, so a trench
## or a wall of bags helps just as much as it covers.

const SEES := 27.0
## Metres by which shots stray for each metre of the way.
const STRAY_OURS := 0.042
const STRAY_THEIRS := 0.0448
## Ours in a trench rest the rifle on its bank and stray less.
const RESTED := 0.7
## Room that people keep between each other.
const APART := 0.7
const LAUNCHER_SEES := 32.0
## Seconds without getting on before something in the way is torn down, and before he gives up and runs home.
## So many times he looks for another way before somebody helps him.
const HELP_AFTER := 3
const PATIENCE := 3.5
const DESPAIR := 40.0

var body: PlayerSoldier
var field: Battlefield
var ways: PathMap
## Ours: where he stands. Theirs: the headquarters.
var post := Vector3.INF
## Theirs: the thing to shoot at once they are there.
var prey: Battlefield.Solid
## Points on the way that he passes first (theirs).
var stages: Array[Vector3] = []
var target: PlayerSoldier
## Tanks of the other side, for those with a rocket launcher.
var tanks: Array[Tank] = []
var _big_target: Tank
var _toss := 2.0
## He wants to be gone from the field (stuck for good).
var gave_up := false
var _look := 0.0
var _sees_prey := false
var _pause := 1.0
var _stray := Vector3.ZERO
var _way := PackedVector3Array()
var _goal := Vector3.INF
var _bout := 0
var _march := 0.0
var _stuck := 0.0
var _helped := {}
var _lost := 0.0
var _nearest := 1000.0
## Where he was when he last got on properly.
var _mark := Vector3.INF
var _aim := Vector3.ZERO


func _init(man: PlayerSoldier, map: PathMap) -> void:
	body = man
	field = man.field
	ways = map
	_look = randf()
	_march = randf_range(1.0, 4.0)


func step(delta: float) -> void:
	_look -= delta
	_pause -= delta
	_toss -= delta
	if _look <= 0.0:
		_look = randf_range(0.45, 0.8)
		_look_around()
	if body.side > 0:
		_hold(delta)
	else:
		_attack(delta)


# --- ours ---

func _hold(delta: float) -> void:
	var far := _flat(post - body.position).length() if post != Vector3.INF else 0.0
	if far > 0.45 and (target == null or body.position.distance_to(target.position) > 7.0):
		_walk(delta, post)
	else:
		_way.clear()
		if _big_target == null:
			_toss_grenade()
		_stand(delta)


## Into a group, or at somebody who came near; never at his own feet.
func _toss_grenade() -> void:
	if body.grenades <= 0 or _toss > 0.0 or target == null:
		return
	var far := body.position.distance_to(target.position)
	if far < 5.5 or far > PlayerSoldier.THROW - 1.0:
		return
	_toss = 1.0
	var together := field.people.filter(func(m: PlayerSoldier) -> bool:
		return m.side != body.side and not m.down and m.position.distance_squared_to(target.position) < 6.0).size()
	if together >= 2 or far < 9.0:
		body.always_aims = false
		if body.throw_grenade(target.position + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))):
			_toss = randf_range(6.0, 11.0)


# --- theirs ---

func _attack(delta: float) -> void:
	var near := target != null and body.position.distance_to(target.position) < 10.0
	if _bout > 0 and target or near:
		_stand(delta)
		return
	if _sees_prey and prey:
		target = null
		_shoot_at(delta, prey.at + Vector3(0, 1.1, 0))
		return
	_lost += delta
	if _mark == Vector3.INF or _flat(_mark - body.position).length() > 2.0:
		_mark = body.position
		_lost = 0.0
	gave_up = _lost > DESPAIR
	_march -= delta
	if _march <= 0.0 and target:
		_bout = randi_range(1, 3)
		_march = randf_range(2.5, 5.5)
		return
	if not stages.is_empty() and _flat(stages[0] - body.position).length() < 1.6:
		stages.pop_front()
		_way.clear()
	_walk(delta, stages[0] if not stages.is_empty() else post)


# --- seeing and shooting ---

func _look_around() -> void:
	target = null
	var near: Array[PlayerSoldier] = []
	for one in field.people:
		if one.side != body.side and not one.down and one.position.distance_squared_to(body.position) < SEES * SEES:
			near.append(one)
	near.sort_custom(func(a: PlayerSoldier, b: PlayerSoldier) -> bool:
		return a.position.distance_squared_to(body.position) < b.position.distance_squared_to(body.position))
	for one: PlayerSoldier in near.slice(0, 3):
		var spot := _spot_on(one)
		if spot != Vector3.INF:
			target = one
			_aim = spot - one.position
			break
	_big_target = _tank_in_sight() if "launcher" in body.kit else null
	_sees_prey = false
	if prey and _flat(prey.at - body.position).length() < 15.0:
		var hit := field.cast(eye(prey.at), prey.at + Vector3(0, 1.1, 0))
		_sees_prey = hit.get("solid") == prey


func _tank_in_sight() -> Tank:
	for one in tanks:
		if one.wrecked or one.position.distance_to(body.position) > LAUNCHER_SEES:
			continue
		var to := one.position + Vector3(0, 1.2, 0)
		var hit := field.cast(eye(to), to)
		if hit.is_empty() or hit.get("node") == one:
			return one
	return null


## Where his rifle is when he shoots this way.
func eye(to: Vector3) -> Vector3:
	return body.position + Vector3(0, 1.27 + body.needed_lift(to - body.position), 0)


## The chest if it can be seen, else the head, else INF.
func _spot_on(one: PlayerSoldier) -> Vector3:
	var from := eye(one.position)
	for high: float in [1.05, 1.5]:
		var to := one.position + Vector3(0, high + one.lift, 0)
		var hit := field.cast(from, to)
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(from) > from.distance_to(to) - 0.5:
			return to
	return Vector3.INF


func _stand(delta: float) -> void:
	if target and target.down:
		target = null
		_look = minf(_look, 0.15)
	if _big_target and _big_target.wrecked:
		_big_target = null
	if _big_target:
		body.take_gun("launcher")
		_shoot_at(delta, _big_target.position + Vector3(0, 1.2, 0))
		return
	if body.gun == "launcher":
		body.take_gun(body.main_gun())
	if target:
		_shoot_at(delta, target.position + _aim)
	else:
		body.always_aims = false
		body.ducks = false
		body.step(delta, Vector3.ZERO, body.position - body.basis.z * 5.0 + Vector3(0, 1.35, 0), false)


func _shoot_at(delta: float, at: Vector3) -> void:
	# up a moment before the shot, down again after it
	body.always_aims = _pause < 0.45 or not body.has_paused()
	body.ducks = body.side > 0
	var up := absf(body.lift - body.needed_lift(at - body.position)) < 0.05
	var ready := _pause <= 0.0 and body.ready_share() >= 1.0 and up
	var before := body.fired
	body.step(delta, Vector3.ZERO, at + _stray, ready)
	if body.fired > before:
		if body.has_paused():
			_bout -= 1
			_pause = body.reload() + randf_range(0.3, 1.8)
		var wide := body.position.distance_to(at) * (STRAY_OURS if body.side > 0 else STRAY_THEIRS) * float(PlayerSoldier.GUNS[body.gun]["stray"])
		if body.side > 0 and field.terrain.change_at(body.position.x, body.position.z) < -0.4:
			wide *= RESTED
		_stray = Vector3(randfn(0.0, wide), randfn(0.0, wide * 0.6), randfn(0.0, wide))


# --- walking ---

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func is_stuck() -> bool:
	return _stuck > 0.6 or not _helped.is_empty()


func _walk(delta: float, to: Vector3) -> void:
	if _way.is_empty() or _goal.distance_to(to) > 0.5:
		_goal = to
		_way = ways.find(body.position, to)
		_way.append(to)
		_nearest = 1000.0
	while _way.size() > 1 and _flat(_way[0] - body.position).length() < 0.4:
		_way.remove_at(0)
	body.always_aims = false
	var by := _flat(_way[0] - body.position)
	body.step(delta, by.normalized() if by.length() > 0.05 else Vector3.ZERO, _way[0], false)
	var left := by.length() + _way.size() * PathMap.CELL
	if left < _nearest - 0.2:
		_nearest = left
		_stuck = 0.0
		return
	_stuck += delta
	if _stuck > PATIENCE:
		_stuck = 0.0
		if body.side > 0:
			_helped = help_on(body, _way, _helped)
		_way.clear()
		if body.side < 0:
			_tear_down()


## Whoever has got nowhere for a while is helped to the next point of his way that has room: {"at", "times"}.
static func help_on(man: PlayerSoldier, way: PackedVector3Array, before: Dictionary) -> Dictionary:
	if before.is_empty() or _flat(before["at"] - man.position).length() > 0.8:
		return {"at": man.position, "times": 1}
	if int(before["times"]) < HELP_AFTER:
		return {"at": man.position, "times": int(before["times"]) + 1}
	for point in way.slice(0, 6):
		var place := Vector3(point.x, man.field.floor_at(point.x, point.z, man.position.y, PlayerSoldier.CLIMB), point.z)
		if _flat(place - man.position).length() > 0.3 and man.field.has_room(place):
			man.pull_to(place)
			break
	return {}


## Bags or wire that close the whole way are pulled apart.
func _tear_down() -> void:
	var best: Battlefield.Solid = null
	var nearest := 1.6
	for solid in field.solids:
		if solid.fallen or solid.kind != "wire" and solid.strength <= 0.0:
			continue
		var p := solid.to_own(body.position)
		var far := Vector2(maxf(absf(p.x) - solid.half.x, 0.0), maxf(absf(p.z) - solid.half.z, 0.0)).length()
		if far < nearest:
			nearest = far
			best = solid
	if best and best.kind == "wire":
		field.knock_down(best, body.position)
	elif best:
		field.break_up(best)
