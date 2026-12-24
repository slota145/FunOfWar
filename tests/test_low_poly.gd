extends "res://tests/test_base.gd"
## Model builder: every face looks outwards (otherwise the shape renders inside out).


func run() -> void:
	var turned := Basis(Vector3.RIGHT, 0.7)
	for shape: String in ["prism", "cone", "box"]:
		var builder := LowPoly.new()
		match shape:
			"prism":
				builder.prism(turned * Vector3(0, -0.5, 0), 0.5, 0.3, 1.0, 7, Color.RED, turned)
			"cone":
				builder.prism(turned * Vector3(0, -0.4, 0), 0.5, 0.0, 1.0, 6, Color.RED, turned)
			"box":
				builder.box(Vector3.ZERO, Vector3(1, 2, 3), Color.RED, turned, 0.6)
		var arrays := builder.commit().surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var ok := not points.is_empty()
		for i in range(0, points.size(), 3):
			var middle := (points[i] + points[i + 1] + points[i + 2]) / 3.0
			# clockwise corners face the viewer in Godot
			var facing := (points[i + 2] - points[i]).cross(points[i + 1] - points[i])
			ok = ok and facing.dot(middle) > 0.0 and normals[i].dot(middle) > 0.0
		check(ok, "%s faces look outwards" % shape)
