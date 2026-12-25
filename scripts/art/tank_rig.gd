class_name TankRig
extends Node3D
## A tank from tools/blender/tanks.py, facing -Z. Turns the turret and the barrel, rolls the wheels
## and drives every track link along its belt.

const WHEEL := 0.37
const ROLLER := 0.15
## The highest wheels only carry the upper run of the track; they are small.
const ROLLER_FROM := 0.92

var skeleton: Skeleton3D
## The end of the barrel in the space of its bone.
var muzzle_z := -1.7
var _bones := {}
## Per side: {"links": [bone], "rest": [Vector3], "length": metres of one link, "way": metres rolled, "wheels": [...]}.
var _tracks: Array[Dictionary] = []


func _init(kind := "medium_tank") -> void:
	var model := SoldierRig.load_model(kind, self)
	skeleton = model.find_children("*", "Skeleton3D")[0]
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i)] = i
	for side: String in ["l", "r"]:
		var links := PackedInt32Array()
		var rest := PackedVector3Array()
		while _bones.has("track_%s_%d" % [side, links.size()]):
			links.append(_bones["track_%s_%d" % [side, links.size()]])
			rest.append(skeleton.get_bone_global_rest(links[-1]).origin)
		var wheels: Array[Vector2] = []  # bone, radius
		while _bones.has("wheel_%s_%d" % [side, wheels.size()]):
			var bone: int = _bones["wheel_%s_%d" % [side, wheels.size()]]
			var high := skeleton.get_bone_global_rest(bone).origin.y
			wheels.append(Vector2(bone, ROLLER if high > ROLLER_FROM else WHEEL))
		_tracks.append({"links": links, "rest": rest, "length": rest[0].distance_to(rest[1]) if rest.size() > 1 else 1.0, "way": 0.0,
			"wheels": wheels})
	if _bones.has("barrel"):
		muzzle_z = _find_muzzle(model)


## Looks for the foremost point that moves with the barrel.
func _find_muzzle(model: Node3D) -> float:
	var barrel: int = _bones["barrel"]
	var pivot := skeleton.get_bone_global_rest(barrel).origin.z
	var front := 0.0
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		var bind := -1
		for i in node.skin.get_bind_count():
			if node.skin.get_bind_name(i) == &"barrel" or node.skin.get_bind_bone(i) == barrel:
				bind = i
		var arrays := node.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var per := bones.size() / points.size()
		for i in points.size():
			if bones[i * per] == bind:
				front = minf(front, points[i].z - pivot)
	return front


## Rolls the left and the right track by so many metres (forward is positive).
func roll(left: float, right: float) -> void:
	for side in 2:
		var by := left if side == 0 else right
		if by == 0.0:
			continue
		var track := _tracks[side]
		track["way"] = float(track["way"]) + by
		for wheel: Vector2 in track["wheels"]:
			var turned := skeleton.get_bone_pose_rotation(int(wheel.x)) * Quaternion(Vector3.RIGHT, -by / wheel.y)
			skeleton.set_bone_pose_rotation(int(wheel.x), turned.normalized())
		if not (track["links"] as PackedInt32Array).is_empty():
			_move_links(track)


## Links run backwards along the ground, so from each joint towards the next one: joints are listed
## from the front wheel along the ground. All links look alike, so after one whole link they start again.
func _move_links(track: Dictionary) -> void:
	var links: PackedInt32Array = track["links"]
	var rest: PackedVector3Array = track["rest"]
	var count := links.size()
	var part := fposmod(float(track["way"]) / float(track["length"]), 1.0)
	for i in count:
		var here := rest[i]
		var next := rest[(i + 1) % count]
		var way := next - rest[(i + count - 1) % count]
		var way_next := rest[(i + 2) % count] - here
		var bend := wrapf(atan2(-way_next.y, way_next.z) - atan2(-way.y, way.z), -PI, PI)
		skeleton.set_bone_pose_position(links[i], here.lerp(next, part))
		skeleton.set_bone_pose_rotation(links[i], Quaternion(Vector3.RIGHT, bend * part))


## Where the turret and the barrel point: radians, [param recoil] in metres.
func aim(yaw: float, pitch: float, recoil := 0.0) -> void:
	skeleton.set_bone_pose_rotation(_bones["turret"], Quaternion(Vector3.UP, yaw))
	skeleton.set_bone_pose_rotation(_bones["barrel"], Quaternion(Vector3.RIGHT, pitch))
	var rest := skeleton.get_bone_rest(_bones["barrel"])
	skeleton.set_bone_pose_position(_bones["barrel"], rest.origin + Vector3(0, 0, recoil))


## The barrel's own place in the world; it points along -Z.
func barrel_transform() -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(_bones["barrel"])


func muzzle() -> Vector3:
	return barrel_transform() * Vector3(0, 0, muzzle_z)


func turret_transform() -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(_bones["turret"])


## The turret's place in the tank itself, before any turning.
func turret_rest() -> Vector3:
	return skeleton.get_bone_global_rest(_bones["turret"]).origin
