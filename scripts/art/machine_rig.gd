class_name MachineRig
extends TankRig
## A machine from tools/blender/work_vehicles.py. Its parts can be mounted one after another, as people do in the workshop.

## Bones (or beginnings of their names) in the order in which they are mounted; the frame is there from the first blow.
const PARTS := {
	"work_truck": [["wheel"], ["hood"], ["cab"], ["bed"]],
	"bulldozer": [["wheel", "track"], ["engine"], ["seat"], ["blade"]],
	"crane": [["wheel", "track"], ["turret"], ["gantry"], ["boom"]],
	# made in the factory
	"medium_tank": [["wheel"], ["track"], ["turret"], ["barrel"]],
	"heavy_tank": [["wheel"], ["track"], ["turret"], ["barrel"]],
	"heavy_gun": [["mount"], ["barrel"], ["tube"]],
}

var kind := ""
var _mounted := -1


func _init(what: String) -> void:
	super(what)
	kind = what
	for track in _tracks:
		var wheels: Array[Vector2] = track["wheels"]
		for i in wheels.size():
			var high := skeleton.get_bone_global_rest(int(wheels[i].x)).origin.y
			wheels[i].y = clampf(high, 0.15, 0.5) if high < 0.7 else 0.08


## Shows as many parts as belong to this share of the work.
func mount(share: float) -> void:
	var groups: Array = PARTS[kind]
	var count := floori(share * (groups.size() + 1)) if share < 1.0 else groups.size()
	if count == _mounted:
		return
	_mounted = count
	visible = share > 0.0
	for bone: String in _bones:
		var there := true
		for i in range(count, groups.size()):
			for beginning: String in groups[i]:
				there = there and not bone.begins_with(beginning)
		skeleton.set_bone_pose_scale(_bones[bone], Vector3.ONE if there else Vector3.ONE * 0.001)


func mounted() -> int:
	return _mounted


func turn(bone: String, by: Quaternion) -> void:
	skeleton.set_bone_pose_rotation(_bones[bone], by)
