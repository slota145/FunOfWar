class_name FieldGun
extends Node3D
## A gun with a crew of two: the loader brings a shell from the crates and pushes it in, the gunner aims and fires,
## the case flies out. One man alone does both jobs slowly; without a crew the gun waits for new people.
## The player can take the gunner's place, and the crew can push the whole gun to another place.

const TURN := 0.32
## The player is in more of a hurry.
const TURN_BY_HAND := 0.95
## How far the crew can turn it to each side: all around, but slowly.
const WIDEST := PI
## Seconds of rest before the next shell is fetched.
const BREATH := 4.0
const BREATH_BY_HAND := 0.8
## Walls of bags as near as this do not stop its shells; those right in front of the barrel are built lower.
const OVER_BAGS := 14.0
const EMBRASURE := 3.8
const LOW_BAGS := 0.66
## Metres a second and radians a second on wheels, with two men.
const ROLL := 1.15
const ROLL_TURN := 1.1
const PUSHING: Array[Vector3] = [Vector3(-0.42, 0, 0.72), Vector3(0.42, 0, 0.72)]
const KICK := 0.7
const LOAD := 14
const WHEEL := Vector3(-0.265, 0.80, 0.17)

## Other guns have other numbers. How far and how near it shoots; seconds of bringing and pushing in a shell.
var reach := 46.0
var nearest := 9.0
var loaded := 3.3
## Own space, the barrel along -Z: gunner, loader, crates, the breech, the hinge and the end of the barrel, and its size.
var places: Array[Vector3] = [Vector3(-0.52, 0, 0.65), Vector3(0.62, 0, 0.85)]
var crates := Vector3(1.35, 0, 1.9)
var breech := Vector3(0, 0.88, 0.18)
var axis := Vector3(0, 0.88, 0)
var muzzle_z := -2.3
var half := Vector3(0.95, 0.6, 0.55)
var power := VoxelBuilding.SHELL
var crater := 1.1

var field: Battlefield
var solid: Battlefield.Solid
var side := 1
## Gunner and loader; null: nobody.
var crew: Array[PlayerSoldier] = [null, null]
var tanks: Array[Tank] = []
var boats: Array[LandingCraft] = []
var shots := 0
## Rounds beside it; -1: they never run out.
var ammo := -1
## The player while he is the gunner, or null; what he aims at and whether he wants to fire.
var player: PlayerSoldier
var aim_by_hand := Vector3.INF
var trigger := false
## On its way to another place.
var rolling := false
var _yaw := 0.0
var _off := 0.0
var _pitch := 0.0
var _load := 0.0
var _since := 100.0
var _look := 0.0
var _aim := Vector3.INF
var _t := 0.0
## What the hands of pushing men rest on.
var _load_of_air := Node3D.new()
var _barrel: Node3D
var _shell: Node3D
var _crates: Battlefield.Solid
var _way := PackedVector3Array()
var _goal_yaw := 0.0
## Bags that were made lower for the barrel -> their own height (half of it).
var _lowered := {}
var _bags_in := 0.0


func _init(on: Battlefield) -> void:
	field = on
	_build()


func _build() -> void:
	SoldierRig.load_model("gun_carriage", self)
	_barrel = SoldierRig.load_model("gun_barrel", self)
	_shell = SoldierRig.load_model("shell", self)
	_shell.hide()
	add_child(_load_of_air)


func place(at: Vector3, yaw: float) -> void:
	_yaw = yaw
	solid = field.add_solid("prop", self, at, yaw, half)
	_crates = field.add_solid("prop", SoldierRig.load_model("ammo_crate", field), _crate_place(), yaw + 0.4, Vector3(0.45, 0.2, 0.3))


func full_load() -> int:
	return LOAD


## Where its place faces, whatever it aims at.
func home_yaw() -> float:
	return _yaw


func owns(other: Battlefield.Solid) -> bool:
	return other == solid or other == _crates


func _crate_place() -> Vector3:
	var at := position + (crates + Vector3(0.35, 0, 0.3)).rotated(Vector3.UP, _yaw)
	return Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)


# --- another place ---

## Whether it can be pushed to another place.
func can_move() -> bool:
	return true


## A small one that is carried to its place: riflemen and helpers serve it like a machine gun.
func is_light() -> bool:
	return false


## Whether it needs people now.
func wants_crew() -> bool:
	return true


## Lets one of the two go.
func release(i: int) -> void:
	if crew[i] and crew[i] == player:
		player = null
	crew[i] = null


## The crew pushes the gun there. False if there is no way. [param first]: straight to this point before anything else.
func roll_to(at: Vector3, yaw: float, ways: PathMap, first := Vector3.INF) -> bool:
	solid.fallen = true  # it is not in its own way
	_crates.fallen = true
	ways.forget()
	_way = ways.find(position if first == Vector3.INF else first, at)
	var last := _way[-1] if not _way.is_empty() else position
	if Vector2(last.x - at.x, last.z - at.z).length() > 1.6:
		solid.fallen = rolling
		_crates.fallen = rolling
		_way.clear()
		return false
	_way.append(at)
	if first != Vector3.INF:
		_way.insert(0, first)
	_goal_yaw = yaw
	rolling = true
	_shell.hide()
	return true


func _roll(delta: float, men: int) -> void:
	var share := 1.0 if men == 2 else 0.55
	while _way.size() > 1 and Vector2(_way[0].x - position.x, _way[0].z - position.z).length() < 0.5:
		_way.remove_at(0)
	var by := Vector3.ZERO
	if not _way.is_empty():
		by = _way[0] - position
		by.y = 0.0
	var wanted := atan2(-by.x, -by.z) if by.length() > 0.05 else _goal_yaw
	var off := angle_difference(rotation.y, wanted)
	rotation.y += clampf(off, -ROLL_TURN * share * delta, ROLL_TURN * share * delta)
	var going := by.length() > 0.05 and absf(off) < 0.5
	if going:
		position += by.limit_length(ROLL * share * delta)
	elif by.length() <= 0.05:
		_way.clear()
	position.y = move_toward(position.y, field.floor_at(position.x, position.z, position.y), delta * 1.5)
	_pitch = move_toward(_pitch, 0.0, delta * 0.3)
	_crates.node.position = to_global(Vector3(0, 0.62, 0.75))
	_crates.node.rotation.y = rotation.y
	if _way.is_empty() and absf(angle_difference(rotation.y, _goal_yaw)) < 0.01:
		rolling = false
		_yaw = _goal_yaw
		_off = 0.0
		solid.at = position
		solid.yaw = _yaw
		solid.fallen = false
		_crates.at = _crate_place()
		_crates.yaw = _yaw + 0.4
		_crates.node.position = _crates.at
		_crates.node.rotation.y = _crates.yaw
		_crates.fallen = false
		_bags_in = 0.0
		Sounds.at(field, "crate_drop", position, -4.0)
	for i in 2:
		if crew[i]:
			var man := _stand(i, PUSHING[i], PUSHING[i] + Vector3.FORWARD)
			man.rig.pose_carry(_t, _load_of_air, going)


## Bags in the way of the barrel become an embrasure, and grow again when the gun is gone.
func _make_embrasure() -> void:
	for bags: Battlefield.Solid in field.solids:
		if bags.strength <= 0.0:
			continue
		var p := (bags.at - position).rotated(Vector3.UP, -rotation.y)
		var low := not rolling and p.z < 0.5 and Vector2(p.x, p.z).length() < EMBRASURE
		if low == _lowered.has(bags):
			continue
		if low:
			_lowered[bags] = bags.half.y
			bags.half.y *= LOW_BAGS
			bags.node.scale.y = LOW_BAGS
		else:
			bags.half.y = _lowered[bags]
			bags.node.scale.y = 1.0
			_lowered.erase(bags)


# --- the crew ---

## The player takes the place of the gunner, who loads from now on if nobody else does.
func take_over(man: PlayerSoldier) -> void:
	var before := crew[0]
	crew[0] = man
	player = man
	trigger = false
	aim_by_hand = Vector3.INF
	if before and crew[1] == null:
		crew[1] = before


func leave() -> void:
	if player and crew[0] == player:
		crew[0] = null
	player = null
	trigger = false


## A place at the gun without a man, or -1.
func free_place() -> int:
	for i in 2:
		if crew[i] == null or crew[i].down:
			return i
	return -1


## Whether someone who stands there has the barrel at his back (or the gun over his toes).
func in_front(at: Vector3) -> bool:
	var p := (at - position).rotated(Vector3.UP, -(_goal_yaw if rolling else _yaw))
	return p.z < 2.4 and p.z > -9.0 and absf(p.x) < 1.3 + maxf(0.0, -p.z) * 0.12


## Where the gunner steps back to.
func door() -> Vector3:
	return to_global(places[0] + Vector3(-0.5, 0, 0.8))


func has_crew() -> bool:
	return crew.any(func(m: PlayerSoldier) -> bool: return m != null and not m.down)


func spot(i: int) -> Vector3:
	return to_global(places[i])


func ready_share() -> float:
	return clampf(_load / loaded, 0.0, 1.0)


func step(delta: float) -> void:
	_t += delta
	_since += delta
	for i in 2:
		if crew[i] and crew[i].down:
			if crew[i] == player:
				player = null
			crew[i] = null
	_bags_in -= delta
	if _bags_in <= 0.0:
		_bags_in = 0.7
		_make_embrasure()
	var men := crew.filter(func(m: PlayerSoldier) -> bool: return m != null).size()
	if rolling:
		if men > 0:
			_roll(delta, men)
		_show_barrel(0.0)
		return
	if men > 0:
		if _since > (BREATH_BY_HAND if player else BREATH) * (PlayerSoldier.HUNGER if ammo == 0 else 1.0):
			_load = minf(_load + delta * (1.0 if men == 2 else 0.5), loaded)
		_look -= delta
		if player:
			_aim = aim_by_hand
		elif _look <= 0.0:
			_look = 0.5
			_aim = _find()
		_turn(delta)
	_show_barrel(0.4 * maxf(0.0, 1.0 - _since / KICK) if _since < KICK else 0.0)
	_pose_crew()


func _show_barrel(recoil: float) -> void:
	_barrel.position = axis + Vector3(0, 0, recoil)
	_barrel.rotation.x = _pitch


func _turn(delta: float) -> void:
	if _aim == Vector3.INF:
		return
	var way := _aim - global_position
	var wanted := clampf(angle_difference(_yaw, atan2(-way.x, -way.z)), -WIDEST, WIDEST)
	_off = move_toward(_off, wanted, (TURN_BY_HAND if player else TURN) * delta)
	rotation.y = _yaw + _off
	solid.yaw = rotation.y
	_pitch = move_toward(_pitch, clampf(atan2(way.y - axis.y, Vector2(way.x, way.z).length()), -0.3, 0.3), delta * (0.8 if player else 0.3))
	if _load >= loaded and (trigger if player else absf(_off - wanted) < 0.012):
		_fire()


## Tanks first, then whoever is far enough; only what the shell can really reach.
func _find() -> Vector3:
	var from := to_global(axis + Vector3(0, 0, muzzle_z + 0.3))
	for tank in tanks:
		if not tank.wrecked and _reaches(from, tank.position + Vector3(0, 1.2, 0), tank):
			return tank.position + Vector3(0, 1.2, 0)
	for boat in boats:
		if boat.is_loaded() and _reaches(from, boat.hull(), boat):
			return boat.hull()
	var best := Vector3.INF
	var most := 0
	var tried := 0
	for one in field.people:
		if one.side == side or one.down or tried >= 6:
			continue
		tried += 1
		# where most of them stand together
		var count := field.people.filter(func(m: PlayerSoldier) -> bool:
			return m.side != side and not m.down and m.position.distance_squared_to(one.position) < 6.0).size()
		if count > most and _reaches(from, one.position + Vector3(0, 0.6, 0), null):
			most = count
			best = one.position + Vector3(0, 0.6, 0)
	return best


func _reaches(from: Vector3, to: Vector3, node: Node3D) -> bool:
	var far := from.distance_to(to)
	var way := to - global_position
	if far > reach or far < (nearest if node == null else 4.0) or absf(angle_difference(_yaw, atan2(-way.x, -way.z))) > WIDEST:
		return false
	var hit := field.cast(from, to, self, false, position)
	return hit.is_empty() or hit.get("node") == node and node != null or (hit["position"] as Vector3).distance_to(to) < 0.8


## From the muzzle straight ahead, for the line of fire.
func muzzle() -> Transform3D:
	return Transform3D(_barrel.global_basis, _barrel.global_transform * Vector3(0, 0, muzzle_z))


func _fire() -> void:
	_load = 0.0
	_since = 0.0
	shots += 1
	if ammo > 0:
		ammo -= 1
	var from := muzzle().origin
	var way := -_barrel.global_basis.z.normalized()
	field.shell(from, way, power, crater, self, side, player)
	field.effects.flash(from)
	field.effects.burst("smoke", from, way)
	field.shaken.emit(position, 0.6)
	Sounds.at(field, "cannon_shot", from, -1.0)
	_throw_case()


func _throw_case() -> void:
	field.effects.throw_case("shell_case", _barrel.global_transform * Vector3(0, 0, 0.35), rotation.y,
		global_basis * Vector3(randf_range(-0.8, 0.2), randf_range(1.8, 2.6), randf_range(1.7, 2.6)))


func _stand(i: int, own: Vector3, look: Vector3) -> PlayerSoldier:
	var man := crew[i]
	var at := to_global(own)
	man.position = Vector3(at.x, field.floor_at(at.x, at.z, global_position.y), at.z)
	var way := global_basis * (look - own)
	man.rotation.y = atan2(-way.x, -way.z)
	man.rig.position.y = 0.0
	man.lift = 0.0
	return man


func _pose_gunner() -> void:
	var gunner := _stand(0, places[0], places[0] + Vector3(0, 0, -9))
	var wheel := gunner.to_local(to_global(WHEEL))
	var turning := Vector3(0, cos(_t * 5.0), sin(_t * 5.0)) * 0.07
	gunner.rig.pose_work(0.42, 0.0, Vector3(-0.10, 0.86, -0.42), wheel + turning + Vector3(0, 0, 0.12 if _since < 0.2 else 0.0))


## The same moves as in the main menu, driven by how far the loading is.
func _pose_crew() -> void:
	var loader := 1 if crew[1] else 0
	_shell.hide()
	if crew[0]:
		_pose_gunner()
	if crew[loader] == null:
		return
	if loader == 0 and _load >= loaded:
		return
	var now := _load * 3.3 / loaded
	var to_crates := smoothstep(0.0, 0.7, now) * (1.0 - smoothstep(1.8, 2.4, now))
	var man := crew[loader]
	_stand(loader, places[loader], breech + Vector3(0, 0, 0.17))
	var to_box := global_basis * (crates - places[loader])
	man.rotation.y = lerp_angle(man.rotation.y, atan2(-to_box.x, -to_box.z), to_crates)
	var bend := smoothstep(0.6, 1.2, now) * (1.0 - smoothstep(1.3, 1.8, now)) * 0.9
	var push := smoothstep(2.5, 3.0, now) * (1.0 - smoothstep(3.1, 3.3, now))
	var ears := maxf(smoothstep(3.1, 3.3, now), 1.0 - smoothstep(0.3, 0.7, _since))
	var held := to_local(man.to_global(Vector3(0, 1.0 - bend * 0.45, -0.40 - bend * 0.12)))
	_shell.position = held.lerp(breech, push)
	_shell.visible = now > 1.25 and now < 3.0
	var hands: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		var at := man.to_local(to_global(_shell.position + Vector3(0, -0.03, 0.12))) + Vector3(0.05 * x, 0, 0)
		if not _shell.visible:
			at = Vector3(0.22 * x, 0.95 - bend * 0.4, -0.36)
		hands.append(at.lerp(Vector3(0.25 * x, 1.47, -0.03), ears))
	man.rig.pose_work(bend + push * 0.45 + ears * 0.12, 0.0, hands[0], hands[1])
