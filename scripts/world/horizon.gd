class_name Horizon
extends Node3D
## The country beyond the edge of the field: meadows, fields, woods and blue hills. Only to look at.

const AROUND := 120
## Metres beyond the edge, how high the hills are there, and how much they dissolve in the haze.
const RINGS: Array[Vector3] = [Vector3(-0.3, 0, 0), Vector3(0.1, 0, 0), Vector3(5, 0.6, 0), Vector3(16, 1.5, 0), Vector3(34, 3.0, 0.04), Vector3(60, 7.0, 0.12),
	Vector3(95, 13.0, 0.28), Vector3(130, 22.0, 0.48), Vector3(170, 33.0, 0.68), Vector3(215, 36.0, 0.82)]
const HAZE := Color("a9bcc0")
const SHORE := Color("b39a64")
const TREES := 1300


## [param sea]: north of this the land goes down into the water; without it there is land all around.
func _init(terrain: Terrain, noise: FastNoiseLite, sea := -INF) -> void:
	var reach := terrain.reach()
	var points: Array[PackedVector3Array] = []
	for ring in RINGS:
		var row := PackedVector3Array()
		for i in AROUND:
			var out := _way(i)
			var at := out * (reach + ring.x)
			var h := terrain.height_at(clampf(at.x, -reach + 0.1, reach - 0.1), clampf(at.y, -reach + 0.1, reach - 0.1))
			h = (maxf(h, 0.2) if h > -0.4 else h) * smoothstep(60.0, 0.0, ring.x) + (-3.5 if ring.x < 0.0 else 0.0)
			h += ring.y * (0.75 + noise.get_noise_2d(at.x * 0.45, at.y * 0.45) * 1.5)
			if sea > -INF:
				h = lerpf(-6.0, h, smoothstep(sea - 14.0, sea + 24.0, at.y))
			row.append(Vector3(at.x, h, at.y))
		points.append(row)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in RINGS.size() - 1:
		for i in AROUND:
			var j := (i + 1) % AROUND
			var middle := points[r][i]
			# strips of fields and meadows
			var patch := noise.get_noise_2d(floorf(middle.x / 17.0) * 90.0, floorf(middle.z / 17.0) * 70.0)
			var color := Color("71893f")
			if r > 2:
				color = Color("b39a4e") if patch > 0.22 else Color("8a9a4a") if patch > 0.05 else Color("5d7a3a") if patch < -0.22 else color
			if middle.y < -0.2 and middle.z < sea + 22.0:
				color = SHORE
			var a := color.lerp(HAZE, RINGS[r].z)
			var b := color.lerp(HAZE, RINGS[r + 1].z)
			for one: Array in [[points[r][i], a], [points[r + 1][i], b], [points[r + 1][j], b], [points[r][i], a], [points[r + 1][j], b], [points[r][j], a]]:
				tool.set_color(one[1])
				tool.add_vertex(one[0])
	tool.generate_normals()
	var ground := MeshInstance3D.new()
	ground.mesh = tool.commit()
	ground.material_override = LowPoly.material()
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	_add_trees(points, noise)


## The direction of a point on a square around the field.
static func _way(i: int) -> Vector2:
	var angle := TAU * i / AROUND
	var out := Vector2(cos(angle), sin(angle))
	return out / maxf(absf(out.x), absf(out.y))


func _add_trees(points: Array[PackedVector3Array], noise: FastNoiseLite) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var places := {false: [], true: []}
	for k in TREES * 3:
		var r := rng.randi_range(2, 6)
		var i := rng.randi() % AROUND
		var j := (i + 1) % AROUND
		var across := rng.randf()
		var at := points[r][i].lerp(points[r][j], across).lerp(points[r + 1][i].lerp(points[r + 1][j], across), rng.randf())
		if noise.get_noise_2d(at.x * 1.1 + 50.0, at.z * 1.1) < 0.06 or at.y < 0.2 or places[false].size() + places[true].size() >= TREES:
			continue
		var color := (Color("3f6a35") if k % 2 else Color("6d8a3d")).lerp(HAZE, RINGS[r].z).darkened(rng.randf() * 0.15)
		places[k % 2 == 1].append([Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.6, 1.0)), at - Vector3(0, 0.3, 0)), color])
	for spruce: bool in places:
		var s := LowPoly.new()
		if spruce:
			s.prism(Vector3(0, 0.6, 0), 1.35, 0.0, 5.6, 6, Color.WHITE)
		else:
			s.prism(Vector3(0, 0, 0), 0.22, 0.18, 1.8, 5, Color("6e5a44"))
			s.prism(Vector3(0, 1.5, 0), 0.9, 1.75, 1.3, 7, Color(0.85, 0.85, 0.85))
			s.prism(Vector3(0, 2.8, 0), 1.75, 0.7, 1.7, 7, Color.WHITE)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = s.commit()
		many.instance_count = places[spruce].size()
		for i in many.instance_count:
			many.set_instance_transform(i, places[spruce][i][0])
			many.set_instance_color(i, places[spruce][i][1])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = LowPoly.material()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
