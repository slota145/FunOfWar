extends "res://tests/test_base.gd"
## The soldier in both styles: feet stay above the ground and hands stay on the tool in every pose.


func run() -> void:
	for style: SoldierRig.Style in [SoldierRig.Style.LOW_POLY, SoldierRig.Style.VOXEL]:
		var rig := SoldierRig.new(style)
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
			check(lowest > 0.07, "%s %d: feet above the ground (%.2f)" % [pose, style, lowest])
			check(loosest < 0.10, "%s %d: hands on the tool (%.2f)" % [pose, style, loosest])
		rig.free()


func _bone(rig: SoldierRig, bone: String) -> Transform3D:
	return rig.skeleton.get_bone_global_pose(rig.skeleton.find_bone(bone))
