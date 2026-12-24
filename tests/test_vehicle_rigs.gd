extends "res://tests/test_base.gd"
## Vehicles have the bones that the game turns, their wheels come in pairs and stand on the ground.

## Model -> bones it must have besides the wheels ("wheel_l_0", "wheel_r_0", ...), each with its parent ("" = the root).
const TANK := {"hull": "", "turret": "hull", "barrel": "turret"}
const VEHICLES := {
	"medium_tank": TANK,
	"enemy_medium_tank": TANK,
	"heavy_tank": TANK,
	"enemy_heavy_tank": TANK,
}


func run() -> void:
	for vehicle: String in VEHICLES:
		var model: Node3D = (load("res://assets/models/%s.glb" % vehicle) as PackedScene).instantiate()
		var skeletons := model.find_children("*", "Skeleton3D")
		check(skeletons.size() == 1, "%s: one skeleton" % vehicle)
		if skeletons.size() == 1:
			_check_bones(vehicle, skeletons[0])
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
			var lowest := mesh.get_aabb().position.y
			check(absf(lowest) < 0.05, "%s: stands on the ground (%.3f)" % [vehicle, lowest])
		model.free()


func _check_bones(vehicle: String, skeleton: Skeleton3D) -> void:
	var expected: Dictionary = VEHICLES[vehicle]
	for bone: String in expected:
		var index := skeleton.find_bone(bone)
		var parent := ""
		if index >= 0 and skeleton.get_bone_parent(index) >= 0:
			parent = skeleton.get_bone_name(skeleton.get_bone_parent(index))
		check(index >= 0 and parent == expected[bone], "%s: bone %s under \"%s\"" % [vehicle, bone, expected[bone]])
	var left := 0
	var right := 0
	var paired := true
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		if bone.begins_with("wheel_r_"):
			right += 1
		if not bone.begins_with("wheel_l_"):
			continue
		left += 1
		var twin := skeleton.find_bone(bone.replace("wheel_l_", "wheel_r_"))
		var place := skeleton.get_bone_global_rest(i).origin
		paired = paired and twin >= 0 and place.x < 0.0 \
				and skeleton.get_bone_global_rest(twin).origin.is_equal_approx(place * Vector3(-1, 1, 1))
	check(left >= 2 and left == right and paired, "%s: %d wheels on the left, %d on the right, in pairs" % [vehicle, left, right])
