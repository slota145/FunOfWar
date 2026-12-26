extends "res://tests/test_base.gd"
## Every model in assets/models loads, has colours and right normals, and is light enough for a phone.

const MOST_TRIANGLES := 9000
## Things that are thrown, rolled or seen from below: no side may be missing. All others: tools/holes_check.gd.
const CLOSED: Array[String] = ["barrel", "ammo_crate", "jerrycan", "sandbags_straight", "sandbags_corner", "sandbags_nest",
		"bulldozer", "work_truck", "log", "bench", "signpost", "rock_small", "rock_big"]


func run() -> void:
	for file in ResourceLoader.list_directory("res://assets/models"):
		if not file.ends_with(".glb"):
			continue
		var model: Node3D = (load("res://assets/models/" + file) as PackedScene).instantiate()
		var meshes := model.find_children("*", "MeshInstance3D")
		var triangles := 0
		var wrong := 0.0
		var colored := meshes.size() > 0
		for node: MeshInstance3D in meshes:
			for surface in node.mesh.get_surface_count():
				var arrays := node.mesh.surface_get_arrays(surface)
				triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				wrong = maxf(wrong, _wrongly_lit(arrays))
				colored = colored and arrays[Mesh.ARRAY_COLOR] != null
		check(colored and triangles > 0 and triangles <= MOST_TRIANGLES, "%s: %d triangles" % [file, triangles])
		check(wrong < 0.01, "%s: %.1f%% of the surface is lit the wrong way" % [file, wrong * 100.0])
		if file.trim_suffix(".glb") in CLOSED:
			var open := _open(meshes)
			check(open < 0.012, "%s: closed on all sides (%.1f%%)" % [file, open * 100.0])
		model.free()


## How much of the surface is lit as if it faced another way (0..1).
func _wrongly_lit(arrays: Array) -> float:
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
	return wrong / all


## A closed skin faces all ways alike; how much more of it faces one way (0..1).
func _open(meshes: Array[Node]) -> float:
	var sum := Vector3.ZERO
	var all := 0.0
	for node: MeshInstance3D in meshes:
		var arrays := node.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, index.size(), 3):
			var out := (points[index[i + 2]] - points[index[i]]).cross(points[index[i + 1]] - points[index[i]])
			sum += out
			all += out.length()
	return sum.length() / all
