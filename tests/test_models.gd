extends "res://tests/test_base.gd"
## Every model in assets/models loads, has colours and is light enough for a phone.

const MOST_TRIANGLES := 9000


func run() -> void:
	for file in ResourceLoader.list_directory("res://assets/models"):
		if not file.ends_with(".glb"):
			continue
		var model: Node3D = (load("res://assets/models/" + file) as PackedScene).instantiate()
		var meshes := model.find_children("*", "MeshInstance3D")
		var triangles := 0
		var colored := meshes.size() > 0
		for node: MeshInstance3D in meshes:
			for surface in node.mesh.get_surface_count():
				var arrays := node.mesh.surface_get_arrays(surface)
				triangles += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				colored = colored and arrays[Mesh.ARRAY_COLOR] != null
		check(colored and triangles > 0 and triangles <= MOST_TRIANGLES, "%s: %d triangles" % [file, triangles])
		model.free()
