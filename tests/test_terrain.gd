extends "res://tests/test_base.gd"
## The ground can be dug, piled up and blown up within limits, and its mesh follows.


func run() -> void:
	var terrain: Node3D = load("res://scripts/world/terrain.gd").new()
	root.add_child(terrain)
	terrain.setup(2, func(_x: float, _z: float) -> float: return 0.5, func(_x: float, _z: float) -> int: return 0)
	check(absf(terrain.height_at(1.0, 1.0) - 0.5) < 0.01 and terrain.reach() == 8.0, "flat ground of the asked size")
	check(terrain._nodes[0].mesh.surface_get_array_len(0) == 6, "a flat chunk is one rectangle")
	var hit: Vector3 = terrain.raycast(Vector3(0, 10, 0), Vector3(2, -10, 0))
	check(hit != Vector3.INF and absf(hit.y - 0.5) < 0.15, "a ray finds the ground (%.2f)" % hit.y)
	check(terrain.raycast(Vector3(0, 10, 0), Vector3(5, 9, 0)) == Vector3.INF, "a ray into the sky does not")

	var at := Vector3(0.1, 0.5, 0.1)
	check(terrain.dig(at, 0.5) > 6 and absf(terrain.height_at(0.1, 0.1) - 0.25) < 0.01, "a shovel takes one voxel off")
	for i in 30:
		terrain.dig(at, 0.5)
	check(terrain.change_at(0.1, 0.1) >= -1.5 and terrain.change_at(0.1, 0.1) < -1.0, "digging ends at some depth")
	for i in 30:
		terrain.pile(Vector3(3, 0, 3), 0.5, 8)
	check(terrain.change_at(3.0, 3.0) > 0.5 and terrain.change_at(3.0, 3.0) <= 1.0, "a heap grows, but not forever")
	terrain.crater(Vector3(-4, 0.5, -4), 1.2)
	for i in 12:
		terrain.crater(Vector3(5, terrain.height_at(5, 5), 5), 1.0)
	check(terrain.change_at(5.0, 5.0) >= -0.8, "twelve blasts in one place make no pit (%.2f)" % terrain.change_at(5.0, 5.0))
	check(terrain.change_at(-4.0, -4.0) <= -0.5 and terrain.kind_at(-4.0, -4.0) == 3, "a blast leaves a scorched crater")
	terrain.flush()
	check(_outwards(terrain), "all faces look outwards")
	terrain.free()


## Every triangle turns clockwise around its own normal.
func _outwards(terrain: Node3D) -> bool:
	var ok := true
	for node: MeshInstance3D in terrain._nodes:
		var arrays := node.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in range(0, points.size(), 3):
			var facing := (points[i + 2] - points[i]).cross(points[i + 1] - points[i])
			ok = ok and facing.dot(normals[i]) > 0.0
	return ok
