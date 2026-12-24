extends "res://tests/test_base.gd"
## The soldiers: every body has the same bones, feet stay above the ground and hands stay on the tool in every pose.

const BODIES: Array[String] = ["soldier", "machine_gunner", "engineer", "medic", "officer", "mechanic", "cook", "tanker", "carrier"]
const LIMBS: Array[String] = ["arm", "forearm", "hand", "thigh", "shin", "foot"]
const MOST_TRIANGLES := 5500


func run() -> void:
	var rig := SoldierRig.new()
	root.add_child(rig)
	for pose: String in ["pose_stand", "pose_walk", "pose_shoot", "pose_dig"]:
		var lowest := 1.0
		var loosest := 0.0
		for i in 70:
			rig.call(pose, i * 0.05)
			var tool_held := rig.rifle if rig.rifle.visible else rig.shovel
			for side: String in ["l", "r"]:
				lowest = minf(lowest, _bone(rig, "foot_" + side).origin.y)
				var palm := _bone(rig, "hand_" + side) * Vector3(0, -0.09, 0)
				var on_tool := tool_held.transform.affine_inverse() * palm
				loosest = maxf(loosest, Vector2(on_tool.x, on_tool.y).length())
		check(lowest > 0.07, "%s: feet above the ground (%.2f)" % [pose, lowest])
		check(loosest < 0.10, "%s: hands on the tool (%.2f)" % [pose, loosest])
	_check_bodies(rig.skeleton)
	rig.free()


## Other bodies take the same poses, so their skeletons must match the first soldier's bone by bone.
func _check_bodies(pattern: Skeleton3D) -> void:
	var bones: Array[String] = ["hips", "chest", "head"]
	for limb in LIMBS:
		bones.append_array([limb + "_l", limb + "_r"])
	for army: String in ["", "enemy_"]:
		for name in BODIES:
			var rig := SoldierRig.new(army + name)
			root.add_child(rig)
			var alike := rig.skeleton.get_bone_count() == bones.size()
			for bone in bones:
				var here := rig.skeleton.find_bone(bone)
				alike = alike and here >= 0 and rig.skeleton.get_bone_global_rest(here).is_equal_approx(
						pattern.get_bone_global_rest(pattern.find_bone(bone)))
			var triangles := 0
			for node: MeshInstance3D in rig.skeleton.find_children("*", "MeshInstance3D", false):
				triangles += node.mesh.get_faces().size() / 3
			check(alike, "%s%s: all bones where the poses expect them" % [army, name])
			check(triangles > 0 and triangles <= MOST_TRIANGLES, "%s%s: %d triangles" % [army, name, triangles])
			rig.free()


func _bone(rig: SoldierRig, bone: String) -> Transform3D:
	return rig.skeleton.get_bone_global_pose(rig.skeleton.find_bone(bone))
