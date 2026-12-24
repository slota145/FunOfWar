class_name VoxelSoldierModel
extends SoldierModel
## The same soldier built of 5 cm voxels, on the same joints. For comparing styles with the author;
## the style that is not chosen gets removed.

const V := 0.05


func _init(uniform := Color("6f7346"), helmet := Color("4c5233")) -> void:
	super(uniform, helmet)
	for joint: Node3D in [body, head, arm_l, arm_r, leg_l, leg_r]:
		for child in joint.get_children():
			if child is MeshInstance3D:
				joint.remove_child(child)
				child.free()
	var dark := uniform.darkened(0.18)

	var torso := {}
	_fill(torso, Vector3i(-4, 0, -3), Vector3i(8, 11, 6), uniform)
	_fill(torso, Vector3i(-4, 0, -3), Vector3i(8, 2, 6), STRAP)
	for x: int in [-3, 2]:
		_fill(torso, Vector3i(x, 2, -3), Vector3i(1, 9, 6), STRAP)
	for x: int in [-4, 2]:
		_fill(torso, Vector3i(x, 1, -4), Vector3i(2, 2, 1), STRAP.lightened(0.12))
	_fill(torso, Vector3i(-3, 4, 3), Vector3i(6, 6, 2), Color("8a7a50"))
	_fill(torso, Vector3i(-4, 10, 3), Vector3i(8, 2, 2), Color("9c9270"))
	_build(torso, body)

	var skull := {}
	_fill(skull, Vector3i(-3, 0, -3), Vector3i(6, 6, 6), SKIN)
	_fill(skull, Vector3i(-1, 2, -4), Vector3i(2, 1, 1), SKIN.darkened(0.12))
	for x: int in [-2, 1]:
		_fill(skull, Vector3i(x, 3, -3), Vector3i(1, 1, 1), Color("2a211c"))
	_fill(skull, Vector3i(-1, 1, -3), Vector3i(2, 1, 1), Color("6b4a2c"))
	_fill(skull, Vector3i(-4, 5, -4), Vector3i(8, 1, 8), helmet.darkened(0.1))
	_fill(skull, Vector3i(-3, 6, -4), Vector3i(6, 1, 8), helmet)
	_fill(skull, Vector3i(-4, 6, -3), Vector3i(8, 1, 6), helmet)
	_fill(skull, Vector3i(-3, 7, -3), Vector3i(6, 1, 6), helmet)
	_fill(skull, Vector3i(-2, 8, -2), Vector3i(4, 1, 4), helmet)
	_build(skull, head)

	for side: int in [-1, 1]:
		var sleeve := {}
		_fill(sleeve, Vector3i(-1, -9, -1), Vector3i(2, 10, 3), dark)
		_fill(sleeve, Vector3i(-1, -11, -1), Vector3i(2, 2, 2), SKIN)
		_build(sleeve, arm_l if side < 0 else arm_r)
		var trouser := {}
		_fill(trouser, Vector3i(-2, -10, -2), Vector3i(4, 10, 4), dark.darkened(0.08))
		_fill(trouser, Vector3i(-2, -15, -2), Vector3i(4, 5, 4), BOOTS)
		_fill(trouser, Vector3i(-2, -15, -4), Vector3i(4, 2, 2), BOOTS)
		_build(trouser, leg_l if side < 0 else leg_r)


static func _fill(voxels: Dictionary, from: Vector3i, size: Vector3i, color: Color) -> void:
	for x in size.x:
		for y in size.y:
			for z in size.z:
				voxels[from + Vector3i(x, y, z)] = color


## Only faces without a neighbour; every voxel gets a slightly different shade.
static func _build(voxels: Dictionary, joint: Node3D) -> void:
	var shape := LowPoly.new()
	for cell: Vector3i in voxels:
		var color: Color = voxels[cell]
		color = color.lightened(float(hash(cell) % 100) / 100.0 * 0.09)
		var centre := (Vector3(cell) + Vector3.ONE * 0.5) * V
		for normal: Vector3i in [Vector3i.UP, Vector3i.DOWN, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK]:
			if voxels.has(cell + normal):
				continue
			var n := Vector3(normal)
			var u := Vector3(n.y, n.z, n.x)
			var w := n.cross(u)
			var mid := centre + n * V * 0.5
			var a := u * V * 0.5
			var b := w * V * 0.5
			shape.quad(mid - a - b, mid - a + b, mid + a + b, mid + a - b, color)
	shape.attach(joint)
