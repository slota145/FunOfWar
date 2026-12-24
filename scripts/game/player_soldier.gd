class_name PlayerSoldier
extends Node3D
## The player's own soldier: walks, climbs, shoots his rifle and digs.

const SPEED := 3.7
const RADIUS := 0.28
const CLIMB := 1.6
const RELOAD := 1.6
## Digging is quicker here than in the model's own pace.
const DIG_PACE := 1.7
const REACH := 1.5

var field: Battlefield
var rig: SoldierRig
var tool := "rifle"
## Rifles are up all the time in the views from behind and from the eyes.
var always_aims := false
var pitch := 0.0
var walking := false
var _t := 0.0
var _walk := 0.0
var _fall := 0.0
var _since := 100.0
var _dig := -1.0
var _dug := 0
var _bolt_heard := true
var _step := 0.0


## [param look]: the name of a soldier in assets/models.
func _init(on: Battlefield, look := "soldier") -> void:
	field = on
	rig = SoldierRig.new(look)
	add_child(rig)


## [param move]: direction in the world (up to length 1), [param aim]: the point he looks at.
func step(delta: float, move: Vector3, aim: Vector3, trigger: bool) -> void:
	_t += delta
	_since += delta
	var digging := _dig >= 0.0
	if digging:
		move = Vector3.ZERO
	_walk_on(delta, move)
	var to := aim - position
	var aims := always_aims or trigger or _since < 2.4 or digging
	var facing := Vector3(to.x, 0, to.z) if aims else move
	if facing.length() > 0.15:
		rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), 1.0 - exp(-delta * (30.0 if always_aims else 14.0)))
	var flat := Vector2(to.x, to.z).length()
	var wanted := clampf(atan2(to.y - 1.35, maxf(flat, 0.6)), -1.0, 1.0)
	pitch = lerpf(pitch, wanted if aims and tool == "rifle" else 0.0, 1.0 - exp(-delta * 16.0))
	if tool == "rifle":
		if trigger and _since >= RELOAD and absf(angle_difference(rotation.y, atan2(-to.x, -to.z))) < 0.3:
			_shoot(aim)
		_work_bolt()
	elif trigger and not digging:
		_dig = 0.0
		_dug = 0
	if _dig >= 0.0:
		_keep_digging(delta, aim)
	_pose(aims)


func _walk_on(delta: float, move: Vector3) -> void:
	walking = move.length() > 0.1
	var way := move.limit_length() * SPEED * delta
	var climbing := false
	if walking:
		for one: Vector3 in [way, Vector3(way.x, 0, 0), Vector3(0, 0, way.z)]:
			if one.length() < 0.0001:
				continue
			var next := field.push_out(position + one, RADIUS)
			var edge := field.terrain.reach() - 2.0
			next.x = clampf(next.x, -edge, edge)
			next.z = clampf(next.z, -edge, edge)
			var ahead := next + one.normalized() * RADIUS
			if _no_room(next) or _no_room(ahead):
				continue
			var rise := field.terrain.height_at(ahead.x, ahead.z) - position.y
			if rise > CLIMB:
				continue
			if rise > Battlefield.STEP + 0.1:
				climbing = true  # up the wall of a trench first, then over its edge
				position.y += 1.9 * delta
			else:
				position = Vector3(next.x, position.y, next.z)
			break
		_walk += delta * 1.75
		_step += way.length()
		if _step > 6.0:
			_step = 0.0
			Sounds.at(field, "steps_grass", position, -16.0)
	var low := field.floor_at(position.x, position.z, position.y)
	if low >= position.y:
		position.y = lerpf(position.y, low, 1.0 - exp(-delta * 14.0))
		_fall = 0.0
	elif not climbing:
		_fall += 14.0 * delta
		position.y = maxf(low, position.y - maxf(_fall, 1.5) * delta)


func _no_room(at: Vector3) -> bool:
	return field.blocked(at.x, at.z, position.y)


func _shoot(aim: Vector3) -> void:
	_since = 0.0
	_bolt_heard = false
	var muzzle := rig.rifle.global_transform * Vector3(0, 0.02, -0.66)
	field.bullet(muzzle, aim)
	field.effects.flash(muzzle, 2.5)
	field.effects.burst("dust", muzzle, (aim - muzzle).normalized(), Color(0.85, 0.82, 0.76))
	Sounds.at(field, ["rifle_shot_a", "rifle_shot_b"][randi() % 2], muzzle, -3.0)


func _work_bolt() -> void:
	if not _bolt_heard and _since > 0.6:
		_bolt_heard = true
		Sounds.at(field, "rifle_bolt", position, -7.0)
		var side := basis * Vector3(1.6, 1.8, 0.3)
		field.effects.throw_case("shell_case", rig.rifle.global_position, rotation.y, side, 0.28, "case_small")


## Down with the blade, a bite of soil, and over the shoulder with it.
func _keep_digging(delta: float, aim: Vector3) -> void:
	var before := _dig
	_dig += delta * DIG_PACE
	var bite := SoldierRig.DIG_TIME * 0.28
	var throw := SoldierRig.DIG_TIME * 0.60
	if before < bite and _dig >= bite:
		var to := aim - position
		to.y = 0.0
		var at := position + to.limit_length(REACH)
		if to.length() < 0.5:
			at = position - basis.z * 0.7
		if field.wall_at(Vector3(at.x, field.terrain.height_at(at.x, at.z) + 0.05, at.z)) == null:
			_dug = field.terrain.dig(at, 0.62)
		Sounds.at(field, ["dig_a", "dig_b"][randi() % 2], position, -5.0)
	if before < throw and _dig >= throw and _dug > 0:
		field.effects.burst("dirt", to_global(Vector3(-0.5, 1.1, -0.4)), basis * Vector3(-1, 1.1, 0.1))
		field.terrain.pile(to_global(Vector3(-1.75, 0, -0.3)), 0.6, _dug / 2)
	if _dig >= SoldierRig.DIG_TIME:
		_dig = -1.0


func _pose(aims: bool) -> void:
	if _dig >= 0.0:
		rig.pose_dig(_dig)
	elif tool == "shovel":
		if walking:
			rig.pose_walk(_walk, rig.shovel)
		else:
			rig.pose_stand(_t, rig.shovel)
	elif aims:
		rig.pose_aim(_since, pitch, _walk if walking else -1.0)
	elif walking:
		rig.pose_walk(_walk)
	else:
		rig.pose_stand(_t)


## How ready the next shot is, 0 to 1.
func ready_share() -> float:
	return clampf(_since / RELOAD, 0.0, 1.0) if tool == "rifle" else 1.0
