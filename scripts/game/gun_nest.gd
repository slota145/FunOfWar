class_name GunNest
extends FieldGun
## A heavy machine gun behind a ring of sandbags: one man fires, the other one feeds the belt. The player can take over.
## It is found, taken and left like the field gun, but it never moves.

const NEST_TURN := 1.5
const BURST := 9
const PACE := 0.1
const PAUSE := 1.0
const BELT := 220
const SEES := 34.0
const HEAVIER := 0.62
const BAGS := 3.5
## The middle of the gun, and the men behind it on their knees.
const HEAD := Vector3(0, 1.20, -0.28)
const NEST_PLACES: Array[Vector3] = [Vector3(-0.05, 0, 0.42), Vector3(0.55, 0, 0.12)]
const KNEEL := -0.36

## Its sandbags are gone, and so is it.
signal lost(nest: GunNest)

var _left := 0
var _wait := 0.0
var _stray := Vector3.ZERO
var _enemy: PlayerSoldier


func _build() -> void:
	SoldierRig.load_model("sandbags_nest", self)
	SoldierRig.load_model("medium_machine_gun_tripod", self).position = Vector3(0, 0.68, -0.28)
	_barrel = SoldierRig.load_model("medium_machine_gun", self)
	_barrel.position = HEAD
	_shell = Node3D.new()
	add_child(_shell)
	add_child(_load_of_air)


func place(at: Vector3, yaw: float) -> void:
	_yaw = yaw
	# the bags stay where they are while the gun turns, so they are a thing of their own
	var bags: Node3D = get_child(0)
	remove_child(bags)
	position = at
	rotation.y = yaw
	field.add_child(self)
	solid = field.add_solid("prop", bags, at, yaw, Vector3(1.2, 0.5, 1.1))
	solid.strength = BAGS
	solid.set_meta("nest", true)


func full_load() -> int:
	return BELT


func owns(other: Battlefield.Solid) -> bool:
	return other == solid


func roll_to(_at: Vector3, _wanted: float, _ways: PathMap, _first := Vector3.INF) -> bool:
	return false


func can_move() -> bool:
	return false


func is_light() -> bool:
	return true


func spot(i: int) -> Vector3:
	return position + NEST_PLACES[i].rotated(Vector3.UP, rotation.y)


func door() -> Vector3:
	return position + Vector3(0, 0, 1.7).rotated(Vector3.UP, _yaw)


func in_front(at: Vector3) -> bool:
	var p := (at - position).rotated(Vector3.UP, -_yaw)
	return p.z < -0.8 and p.z > -6.0 and absf(p.x) < 1.2


func ready_share() -> float:
	return 1.0 if _left > 0 else clampf(1.0 - _wait / _pause_now(), 0.0, 1.0)


func _pause_now() -> float:
	return PAUSE * (1.0 if crew[1] and crew[0] else 1.7) * (PlayerSoldier.HUNGER if ammo == 0 else 1.0)


func muzzle() -> Transform3D:
	return Transform3D(_barrel.global_basis, _barrel.global_transform * Vector3(0, 0.03, -0.62))


func step(delta: float) -> void:
	_t += delta
	_since += delta
	_wait -= delta
	if not solid in field.solids:
		_fall_apart()
		return
	for i in 2:
		if crew[i] and crew[i].down:
			if crew[i] == player:
				player = null
			crew[i] = null
	if crew[0] == null and crew[1]:  # the other one moves up
		crew[0] = crew[1]
		crew[1] = null
	if crew[0]:
		_serve(delta)
	_barrel.position = HEAD + Vector3(0, 0, 0.035 if _since < 0.05 else 0.0)
	_barrel.rotation.x = _pitch
	_pose_crew()


func _serve(delta: float) -> void:
	_look -= delta
	if player:
		_aim = aim_by_hand
	elif _look <= 0.0 or _enemy and _enemy.down:
		_look = 0.4
		_enemy = _find_man()
	if not player:
		_aim = _enemy.position + Vector3(0, 0.95, 0) if _enemy else Vector3.INF
	if _aim == Vector3.INF:
		_left = 0
		return
	var from := global_position + Vector3(0, HEAD.y, 0)
	var way := _aim + (Vector3.ZERO if player else _stray) - from
	var wanted := atan2(-way.x, -way.z)
	rotation.y = rotate_toward(rotation.y, wanted, NEST_TURN * delta * (2.0 if player else 1.0))
	_pitch = move_toward(_pitch, clampf(atan2(way.y, Vector2(way.x, way.z).length()), -0.35, 0.35), delta * 1.5)
	if _left <= 0 and _wait <= 0.0 and (trigger if player else absf(angle_difference(rotation.y, wanted)) < 0.03):
		_left = BURST
		_shots_heard()
	if _left > 0 and _since >= PACE:
		_fire()


func _shots_heard() -> void:
	Sounds.at(field, "mg_burst", global_position, -3.0)


func _fire() -> void:
	_since = 0.0
	_left -= 1
	shots += 1
	if ammo > 0:
		ammo -= 1
	var barrel := muzzle()
	var ahead := -barrel.basis.z.normalized()
	field.bullet(barrel.origin, barrel.origin + ahead * 30.0, crew[0], crew[0].damage * HEAVIER)
	field.effects.flash(barrel.origin, 2.0)
	if _left % 3 == 0:
		field.effects.throw_case("shell_case", _barrel.global_position, rotation.y, global_basis * Vector3(1.4, 1.5, 0.3), 0.28, "case_small")
	var far := position.distance_to(_aim) if _aim != Vector3.INF else 10.0
	_stray = Vector3(randfn(0.0, far * 0.028), randfn(0.0, far * 0.014), randfn(0.0, far * 0.028))
	if _left <= 0:
		_wait = _pause_now()


func _find_man() -> PlayerSoldier:
	var from := global_position + Vector3(0, HEAD.y + 0.05, 0)
	var near: Array[PlayerSoldier] = []
	for one in field.people:
		if one.side != side and not one.down and one.position.distance_squared_to(position) < SEES * SEES:
			near.append(one)
	near.sort_custom(func(a: PlayerSoldier, b: PlayerSoldier) -> bool:
		return a.position.distance_squared_to(position) < b.position.distance_squared_to(position))
	for one: PlayerSoldier in near.slice(0, 4):
		var to := one.position + Vector3(0, 1.05, 0)
		var hit := field.cast(from + (to - from).normalized() * 0.9, to, solid.node)
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(to) < 0.5:
			return one
	return null


func _fall_apart() -> void:
	field.effects.burst("smoke", position + Vector3.UP * 0.6, Vector3.UP, Color(0.7, 0.66, 0.55, 0.8))
	for i in 2:
		release(i)
	lost.emit(self)
	queue_free()


## Lets one of the two go.
func release(i: int) -> void:
	var man := crew[i]
	if man == null:
		return
	crew[i] = null
	if man == player:
		player = null
	man.lift = 0.0
	man.rig.position.y = 0.0
	if not man.down:
		var out := door()
		man.position = Vector3(out.x + (i - 0.5) * 0.6, field.floor_at(out.x, out.z, position.y), out.z)


func leave() -> void:
	release(0)
	super()


func _pose_crew() -> void:
	for i in 2:
		if crew[i] == null:
			continue
		var man := crew[i]
		var at := spot(i)
		man.position = Vector3(at.x, field.floor_at(at.x, at.z, position.y), at.z)
		man.rotation.y = rotation.y + (0.0 if i == 0 else 0.9)
		man.lift = KNEEL
		man.rig.position.y = KNEEL
		if i == 0:
			var shake := 0.012 * sin(_t * 90.0) if _since < 0.12 else 0.0
			var left := man.rig.global_transform.affine_inverse() * (_barrel.global_transform * Vector3(-0.05, -0.02, 0.40 + shake))
			var right := man.rig.global_transform.affine_inverse() * (_barrel.global_transform * Vector3(0.05, -0.02, 0.40 + shake))
			man.rig.pose_work(0.18, 0.0, left, right)
		else:
			var feed := 0.03 * sin(_t * 22.0) if _since < 0.15 else 0.0
			var box := man.rig.global_transform.affine_inverse() * (_barrel.global_transform * Vector3(0.16, 0.02 + feed, 0.02))
			man.rig.pose_work(0.3, 0.0, box + Vector3(-0.08, -0.05, 0), box + Vector3(0.10, -0.10, 0))
