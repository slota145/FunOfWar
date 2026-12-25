class_name SoldierRig
extends Node3D
## A low-poly soldier from tools/blender/soldier.py or soldiers.py with his rifle or shovel, facing -Z.
## Poses are computed from time:
## the tool moves, and the hands and feet follow it (two-bone reach), so the grip never slips.

## Bone lengths; the reach goes to the palm, not to the wrist.
const UPPER_ARM := 0.235
const FOREARM := 0.325
const THIGH := 0.29
const SHIN := 0.27
const SHOT_AT := 1.0
const SHOOT_TIME := 3.4
const DIG_TIME := 2.4
const WALK_TIME := 0.95

var skeleton: Skeleton3D
var rifle: Node3D
var shovel: Node3D
var _bones := {}


## [param body]: the name of a soldier in assets/models; all of them have the same bones.
func _init(body := "soldier") -> void:
	var model := load_model(body, self)
	skeleton = model.find_children("*", "Skeleton3D")[0]
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i)] = i
	rifle = load_model("rifle", skeleton)
	shovel = load_model("shovel", skeleton)
	shovel.hide()


## Swaps the rifle for another gun from assets/models; all of them have the origin at the grip.
func take(gun: String) -> void:
	rifle.queue_free()
	rifle = load_model(gun, skeleton)


## A model from assets/models with the shared vertex-colour material.
static func load_model(file: String, parent: Node) -> Node3D:
	var model: Node3D = (load("res://assets/models/%s.glb" % file) as PackedScene).instantiate()
	parent.add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		mesh.material_override = LowPoly.material()
	return model


# --- poses, each a loop in seconds ---

## [param tool]: the rifle (default) or the shovel, carried across the chest.
func pose_stand(t: float, tool := rifle) -> void:
	_reset(tool)
	_turn("chest", Vector3(sin(t * 1.8) * 0.012, 0, 0))
	_turn("head", Vector3(0, sin(t * 0.6) * 0.45, 0))
	_plant(0.0, 0.0)
	_carry(tool)


func pose_walk(t: float, tool := rifle) -> void:
	_reset(tool)
	_stride(t)
	_carry(tool)


## Walks or stands with [param load_carried] (a child of the skeleton, about 0.8 m wide) held in both hands.
func pose_carry(t: float, load_carried: Node3D, walking: bool) -> void:
	_reset(null)
	if walking:
		_stride(t)
	else:
		_plant(0.02, 0.05)
	_turn("chest", Vector3(0.08, 0, 0))
	var bob := skeleton.get_bone_global_pose(_bones["hips"]).origin.y
	load_carried.position = Vector3(0, bob + 0.10, -0.50)
	for side: String in ["l", "r"]:
		var x := -1.0 if side == "l" else 1.0
		_reach(side, load_carried.position + Vector3(0.37 * x, 0.06, 0.04), Vector3(x, -0.6, 0.6))


## Rolls something round, so many metres high at its middle, over the ground in front of him.
func pose_roll(t: float, walking: bool, radius: float) -> void:
	_reset(null)
	if walking:
		_stride(t)
	else:
		_plant(0.10, 0.10, 0.06)
	_turn("chest", Vector3(-0.85, 0, 0))
	_turn("head", Vector3(0.55, 0, 0))
	var push := sin(TAU * t / WALK_TIME) * 0.07 if walking else 0.0
	for side: String in ["l", "r"]:
		var x := -1.0 if side == "l" else 1.0
		_reach(side, Vector3(0.24 * x, radius * 1.95 - 0.03 * absf(x * push), -0.50 + push * x), Vector3(x, -0.3, 0.6))


## Walks with empty hands swinging.
func pose_stroll(t: float) -> void:
	_reset(null)
	_stride(t)
	var p := TAU * t / WALK_TIME
	for side: String in ["l", "r"]:
		var swing := -sin(p) if side == "l" else sin(p)
		_turn("arm_" + side, Vector3(swing * 0.45, 0, 0.16 if side == "r" else -0.16))
		_turn("forearm_" + side, Vector3(0.25 + swing * 0.15, 0, 0))


## Works with both hands at the given points (in the soldier's own space), the body bent and turned.
func pose_work(bend: float, yaw: float, left: Vector3, right: Vector3) -> void:
	_reset(null)
	_turn("hips", Vector3(-bend * 0.45, yaw * 0.3, 0))
	_turn("chest", Vector3(-bend * 0.75, yaw * 0.5, 0))
	_turn("head", Vector3(bend * 0.35, yaw * 0.2, 0))
	_plant(0.03 + bend * 0.16, 0.10, bend * 0.10)
	_reach("l", left, Vector3(-1, -0.6, 0.3))
	_reach("r", right, Vector3(1, -0.6, 0.3))


## Sits with bent knees, the hands at the given points; the seat is under the hips, 0.6 m above the origin.
func pose_sit(left: Vector3, right: Vector3, turned := 0.0) -> void:
	_reset(null)
	_turn("head", Vector3(-0.04, turned, 0))
	for side: String in ["l", "r"]:
		var x := -1.0 if side == "l" else 1.0
		_bend("thigh_" + side, "shin_" + side, Vector3(x * 0.15, 0.36, -0.34), THIGH, SHIN, Vector3(x * 0.2, 1, -0.6))
		_set_global("foot_" + side, skeleton.get_bone_global_pose(_bones["shin_" + side]).basis, Basis.IDENTITY)
	_reach("l", left, Vector3(-1, -0.6, 0.3))
	_reach("r", right, Vector3(1, -0.6, 0.3))


func pose_shoot(t: float) -> void:
	pose_aim(fmod(t, SHOOT_TIME) - SHOT_AT)


## Aims the rifle. [param since]: seconds after the last shot, which kicks and is followed by the bolt (big = calm).
## [param pitch] raises the barrel; with [param walk_t] >= 0 the legs walk meanwhile.
func pose_aim(since: float, pitch := 0.0, walk_t := -1.0) -> void:
	_reset(rifle)
	var kick := exp(-since * 9.0) if since >= 0.0 else 0.0
	var working := smoothstep(0.45, 0.65, since) * (1.0 - smoothstep(1.35, 1.6, since))
	var turn := 0.45
	if walk_t >= 0.0:
		_stride(walk_t)
		turn = 0.0
	_turn("hips", Vector3(0, -turn, 0))
	_turn("chest", Vector3(-0.10 + kick * 0.10 + pitch * 0.4, turn - 0.57, 0))
	_turn("head", Vector3(-0.02 + kick * 0.05 + pitch * 0.5, 0.57, -0.16 * (1.0 - working)))
	if walk_t < 0.0:
		_plant(0.05, 0.16)
	var aim := Basis(Vector3.RIGHT, 0.10 * kick - 0.10 * working) * Basis(Vector3.FORWARD, 0.10 + 0.25 * working)
	var shoulder := Vector3(0.18, 1.25, 0)
	var raised := Basis(Vector3.RIGHT, pitch)
	rifle.transform = Transform3D(raised * aim,
		shoulder + raised * (Vector3(0.20, 1.27 - 0.06 * working, -0.30 + 0.07 * kick) - shoulder))
	_reach("l", rifle.transform * Vector3(0, -0.02, -0.30), Vector3(-0.5, -1, 0.1))
	# the bolt: up to the handle, back, forward, down to the grip
	var pull := smoothstep(0.70, 0.88, since) * (1.0 - smoothstep(1.02, 1.22, since))
	var grip := Vector3(0, -0.05, 0.05).lerp(Vector3(0.06, 0.03, 0.035 + 0.11 * pull), working)
	_reach("r", rifle.transform * grip, Vector3(1, -0.5, 0.3))


func pose_dig(t: float) -> void:
	_reset(shovel)
	var p := fmod(t, DIG_TIME) / DIG_TIME
	# time, where the handle's middle is, pitch and yaw of the blade, how low the body bends
	var keys := [
		[0.00, Vector3(0.02, 0.86, -0.36), -0.95, 0.0, 0.30], [0.16, Vector3(0.02, 0.64, -0.46), -1.05, 0.0, 0.62],
		[0.30, Vector3(0.02, 0.56, -0.48), -0.80, 0.0, 0.68], [0.42, Vector3(0.00, 0.62, -0.42), -0.12, 0.0, 0.52],
		[0.56, Vector3(-0.08, 0.98, -0.40), 0.18, 0.55, 0.10], [0.66, Vector3(-0.14, 1.10, -0.40), 0.45, 1.05, 0.02],
		[0.80, Vector3(-0.06, 1.00, -0.38), -0.20, 0.45, 0.12], [1.00, Vector3(0.02, 0.86, -0.36), -0.95, 0.0, 0.30]]
	var i := 0
	while i < keys.size() - 2 and p >= float(keys[i + 1][0]):
		i += 1
	var k := smoothstep(float(keys[i][0]), float(keys[i + 1][0]), p)
	var at: Vector3 = (keys[i][1] as Vector3).lerp(keys[i + 1][1], k)
	var pitch := lerpf(keys[i][2], keys[i + 1][2], k)
	var yaw := lerpf(keys[i][3], keys[i + 1][3], k)
	var bend := lerpf(keys[i][4], keys[i + 1][4], k)
	_turn("hips", Vector3(-bend * 0.45, yaw * 0.25, 0))
	_turn("chest", Vector3(-bend * 0.75, yaw * 0.40, 0))
	_turn("head", Vector3(bend * 0.45, yaw * 0.15, 0))
	_plant(0.04 + bend * 0.16, 0.12, bend * 0.10)
	shovel.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), at)
	_reach("r", shovel.transform * Vector3(0, 0, 0.27), Vector3(1, -0.2, 0.6))
	_reach("l", shovel.transform * Vector3(0, 0, -0.12), Vector3(-1, -0.6, 0.2))


# --- joints ---

func _stride(t: float) -> void:
	var p := TAU * t / WALK_TIME
	skeleton.set_bone_pose_position(_bones["hips"], Vector3(0, 0.685 + 0.022 * cos(p * 2.0), 0))
	_turn("hips", Vector3(-0.05, sin(p) * 0.10, cos(p) * 0.03))
	_turn("chest", Vector3(-0.05, -sin(p) * 0.18, 0))
	_turn("head", Vector3(0.08, sin(p) * 0.08, 0))
	for side: String in ["l", "r"]:
		var q := p if side == "l" else p + PI
		var bend := 0.12 + 0.85 * pow(maxf(0.0, cos(q)), 1.5)
		_turn("thigh_" + side, Vector3(0.52 * sin(q) + 0.12, 0, 0))
		_turn("shin_" + side, Vector3(-bend, 0, 0))
		_turn("foot_" + side, Vector3(bend - 0.42 * sin(q) - 0.12 + 0.1 * cos(q), 0, 0))


func _reset(tool_shown: Node3D) -> void:
	skeleton.reset_bone_poses()
	rifle.visible = tool_shown == rifle
	shovel.visible = tool_shown == shovel


func _turn(bone: String, angles: Vector3) -> void:
	skeleton.set_bone_pose_rotation(_bones[bone], Quaternion.from_euler(angles))


## The rifle or the shovel held across the chest, moving with it.
func _carry(tool: Node3D) -> void:
	var chest := skeleton.get_bone_global_pose(_bones["chest"])
	var muzzle := Vector3(-0.72, 0.62, -0.22).normalized()
	tool.transform = chest * Transform3D(Basis.looking_at(muzzle, Vector3(0.6, 0.8, 0.2)), Vector3(0.13, 0.06, -0.30))
	_reach("r", tool.transform * Vector3(0, -0.045, 0.05), Vector3(1, -0.6, 0.5))
	_reach("l", tool.transform * Vector3(0, -0.01, -0.30), Vector3(-1, -0.8, 0.2))


## Feet flat on the ground: the hips lower by [param drop] and move back by [param back]; the left foot
## stands [param step] forward and the right one back.
func _plant(drop: float, step: float, back := 0.0) -> void:
	var hips: int = _bones["hips"]
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_rest(hips).origin + Vector3(0, -drop - 0.004, back))
	for side: String in ["l", "r"]:
		var x := -1.0 if side == "l" else 1.0
		var ankle := Vector3(x * (0.125 + step * 0.25), 0.11, x * step)
		_bend("thigh_" + side, "shin_" + side, ankle, THIGH, SHIN, Vector3(x * 0.25, 0, -1))
		var shin := skeleton.get_bone_global_pose(_bones["shin_" + side]).basis
		_set_global("foot_" + side, shin, Basis(Vector3.UP, -x * 0.18))


func _reach(side: String, target: Vector3, elbow: Vector3) -> void:
	_bend("arm_" + side, "forearm_" + side, target, UPPER_ARM, FOREARM, elbow)


## Points a limb hanging along -Y at [param target], its middle joint pushed towards [param pole].
func _bend(first: String, second: String, target: Vector3, a: float, b: float, pole: Vector3) -> void:
	var start := skeleton.get_bone_global_pose(_bones[first]).origin
	var way := target - start
	var distance := clampf(way.length(), absf(a - b) + 0.001, a + b - 0.001)
	way = way.normalized()
	var out := (pole - way * pole.dot(way)).normalized()
	var angle := acos(clampf((a * a + distance * distance - b * b) / (2.0 * a * distance), -1.0, 1.0))
	var joint := start + (way * cos(angle) + out * sin(angle)) * a
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(_bones[first])).basis
	var upper := _hang(joint - start, parent)
	_set_global(first, parent, upper)
	_set_global(second, upper, _hang(start + way * distance - joint, upper))


## The basis closest to [param from] whose -Y points along [param way].
static func _hang(way: Vector3, from: Basis) -> Basis:
	return Basis(Quaternion(-from.y.normalized(), way.normalized())) * from


func _set_global(bone: String, parent: Basis, basis_wanted: Basis) -> void:
	skeleton.set_bone_pose_rotation(_bones[bone], (parent.inverse() * basis_wanted).get_rotation_quaternion())
