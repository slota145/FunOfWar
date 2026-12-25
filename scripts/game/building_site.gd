class_name BuildingSite
extends Node3D
## A building that people are putting up: it grows layer by layer between scaffolds.

## Voxels of one visible step.
const STEP := 3

var kind := ""
## Closes the site for passers-by once the work has begun.
var solid: Battlefield.Solid
var _data := {}
var _high := 0
var _slabs: Array[MeshInstance3D] = []
var _cap: Array[MeshInstance3D] = []


func _init(what: String) -> void:
	kind = what
	_data = VoxelBuilding._load_kind(what)


## Shows this share of the building.
func grow(share: float) -> void:
	var grid: VoxelGrid = _data["grid"]
	var wanted := mini(grid.size.y - 1, floori(share * grid.size.y / STEP) * STEP)
	if _high == 0:
		_add_scaffolds()
	if wanted <= _high:
		return
	for node in _cap:
		node.queue_free()
	_cap.clear()
	_slabs.append_array(_layer(grid, _high, wanted, false))
	_cap = _layer(grid, _high, wanted, true)
	_high = wanted


func _layer(grid: VoxelGrid, from: int, to: int, cap: bool) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var origin: Vector3 = (_data["model"] as VoxelModel).origin
	var along_x := VoxelGrid.splits(grid.size.x)
	var along_z := VoxelGrid.splits(grid.size.z)
	for i in along_x.size() - 1:
		for j in along_z.size() - 1:
			var mesh := VoxelBuilding._to_mesh(grid.mesh(Vector3i(along_x[i], from, along_z[j]),
				Vector3i(along_x[i + 1], to, along_z[j + 1]), origin, cap))
			if mesh == null:
				continue
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.material_override = _data["material"]
			add_child(node)
			out.append(node)
	return out


## Poles with two floors of planks along both long sides.
func _add_scaffolds() -> void:
	var half: Vector3 = Yard.PLANS[kind]["half"]
	var s := LowPoly.new()
	var wood := Color("a3804f")
	for side: float in [-1.0, 1.0]:
		var x := side * (half.x + 0.12)
		for i in 4:
			var z := lerpf(-half.z, half.z, i / 3.0)
			s.prism(Vector3(x, 0, z), 0.045, 0.04, 3.1, 6, wood.darkened(0.15))
		for y: float in [1.25, 2.5]:
			s.box(Vector3(x, y, 0), Vector3(0.34, 0.05, half.z * 2.0 + 0.3), wood)
	s.attach(self)
