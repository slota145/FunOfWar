extends "res://tests/test_base.gd"
## The heavy guns and trucks: bones where the game expects them, a barrel that can be raised without hitting the ground,
## wheels on the road, covers that fit, and normals that agree with the faces.

const GUNS: Array[String] = ["heavy_gun", "enemy_heavy_gun"]
const TRUCKS := {"truck": 3, "enemy_truck": 2}


func run() -> void:
	for gun in GUNS:
		_check_gun(gun)
	for truck: String in TRUCKS:
		_check_truck(truck, TRUCKS[truck])
	for file: String in GUNS + TRUCKS.keys() + ["truck_cover", "enemy_truck_cover", "heavy_shell", "heavy_shell_case"]:
		check(_worst_normals(file) < 0.01, "%s: normals agree with the faces" % file)


func _check_gun(file: String) -> void:
	var model := _load(file)
	var skeleton := _skeleton(model)
	var parents := {"base": "", "mount": "base", "barrel": "mount", "tube": "barrel"}
	check(_parents(skeleton) == parents, "%s: bones %s" % [file, parents.keys()])
	var pivot := skeleton.get_bone_global_rest(skeleton.find_bone("barrel")).origin
	check(pivot.is_equal_approx(Vector3(0, 1.69, 0.6)), "%s: trunnions at %s" % [file, pivot])
	var mount := skeleton.get_bone_global_rest(skeleton.find_bone("mount")).origin
	check(Vector2(mount.x, mount.z).length() < 0.001, "%s: turns around the middle of the pedestal" % file)
	var points := _points_of(model, ["barrel", "tube"])
	var muzzle := points[0]
	for point in points:
		if point.z < muzzle.z:
			muzzle = point
	var ends := {}
	for degrees: int in [-3, 80]:
		var turn := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(degrees)), pivot) * Transform3D(Basis.IDENTITY, -pivot)
		var lowest := 10.0
		for point in points:
			lowest = minf(lowest, (turn * point).y)
		ends[degrees] = (turn * muzzle).y
		check(lowest > 0.5, "%s: at %d degrees the barrel stays above the cross (%.2f)" % [file, degrees, lowest])
	check(ends[-3] < pivot.y and ends[80] > 5.0, "%s: the muzzle goes up with a positive pitch" % file)
	model.free()


func _check_truck(file: String, axles: int) -> void:
	var model := _load(file)
	var skeleton := _skeleton(model)
	var parents := {"body": ""}
	for i in axles:
		parents["wheel_l_%d" % i] = "body"
		parents["wheel_r_%d" % i] = "body"
	check(_parents(skeleton) == parents, "%s: a body and %d wheels" % [file, axles * 2])
	var rolls := true
	for bone: String in parents:
		if bone == "body":
			continue
		var axle := skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin
		rolls = rolls and signf(axle.x) == (-1.0 if bone.contains("_l_") else 1.0)
		var box := AABB(axle, Vector3.ZERO)
		for point in _points_of(model, [bone]):
			box = box.expand(point)
		# round about its axle and standing on the ground
		rolls = rolls and absf(box.position.y) < 0.02 and absf(box.get_center().z - axle.z) < 0.02
	check(rolls, "%s: every wheel turns on its axle and touches the ground" % file)
	var front := skeleton.get_bone_global_rest(skeleton.find_bone("wheel_l_0")).origin.z
	check(front < -1.5, "%s: wheel 0 is the front one" % file)
	var truck := _box(model)
	var cover := _load(file + "_cover")
	var canvas := _box(cover)
	check(absf(truck.size.z - 5.8) < 0.15, "%s: %.2f m long" % [file, truck.size.z])
	check(canvas.end.y > truck.end.y and canvas.position.y > 1.5 and absf(canvas.end.z - truck.end.z) < 0.2,
		"%s: the cover sits over the bed" % file)
	model.free()
	cover.free()


func _load(file: String) -> Node3D:
	return (load("res://assets/models/%s.glb" % file) as PackedScene).instantiate()


func _skeleton(model: Node3D) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D")[0]


func _parents(skeleton: Skeleton3D) -> Dictionary:
	var out := {}
	for i in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(i)
		out[String(skeleton.get_bone_name(i))] = "" if parent < 0 else String(skeleton.get_bone_name(parent))
	return out


func _mesh(model: Node3D) -> MeshInstance3D:
	return model.find_children("*", "MeshInstance3D")[0]


func _box(model: Node3D) -> AABB:
	return _mesh(model).mesh.get_aabb()


## The points that belong to these bones (every point of a vehicle follows exactly one).
func _points_of(model: Node3D, bones: Array[String]) -> PackedVector3Array:
	var instance := _mesh(model)
	var skeleton := _skeleton(model)
	var arrays := instance.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per_point := binds.size() / points.size()
	var out := PackedVector3Array()
	for i in points.size():
		for k in per_point:
			if weights[i * per_point + k] < 0.5:
				continue
			var bind := binds[i * per_point + k]
			var bone := String(instance.skin.get_bind_name(bind))
			if bone.is_empty():
				bone = String(skeleton.get_bone_name(instance.skin.get_bind_bone(bind)))
			if bone in bones:
				out.append(points[i])
	return out


## How much of the surface has normals that look elsewhere than its faces (0..1).
func _worst_normals(file: String) -> float:
	var model := _load(file)
	var arrays := _mesh(model).mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var wrong := 0.0
	var all := 0.0
	for i in range(0, index.size(), 3):
		var a := points[index[i]]
		var out := (points[index[i + 2]] - a).cross(points[index[i + 1]] - a)
		all += out.length()
		if out.normalized().dot(normals[index[i]]) < 0.5:
			wrong += out.length()
	model.free()
	return wrong / all
