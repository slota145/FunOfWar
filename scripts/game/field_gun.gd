class_name FieldGun
extends Node3D
## A gun with a crew of two: the loader brings a shell from the crates and pushes it in, the gunner aims and fires,
## the case flies out. One man alone does both jobs slowly; without a crew the gun waits for new people.

const TURN := 0.32
## How far the crew can turn it to each side: all around, but slowly.
const WIDEST := PI
const REACH := 46.0
const NEAREST := 9.0
## Bringing and pushing in a shell; then the gun may fire.
const LOADED := 3.3
## Seconds of rest before the next shell is fetched.
const BREATH := 4.0
const KICK := 0.7
## Own space, the barrel along -Z: gunner, loader, crates, the breech and the aiming wheel.
const PLACES: Array[Vector3] = [Vector3(-0.52, 0, 0.65), Vector3(0.62, 0, 0.85)]
const CRATES := Vector3(1.35, 0, 1.9)
const BREECH := Vector3(0, 0.88, 0.18)
const WHEEL := Vector3(-0.265, 0.80, 0.17)

var field: Battlefield
var solid: Battlefield.Solid
var side := 1
## Gunner and loader; null: nobody.
var crew: Array[PlayerSoldier] = [null, null]
var tanks: Array[Tank] = []
var shots := 0
var _yaw := 0.0
var _off := 0.0
var _pitch := 0.0
var _load := 0.0
var _since := 100.0
var _look := 0.0
var _aim := Vector3.INF
var _t := 0.0
var _barrel: Node3D
var _shell: Node3D
var _crates: Node3D


func _init(on: Battlefield) -> void:
	field = on
	SoldierRig.load_model("gun_carriage", self)
	_barrel = SoldierRig.load_model("gun_barrel", self)
	_shell = SoldierRig.load_model("shell", self)
	_shell.hide()


func place(at: Vector3, yaw: float) -> void:
	_yaw = yaw
	solid = field.add_solid("prop", self, at, yaw, Vector3(0.95, 0.6, 0.55))
	_crates = SoldierRig.load_model("ammo_crate", field)
	field.add_solid("prop", _crates, at + CRATES.rotated(Vector3.UP, yaw) + Vector3(0.35, 0, 0.3).rotated(Vector3.UP, yaw), yaw + 0.4,
		Vector3(0.45, 0.2, 0.3))


## A place at the gun without a man, or -1.
func free_place() -> int:
	for i in 2:
		if crew[i] == null or crew[i].down:
			return i
	return -1


func spot(i: int) -> Vector3:
	return to_global(PLACES[i])


func ready_share() -> float:
	return clampf(_load / LOADED, 0.0, 1.0)


func step(delta: float) -> void:
	_t += delta
	_since += delta
	for i in 2:
		if crew[i] and crew[i].down:
			crew[i] = null
	var men := crew.filter(func(m: PlayerSoldier) -> bool: return m != null).size()
	if men > 0:
		if _since > BREATH:
			_load = minf(_load + delta * (1.0 if men == 2 else 0.5), LOADED)
		_look -= delta
		if _look <= 0.0:
			_look = 0.5
			_aim = _find()
		_turn(delta)
	_barrel.position = Vector3(0, 0.88, 0.4 * maxf(0.0, 1.0 - _since / KICK) if _since < KICK else 0.0)
	_barrel.rotation.x = _pitch
	_pose_crew()


func _turn(delta: float) -> void:
	if _aim == Vector3.INF:
		return
	var way := _aim - global_position
	var wanted := clampf(angle_difference(_yaw, atan2(-way.x, -way.z)), -WIDEST, WIDEST)
	_off = move_toward(_off, wanted, TURN * delta)
	rotation.y = _yaw + _off
	solid.yaw = rotation.y
	_pitch = move_toward(_pitch, clampf(atan2(way.y - 0.88, Vector2(way.x, way.z).length()), -0.18, 0.3), delta * 0.3)
	if _load >= LOADED and absf(_off - wanted) < 0.012:
		_fire()


## Tanks first, then whoever is far enough; only what the shell can really reach.
func _find() -> Vector3:
	var from := to_global(Vector3(0, 0.88, -2.0))
	for tank in tanks:
		if not tank.wrecked and _reaches(from, tank.position + Vector3(0, 1.2, 0), tank):
			return tank.position + Vector3(0, 1.2, 0)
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
	if far > REACH or far < (NEAREST if node == null else 4.0) or absf(angle_difference(_yaw, atan2(-way.x, -way.z))) > WIDEST:
		return false
	var hit := field.cast(from, to, self)
	return hit.is_empty() or hit.get("node") == node and node != null or (hit["position"] as Vector3).distance_to(to) < 0.8


func _fire() -> void:
	_load = 0.0
	_since = 0.0
	shots += 1
	var muzzle := _barrel.global_transform * Vector3(0, 0, -2.3)
	var way := -_barrel.global_basis.z.normalized()
	field.shell(muzzle, way, VoxelBuilding.SHELL, 1.1, self, side)
	field.effects.flash(muzzle)
	field.effects.burst("smoke", muzzle, way)
	field.shaken.emit(position, 0.6)
	Sounds.at(field, "cannon_shot", muzzle, -1.0)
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


## The same moves as in the main menu, driven by how far the loading is.
func _pose_crew() -> void:
	var loader := 1 if crew[1] else 0
	_shell.hide()
	if crew[0]:
		var gunner := _stand(0, PLACES[0], PLACES[0] + Vector3(0, 0, -9))
		var wheel := gunner.to_local(to_global(WHEEL))
		var turning := Vector3(0, cos(_t * 5.0), sin(_t * 5.0)) * 0.07
		gunner.rig.pose_work(0.42, 0.0, Vector3(-0.10, 0.86, -0.42), wheel + turning + Vector3(0, 0, 0.12 if _since < 0.2 else 0.0))
	if crew[loader] == null:
		return
	if loader == 0 and _load >= LOADED:
		return
	var now := _load
	var to_crates := smoothstep(0.0, 0.7, now) * (1.0 - smoothstep(1.8, 2.4, now))
	var man := crew[loader]
	_stand(loader, PLACES[loader], BREECH + Vector3(0, 0, 0.17))
	var crates := global_basis * (CRATES - PLACES[loader])
	man.rotation.y = lerp_angle(man.rotation.y, atan2(-crates.x, -crates.z), to_crates)
	var bend := smoothstep(0.6, 1.2, now) * (1.0 - smoothstep(1.3, 1.8, now)) * 0.9
	var push := smoothstep(2.5, 3.0, now) * (1.0 - smoothstep(3.1, 3.3, now))
	var ears := maxf(smoothstep(3.1, 3.3, now), 1.0 - smoothstep(0.3, 0.7, _since))
	var held := to_local(man.to_global(Vector3(0, 1.0 - bend * 0.45, -0.40 - bend * 0.12)))
	_shell.position = held.lerp(BREECH, push)
	_shell.visible = now > 1.25 and now < 3.0
	var hands: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		var at := man.to_local(to_global(_shell.position + Vector3(0, -0.03, 0.12))) + Vector3(0.05 * x, 0, 0)
		if not _shell.visible:
			at = Vector3(0.22 * x, 0.95 - bend * 0.4, -0.36)
		hands.append(at.lerp(Vector3(0.25 * x, 1.47, -0.03), ears))
	man.rig.pose_work(bend + push * 0.45 + ears * 0.12, 0.0, hands[0], hands[1])
