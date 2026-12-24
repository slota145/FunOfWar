extends "res://tests/test_base.gd"
## Every model in assets/models loads, has colours and right normals, and is light enough for a phone.

const MOST_TRIANGLES := 9000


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
