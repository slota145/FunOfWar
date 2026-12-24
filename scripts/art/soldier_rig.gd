class_name SoldierRig
extends Node3D
## The soldier from tools/blender/soldier.py with his rifle or shovel, facing -Z. Poses are computed from time:
## the tool moves, and the hands and feet follow it (two-bone reach), so the grip never slips.

enum Style { LOW_POLY, VOXEL }

## Bone lengths; the reach goes to the palm, not to the wrist.
const UPPER_ARM := 0.235
const FOREARM := 0.325
const THIGH := 0.29
const SHIN := 0.27
const SHOT_AT := 1.0
const SHOOT_TIME := 3.4
const DIG_TIME := 2.4
const WALK_TIME := 0.95

static var _voxel_material: StandardMaterial3D

var skeleton: Skeleton3D
var rifle: Node3D
var shovel: Node3D
var _bones := {}


func _init(style: Style) -> void:
	var suffix := "low" if style == Style.LOW_POLY else "voxel"
	var look := LowPoly.material() if style == Style.LOW_POLY else voxel_material()
	var model := _load("soldier_" + suffix, look, self)
	skeleton = model.find_children("*", "Skeleton3D")[0]
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i)] = i
	rifle = _load("rifle_" + suffix, look, skeleton)
	shovel = _load("shovel_" + suffix, look, skeleton)
	shovel.hide()


static func _load(file: String, look: Material, parent: Node3D) -> Node3D:
	var model: Node3D = (load("res://assets/models/%s.glb" % file) as PackedScene).instantiate()
	parent.add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		mesh.material_override = look
	return model


## Vertex colours times a small tile, where each cube has its own shade and a soft edge.
static func voxel_material() -> StandardMaterial3D:
	if _voxel_material == null:
		var cubes := 16
		var pixels := 8
		var image := Image.create_empty(cubes * pixels, cubes * pixels, false, Image.FORMAT_RGB8)
		for y in cubes * pixels:
			for x in cubes * pixels:
				var shade := 0.93 + 0.07 * float(hash(Vector2i(x / pixels, y / pixels)) % 100) / 100.0
				if x % pixels == 0 or y % pixels == 0:
					shade *= 0.92
				image.set_pixel(x, y, Color(shade, shade, shade))
		image.generate_mipmaps()
		_voxel_material = LowPoly.material().duplicate()
		_voxel_material.albedo_texture = ImageTexture.create_from_image(image)
		_voxel_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _voxel_material


# --- poses, each a loop in seconds ---

func pose_stand(t: float) -> void:
	_reset(rifle)
	_turn("chest", Vector3(sin(t * 1.8) * 0.012, 0, 0))
	_turn("head", Vector3(0, sin(t * 0.6) * 0.45, 0))
	_plant(0.0, 0.0)
	_carry_rifle()


func pose_walk(t: float) -> void:
	_reset(rifle)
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
	_carry_rifle()


func pose_shoot(t: float) -> void:
	_reset(rifle)
	var now := fmod(t, SHOOT_TIME)
	var since := now - SHOT_AT
	var kick := exp(-since * 9.0) if since >= 0.0 else 0.0
	var working := smoothstep(0.45, 0.65, since) * (1.0 - smoothstep(1.35, 1.6, since))
	_turn("hips", Vector3(0, -0.45, 0))
	_turn("chest", Vector3(-0.10 + kick * 0.10, -0.12, 0))
	_turn("head", Vector3(-0.02 + kick * 0.05, 0.57, -0.16 * (1.0 - working)))
	_plant(0.05, 0.16)
	var aim := Basis(Vector3.RIGHT, 0.10 * kick - 0.10 * working) * Basis(Vector3.FORWARD, 0.10 + 0.25 * working)
	rifle.transform = Transform3D(aim, Vector3(0.20, 1.27 - 0.06 * working, -0.30 + 0.07 * kick))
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

func _reset(tool_shown: Node3D) -> void:
	skeleton.reset_bone_poses()
	rifle.visible = tool_shown == rifle
	shovel.visible = tool_shown == shovel


func _turn(bone: String, angles: Vector3) -> void:
	skeleton.set_bone_pose_rotation(_bones[bone], Quaternion.from_euler(angles))


## The rifle held across the chest, moving with it.
func _carry_rifle() -> void:
	var chest := skeleton.get_bone_global_pose(_bones["chest"])
	var muzzle := Vector3(-0.72, 0.62, -0.22).normalized()
	rifle.transform = chest * Transform3D(Basis.looking_at(muzzle, Vector3(0.6, 0.8, 0.2)), Vector3(0.13, 0.06, -0.30))
	_reach("r", rifle.transform * Vector3(0, -0.045, 0.05), Vector3(1, -0.6, 0.5))
	_reach("l", rifle.transform * Vector3(0, -0.01, -0.30), Vector3(-1, -0.8, 0.2))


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
