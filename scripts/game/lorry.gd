class_name Lorry
extends Node3D
## The truck that brings new helpers: it drives in, everybody jumps off the back, and it reverses out again.

## Somebody jumps off, at this place.
signal jumped(at: Vector3)
signal gone

const SPEED := 5.5
const WHEEL := 0.45
## Seconds between two jumps, and until it goes on although somebody stands in its way.
const JUMP := 0.7
const PATIENCE := 5.0

var field: Battlefield
var solid: Battlefield.Solid
var passengers := 0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _state := "in"
var _wait := 0.0
var _held := 0.0
var _rolled := 0.0
var _skeleton: Skeleton3D
var _wheels: Array[int] = []


func _init(on: Battlefield, from: Vector3, to: Vector3, count: int) -> void:
	field = on
	_from = from
	_to = to
	passengers = count
	var model := SoldierRig.load_model("truck", self)
	SoldierRig.load_model("truck_cover", self)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in _skeleton.get_bone_count():
		if _skeleton.get_bone_name(i).begins_with("wheel"):
			_wheels.append(i)
	field.add_child(self)
	var way := to - from
	solid = field.add_solid("vehicle", self, from, atan2(-way.x, -way.z), Vector3(1.15, 1.2, 2.9))
	Sounds.at(self, "truck_loop", Vector3.ZERO, -8.0, true)


func step(delta: float) -> void:
	match _state:
		"in":
			if _drive(delta, _to):
				_state = "stand"
				_wait = 0.8
		"stand":
			_wait -= delta
			if _wait <= 0.0:
				if passengers > 0:
					passengers -= 1
					_wait = JUMP if passengers > 0 else 1.6
					jumped.emit(to_global(Vector3(0.5 if passengers % 2 else -0.5, 0, 3.6)))
				else:
					_state = "out"
		"out":
			if _drive(delta, _from):
				_state = "gone"
				field.remove_solid(solid)
				gone.emit()


## True once it is there.
func _drive(delta: float, goal: Vector3) -> bool:
	var way := goal - position
	way.y = 0.0
	var left := way.length()
	if left < 0.1:
		return true
	var ahead := position + way.normalized() * 4.2
	var blocked := field.people.any(func(p: PlayerSoldier) -> bool: return not p.down and p.position.distance_to(ahead) < 1.7)
	if blocked and _held < PATIENCE:
		_held += delta
		return false
	if not blocked:
		_held = 0.0
	var by := minf(left, minf(SPEED, 0.6 + left * 1.4) * delta)
	position += way.normalized() * by
	position.y = field.terrain.height_at(position.x, position.z)
	solid.at = position
	_rolled += by / WHEEL * (1.0 if _state == "in" else -1.0)
	for bone in _wheels:
		_skeleton.set_bone_pose_rotation(bone, _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, -_rolled))
	return false
