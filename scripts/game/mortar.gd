class_name Mortar
extends FieldGun
## A tube on a plate: it throws its bombs high over walls and heads onto whoever stands in the open, but never near.
## One man aims, the other one drops the bombs in. It needs no view of the enemy, so it is happy deep in a pit.

const MOST := 60.0
const LEAST := 12.0
const BOMBS := 24
const BALL := Vector3(0, 0.10, 0)
const TUBE := 0.83
## Radians up: steeper for near places.
const FLAT := 0.92
const STEEP := 1.08
const SPREAD := 0.03
const SAFE := 5.0
const BLAST := 1.35
const KNEEL := -0.36
const BURN := 0.7


func _build() -> void:
	reach = MOST
	nearest = LEAST
	loaded = 2.6
	places = [Vector3(-0.62, 0, 0.12), Vector3(0.62, 0, 0.05)]
	crates = Vector3(0.75, 0, 0.75)
	half = Vector3(0.3, 0.3, 0.35)
	crater = BLAST
	SoldierRig.load_model("mortar_stand", self)
	_barrel = SoldierRig.load_model("mortar_tube", self)
	_barrel.position = BALL
	_pitch = 1.0
	_shell = SoldierRig.load_model("mortar_shell", self)
	_shell.hide()
	add_child(_load_of_air)


func place(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	# its bombs lie close by: they have to fit in the pit, too
	var box := position + crates.rotated(Vector3.UP, yaw)
	_crates.at = Vector3(box.x, field.terrain.height_at(box.x, box.z), box.z)
	_crates.node.position = _crates.at


func full_load() -> int:
	return BOMBS


func can_move() -> bool:
	return false


func is_light() -> bool:
	return true


func roll_to(_at: Vector3, _wanted: float, _ways: PathMap, _first := Vector3.INF) -> bool:
	return false


## Bombs go over everybody's head.
func in_front(_at: Vector3) -> bool:
	return false


func door() -> Vector3:
	return position + Vector3(0, 0, 1.2).rotated(Vector3.UP, _yaw)


func muzzle() -> Transform3D:
	return Transform3D(_barrel.global_basis, _barrel.global_transform * Vector3(0, 0, -TUBE))


## Where a bomb comes down that is meant for this point.
func landing(at: Vector3) -> Vector3:
	var way := at - global_position
	way.y = 0.0
	way = way.normalized() * clampf(way.length(), LEAST, MOST)
	var to := global_position + way
	return Vector3(to.x, field.terrain.height_at(to.x, to.z), to.z)


func _make_embrasure() -> void:
	pass


func _show_barrel(_recoil: float) -> void:
	_barrel.position = BALL
	_barrel.rotation.x = _pitch


func _turn(delta: float) -> void:
	if _aim == Vector3.INF:
		return
	var way := _aim - global_position
	var far := Vector2(way.x, way.z).length()
	var wanted := angle_difference(_yaw, atan2(-way.x, -way.z))
	_off = rotate_toward(_off, wanted, TURN_BY_HAND * (1.4 if player else 0.8) * delta)
	rotation.y = _yaw + _off
	solid.yaw = rotation.y
	_pitch = move_toward(_pitch, lerpf(STEEP, FLAT, clampf(far / MOST, 0.0, 1.0)), delta * 0.3)
	if _load >= loaded and (trigger if player else absf(angle_difference(_off, wanted)) < 0.03):
		_fire()


## The thickest crowd that is far enough from it and from our own people.
func _find() -> Vector3:
	var best := Vector3.INF
	var most := 0
	var tried := 0
	for one in field.people:
		var far := one.position.distance_to(global_position)
		if one.side == side or one.down or far < LEAST or far > MOST or tried >= 10:
			continue
		tried += 1
		var count := 0
		var near_ours := false
		for man in field.people:
			if man.down:
				continue
			var off := man.position.distance_squared_to(one.position)
			if man.side == side:
				near_ours = near_ours or off < SAFE * SAFE
			elif off < 9.0:
				count += 1
		if count > most and not near_ours:
			most = count
			best = one.position
	return best


func _fire() -> void:
	_load = 0.0
	_since = 0.0
	shots += 1
	if ammo > 0:
		ammo -= 1
	var to := landing(_aim)
	var far := Machine.flat_far(to, global_position)
	to += Vector3(randfn(0.0, far * SPREAD), 0, randfn(0.0, far * SPREAD)) * (0.5 if player else 1.0)
	to.y = field.terrain.height_at(to.x, to.z)
	var from := muzzle()
	field.lob("mortar_shell", from.origin, to, side, player, 1.5 + far * 0.022, far * 0.30 + 3.0, VoxelBuilding.SHELL, BLAST)
	field.effects.flash(from.origin, 1.5)
	field.effects.burst("smoke", from.origin, -from.basis.z)
	Sounds.at(field, "cannon_shot", from.origin, -10.0)


func _pose_gunner() -> void:
	_kneel(0, places[0], BALL + Vector3(0, 0, -0.2))
	var man := crew[0]
	var turn := Vector3(cos(_t * 4.0), sin(_t * 4.0), 0) * 0.04
	man.rig.pose_work(0.25, 0.0, man.rig.to_local(to_global(Vector3(-0.12, 0.52, -0.28))),
			man.rig.to_local(to_global(Vector3(-0.10, 0.62, -0.12) + turn)))


func _kneel(i: int, own: Vector3, look: Vector3) -> void:
	_stand(i, own, look)
	crew[i].lift = KNEEL
	crew[i].rig.position.y = KNEEL


## A bomb from the crate, over the muzzle, and heads down.
func _pose_crew() -> void:
	var loader := 1 if crew[1] else 0
	_shell.hide()
	if crew[0] and (loader == 1 or _load >= loaded):
		_pose_gunner()
	if crew[loader] == null or loader == 0 and _load >= loaded:
		return
	var man := crew[loader]
	var k := _load / loaded
	var fetch := smoothstep(0.0, 0.3, k) * (1.0 - smoothstep(0.4, 0.65, k))
	var lift := smoothstep(0.6, 0.85, k)
	_kneel(loader, places[loader], BALL)
	var to_box := global_basis * (crates - places[loader])
	man.rotation.y = lerp_angle(man.rotation.y, atan2(-to_box.x, -to_box.z), fetch)
	var held := to_local(man.rig.to_global(Vector3(0, 0.95 - fetch * 0.35, -0.42)))
	var over := to_local(muzzle().origin) + Vector3(0, 0.12, -0.08)
	_shell.position = held.lerp(over, lift)
	_shell.rotation = Vector3(lerpf(0.0, _pitch, lift), 0, 0)
	_shell.visible = k > 0.35 and _since > 0.2
	var ears := 1.0 - smoothstep(0.3, BURN, _since)
	var hands: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		var at := man.rig.to_local(to_global(_shell.position)) + Vector3(0.05 * x, -0.02, 0)
		hands.append(at.lerp(Vector3(0.22 * x, 1.47, -0.03), ears))
	man.rig.pose_work(0.2 + fetch * 0.6 + ears * 0.3, 0.0, hands[0], hands[1])


func release(i: int) -> void:
	var man := crew[i]
	super(i)
	if man:
		man.lift = 0.0
		man.rig.position.y = 0.0


func leave() -> void:
	release(0)
	super()
