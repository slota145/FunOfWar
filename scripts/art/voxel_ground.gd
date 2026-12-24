class_name VoxelGround
extends RefCounted
## Terrain mesh made of voxel columns: a height function snapped to voxels, only visible faces, coloured
## per face. For small, static scenes such as the menu diorama.

const VOXEL := 0.2


## [param height] (x, z) -> metres, [param color] (x, z, y, is_top) -> Color, both sampled at column centres.
static func build(area: Rect2, floor_y: float, height: Callable, color: Callable) -> ArrayMesh:
	var nx := roundi(area.size.x / VOXEL)
	var nz := roundi(area.size.y / VOXEL)
	var tops := PackedFloat32Array()
	tops.resize(nx * nz)
	for z in nz:
		for x in nx:
			var h: float = height.call(area.position.x + (x + 0.5) * VOXEL, area.position.y + (z + 0.5) * VOXEL)
			tops[z * nx + x] = snappedf(h, VOXEL)
	var shape := LowPoly.new()
	for z in nz:
		for x in nx:
			var top := tops[z * nx + x]
			var x0 := area.position.x + x * VOXEL
			var z0 := area.position.y + z * VOXEL
			var x1 := x0 + VOXEL
			var z1 := z0 + VOXEL
			var cx := x0 + VOXEL * 0.5
			var cz := z0 + VOXEL * 0.5
			shape.quad(Vector3(x0, top, z0), Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x0, top, z1),
				color.call(cx, cz, top, true))
			var sides := [
				[x - 1, z, Vector3(x0, 0, z0), Vector3(x0, 0, z1)],
				[x + 1, z, Vector3(x1, 0, z1), Vector3(x1, 0, z0)],
				[x, z - 1, Vector3(x1, 0, z0), Vector3(x0, 0, z0)],
				[x, z + 1, Vector3(x0, 0, z1), Vector3(x1, 0, z1)],
			]
			for side: Array in sides:
				var inside: bool = side[0] >= 0 and side[0] < nx and side[1] >= 0 and side[1] < nz
				var bottom := tops[side[1] * nx + side[0]] if inside else floor_y
				var y := top
				while y > bottom + 0.001:
					var up := Vector3.UP * y
					var down := Vector3.UP * (y - VOXEL)
					shape.quad(side[2] + up, side[3] + up, side[3] + down, side[2] + down,
						color.call(cx, cz, y - VOXEL * 0.5, false))
					y -= VOXEL
	return shape.commit()
