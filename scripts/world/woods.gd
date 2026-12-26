class_name Woods
extends Node3D
## Hundreds of things that never move: trees, fences, rocks. They are drawn in groups and looked up by their place,
## so that a whole forest costs little. A tree that falls becomes a thing of its own.

const CELL := 8.0
## Metres along the side of a group that is drawn at once.
const GROUP := 24.0

var _cells := {}
var _groups := {}
## Solid -> [MultiMesh, number in it, model].
var _drawn := {}
var _pictures: Dictionary[String, Array] = {}


## [param half]: of its size, or zero for something one walks through (a bush).
func add(model: String, kind: String, at: Vector3, basis_: Basis, half: Vector3, yaw := 0.0) -> Battlefield.Solid:
	var solid: Battlefield.Solid = null
	if half != Vector3.ZERO:
		solid = Battlefield.Solid.new()
		solid.kind = kind
		solid.at = at
		solid.half = half
		solid.yaw = yaw
		var wide := Vector2(half.x, half.z).length()
		for x in range(floori((at.x - wide) / CELL), floori((at.x + wide) / CELL) + 1):
			for z in range(floori((at.z - wide) / CELL), floori((at.z + wide) / CELL) + 1):
				_cells.get_or_add(Vector2i(x, z), []).append(solid)
	var key := [model, floori(at.x / GROUP), floori(at.z / GROUP)]
	_groups.get_or_add(key, []).append([Transform3D(basis_, at), solid])
	return solid


## Draws everything that was added.
func finish() -> void:
	for key: Array in _groups:
		var things: Array = _groups[key]
		var picture := _picture(key[0])
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = picture[0]
		many.instance_count = things.size()
		for i in things.size():
			many.set_instance_transform(i, (things[i][0] as Transform3D) * (picture[1] as Transform3D))
			if things[i][1]:
				_drawn[things[i][1]] = [many, i, key[0], things[i][0]]
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = LowPoly.material()
		add_child(node)
	_groups.clear()


func _picture(model: String) -> Array:
	if not _pictures.has(model):
		var scene: Node3D = (load("res://assets/models/%s.glb" % model) as PackedScene).instantiate()
		var mesh: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var at := Transform3D.IDENTITY
		var up: Node = mesh
		while up != scene:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		_pictures[model] = [mesh.mesh, at]
		scene.free()
	return _pictures[model]


## Everything solid near a point; [param into] gets it.
func near(at: Vector3, radius: float, into: Array[Battlefield.Solid]) -> void:
	for x in range(floori((at.x - radius) / CELL), floori((at.x + radius) / CELL) + 1):
		for z in range(floori((at.z - radius) / CELL), floori((at.z + radius) / CELL) + 1):
			for solid: Battlefield.Solid in _cells.get(Vector2i(x, z), []):
				if not solid in into:
					into.append(solid)


## Everything in the cells under a straight line.
func along(from: Vector3, to: Vector3) -> Array[Battlefield.Solid]:
	var out: Array[Battlefield.Solid] = []
	if _cells.is_empty():
		return out
	var steps := ceili(Vector2(to.x - from.x, to.z - from.z).length() / (CELL * 0.45)) + 1
	var before := Vector2i(1 << 20, 0)
	for i in steps + 1:
		var p := from.lerp(to, float(i) / steps)
		var cell := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
		if cell != before:
			before = cell
			for solid: Battlefield.Solid in _cells.get(cell, []):
				if solid.at.y + solid.half.y * 2.0 > minf(from.y, to.y):
					out.append(solid)
	return out


func all() -> Array:
	return _drawn.keys()


func has(solid: Battlefield.Solid) -> bool:
	return _drawn.has(solid)


func model_of(solid: Battlefield.Solid) -> String:
	return _drawn[solid][2]


## Takes one out of its group and gives it a node of its own, to fall over.
func release(solid: Battlefield.Solid) -> void:
	if not _drawn.has(solid):
		return
	var one: Array = _drawn[solid]
	(one[0] as MultiMesh).set_instance_transform(one[1], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), solid.at - Vector3(0, 20, 0)))
	_drawn.erase(solid)
	solid.node = SoldierRig.load_model(one[2], self)
	solid.node.transform = one[3]
