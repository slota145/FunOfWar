class_name Crane
extends Machine
## The crane with a grab on its rope. It works in moves: swing there, down, close, up, swing on, open.

const BOOM := 7.4
const FOOT := Vector3(0, 1.5, -1.35)
const GANTRY := Vector3(0, 3.36, 0.95)
const TURRET_HIGH := 1.0
const NEAREST := 3.7
const FARTHEST := 8.0
## Height of the hook on its way, above the crane's own ground.
const HIGH := 4.9
const SLEW := 0.85
const TRAVEL := 2.6
const HOIST := 3.4
const CLOSED := -0.72

## Something has to be taken (at a place in the world) or let go there.
signal grabs(at: Vector3)
signal opens(at: Vector3)

var slew := 0.0
var radius := 5.0
var hook := HIGH
## The scrap in the claws.
var held := 0
## "" (waits), "swing", "down", "close", "up", "carry", "lower", "open", "rise".
var state := ""
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _wait := 0.0
var _claws := 0.0
var _swing := Vector2.ZERO
var _before := Vector2.ZERO
var _arm := Node3D.new()
var _grab: Node3D
var _grab_bones: Skeleton3D
var _bundle: Node3D
var _ropes: Array[MeshInstance3D] = []


func _init(on: Battlefield, what := "crane") -> void:
	super(on, what)
	add_child(_arm)
	_arm.position.y = TURRET_HIGH
	_grab = SoldierRig.load_model("crane_grab", _arm)
	_grab_bones = _grab.find_children("*", "Skeleton3D", true, false)[0]
	_bundle = Machine.heap(Vector3(0.62, 0.55, 0.62), 16, 8)
	_grab.add_child(_bundle)
	_bundle.position.y = -1.75
	for i in 4:
		var s := LowPoly.new()
		s.prism(Vector3.ZERO, 0.018, 0.018, 1.0, 4, Color("33312e"))
		_ropes.append(s.attach(_arm))
	_pose()


func step(delta: float) -> void:
	super(delta)
	_label.position.y = 4.3
	var now := Vector2(slew, radius)
	var push := (now - _before) / maxf(delta, 0.001)
	_before = now
	_swing = _swing.lerp(Vector2(-push.x * radius * 0.05, -push.y * 0.05), 1.0 - exp(-delta * 3.0))
	_pose()


func _strain() -> float:
	return 0.35 if state != "" else 0.0


func is_busy() -> bool:
	return state != ""


## Takes something at one place and puts it down at another; both are points in the world where the claws should end.
func fetch(from: Vector3, to: Vector3) -> void:
	_from = from
	_to = to
	state = "swing" if held == 0 else "carry"


## The player's hand: down where the grab hangs now, close or open, and up again.
func dip(at: Vector3) -> void:
	if held == 0:
		_from = at
		state = "down"
	else:
		_to = at
		state = "lower"
	_to = at


func steer(delta: float, by: Vector2) -> void:
	delta *= pace()
	slew = wrapf(slew - by.x * SLEW * delta, -PI, PI)
	radius = clampf(radius + by.y * TRAVEL * delta, NEAREST, FARTHEST)


## Where the grab hangs: the point on the ground under it.
func under() -> Vector3:
	return position + Vector3(0, 0, -radius).rotated(Vector3.UP, yaw + slew)


func reaches(at: Vector3) -> bool:
	var far := flat_far(at, position)
	return far >= NEAREST and far <= FARTHEST


## One frame of work; [param alone]: goes on to the other place by itself.
func work(delta: float, alone := true) -> void:
	delta *= pace()
	_wait -= delta
	match state:
		"swing":
			if _over(delta, _from) and _lift(delta, HIGH):
				state = "down"
		"down":
			if _lift(delta, _from.y - position.y + 1.72):
				state = "close"
				_wait = 0.5
				Sounds.at(self, "crate_drop", _grab.position, -9.0)
		"close":
			_claws = move_toward(_claws, 1.0, delta * 2.4)
			if _wait <= 0.0:
				grabs.emit(_from)
				state = "up"
		"up":
			if _lift(delta, HIGH):
				state = "carry" if alone and held > 0 else ""
		"carry":
			if _over(delta, _to) and _lift(delta, HIGH):
				state = "lower"
		"lower":
			if _lift(delta, clampf(_to.y - position.y + 2.0, 1.8, HIGH)):
				state = "open"
				_wait = 0.45
		"open":
			_claws = move_toward(_claws, 0.0, delta * 3.0)
			if _wait <= 0.0:
				opens.emit(_to)
				field.effects.burst("dust", _to + Vector3.UP * 0.3, Vector3.UP, Yard.RUST)
				Sounds.at(field, "crate_drop", _to, -5.0)
				state = "rise"
		"rise":
			if _lift(delta, HIGH):
				state = ""


## Turns towards a place and moves the grab above it.
func _over(delta: float, at: Vector3) -> bool:
	var to := at - position
	var wanted := angle_difference(yaw, atan2(-to.x, -to.z))
	var by := angle_difference(slew, wanted)
	slew = wrapf(slew + clampf(by, -SLEW * delta, SLEW * delta) * clampf(absf(by) * 4.0, 0.25, 1.0), -PI, PI)
	var far := clampf(Vector2(to.x, to.z).length(), NEAREST, FARTHEST)
	radius = move_toward(radius, far, TRAVEL * delta)
	return absf(by) < 0.02 and absf(radius - far) < 0.03


func _lift(delta: float, to: float) -> bool:
	hook = move_toward(hook, to, HOIST * delta)
	return absf(hook - to) < 0.01


func _pose() -> void:
	rig.turn("turret", Quaternion(Vector3.UP, slew))
	var pitch := acos(clampf((radius + FOOT.z) / BOOM, 0.05, 0.98))
	rig.turn("boom", Quaternion(Vector3.RIGHT, pitch))
	_arm.rotation.y = slew
	if crew:
		crew.position = ((_data["seat"] as Vector3) - Vector3(0, 0.68, 0)).rotated(Vector3.UP, slew)
		crew.rotation.y = slew
	var tip := FOOT + Vector3(0, sin(pitch), -cos(pitch)) * BOOM - Vector3(0, TURRET_HIGH, 0)
	var high := minf(hook - TURRET_HIGH, tip.y - 0.5)
	_grab.position = Vector3(_swing.x, high, tip.z - _swing.y)
	_grab.rotation.y = slew * 0.6
	for i in 5:
		var angle := TAU * i / 5.0
		_grab_bones.set_bone_pose_rotation(_grab_bones.find_bone("claw_%d" % i),
			Quaternion(Vector3(cos(angle), 0, sin(angle)), CLOSED * _claws))
	_bundle.visible = held > 0
	var ends := [[tip + Vector3(-0.07, 0, -0.16), _grab.position + Vector3(-0.07, 0, 0)], [tip + Vector3(0.07, 0, -0.16), _grab.position + Vector3(0.07, 0, 0)],
		[GANTRY - Vector3(0.18, TURRET_HIGH, 0), tip + Vector3(-0.14, 0.1, 0)], [GANTRY - Vector3(-0.18, TURRET_HIGH, 0), tip + Vector3(0.14, 0.1, 0)]]
	for i in 4:
		var way: Vector3 = ends[i][1] - ends[i][0]
		var up := way.normalized()
		var side := Vector3.RIGHT
		_ropes[i].transform = Transform3D(Basis(side, way, side.cross(up)), ends[i][0])


func eyes() -> Vector3:
	return position + Vector3(0, 2.3, 0) + Vector3(0.76, 0, -1.68).rotated(Vector3.UP, yaw + slew)
