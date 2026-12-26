class_name VoxelDamage
extends RefCounted
## One round of destruction, computed on a worker thread on a private copy of the grid. Two kinds:
## a hit (explosions, bullets, rubble: only near the point, quick) and a check (what fell off, slower).
## VoxelBuilding shows the result when it is ready; the frame never waits.

## How much power a voxel stands, by material: plaster, brick, stone, wood, tile, glass, metal, cloth, concrete.
const STRENGTH: Array[float] = [0.8, 3.5, 7.0, 4.5, 1.1, 0.05, 5.0, 0.7, 13.0]
## Weaker hits than this share of the strength leave no mark at all.
const IGNORED := 0.4
const SAMPLES := 48
const MIN_PIECE := 24
const MAX_PIECES := 8
## Most voxels that one fallen part leaves as a heap.
const MAX_HEAP := 420.0

## In: what to do.
var grid: VoxelGrid
var model: VoxelModel
var chunks: Array[AABB] = []
var cap_chunks := 0
var reach := 24
var wear: Dictionary[int, float] = {}
var blasts: Array[Dictionary] = []
var heaps: Array[Dictionary] = []
var check := false
var with_shapes := true

## Out: what happened.
var removed := 0
var removed_by := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
var samples: Array[Dictionary] = []
var broken_panes := PackedInt32Array()
var falling: Array[Dictionary] = []
var meshes: Dictionary[int, Array] = {}
var shapes: Dictionary[int, PackedVector3Array] = {}
var caps: Dictionary[int, Array] = {}
var layers: Dictionary[int, Image] = {}
## The structure changed, so it must be checked for parts that hang in the air.
var weakened := false
var microseconds := 0

var _rng := RandomNumberGenerator.new()
var _low := Vector3i.MAX
var _high := Vector3i.MIN


func run() -> void:
	var start := Time.get_ticks_usec()
	_rng.seed = hash(grid.cells.size() + blasts.size() * 31 + heaps.size())
	for blast in blasts:
		_blast(blast["cell"], blast["radius"], blast["power"])
	for heap in heaps:
		_heap(heap)
	if check:
		_drop_unsupported()
	_check_panes()
	_rebuild()
	microseconds = Time.get_ticks_usec() - start


func _touch(x: int, y: int, z: int) -> void:
	_low = _low.min(Vector3i(x, y, z))
	_high = _high.max(Vector3i(x, y, z))


func _blast(centre: Vector3, radius: float, power: float) -> void:
	var sooty := power >= 5.0
	var outer := minf(radius * 1.45, radius + 8.0) if sooty else radius
	var low := Vector3i((centre - Vector3.ONE * outer).floor()).clamp(Vector3i.ONE, grid.size - Vector3i.ONE * 2)
	var high := Vector3i((centre + Vector3.ONE * outer).ceil()).clamp(Vector3i.ONE, grid.size - Vector3i.ONE * 2)
	low.y = maxi(0, floori(centre.y - outer))
	_rng.seed = hash(centre)
	var cells := grid.cells
	var bits_z := grid.bits_z
	var wz := grid.words_z
	var nx := grid.size.x
	var nz := grid.size.z
	var strength := PackedFloat32Array()
	for material in model.materials:
		strength.append(STRENGTH[material])
	var noise := PackedFloat32Array()
	for i in 256:
		noise.append(_rng.randf_range(0.8, 1.2))
	var gone := PackedInt32Array()
	var small := radius < 1.5
	for y in range(low.y, high.y + 1):
		var dy := y + 0.5 - centre.y
		for x in range(low.x, high.x + 1):
			var dx := x + 0.5 - centre.x
			var flat := dx * dx + dy * dy
			var half := outer * outer - flat
			if half <= 0.0:
				continue
			half = sqrt(half)
			var z0 := maxi(low.z, floori(centre.z - half))
			var z1 := mini(high.z, floori(centre.z + half))
			@warning_ignore("integer_division")
			var first_word := z0 / VoxelGrid.WORD
			@warning_ignore("integer_division")
			var last_word := z1 / VoxelGrid.WORD
			for word in range(first_word, last_word + 1):
				var bits := bits_z[(y * nx + x) * wz + word]
				if bits == 0:
					continue
				var base := word * VoxelGrid.WORD
				bits &= (1 << clampi(z1 - base + 1, 0, VoxelGrid.WORD)) - 1
				bits &= ~((1 << maxi(z0 - base, 0)) - 1)
				while bits:
					var one := bits & -bits
					bits &= ~one
					var z := base + VoxelGrid.bit_number(one)
					var dz := z + 0.5 - centre.z
					var distance := sqrt(flat + dz * dz)
					var cell := (y * nz + z) * nx + x
					var value := cells[cell]
					var stands := strength[value & 63]
					# lumps of 2 x 2 x 2 voxels break off together
					var spread := noise[((x >> 1) * 37 + (y >> 1) * 91 + (z >> 1) * 53) & 255]
					var force := 0.0
					if small:
						force = power if distance < 0.9 else 0.0
					else:
						force = power * (1.0 - distance * spread / radius)
					if force >= stands * IGNORED:
						var before: float = wear.get(cell, 0.0)
						if force + before >= stands:
							gone.append(cell)
							continue
						wear[cell] = before + force
					if sooty and distance < outer * spread:
						var soot := 3 if distance < radius else 2 if distance < radius * 1.18 else 1
						if soot > value >> 6:
							cells[cell] = (value & 63) | (soot << 6)
							_touch(x, y, z)
	# panes go with the slightest blast
	for i in range(0, model.panes.size(), 8):
		var box := AABB(Vector3(model.panes[i], model.panes[i + 1], model.panes[i + 2]), Vector3.ZERO)
		box = box.expand(Vector3(model.panes[i + 3], model.panes[i + 4], model.panes[i + 5]) + Vector3.ONE)
		var nearest := centre.clamp(box.position, box.end)
		if nearest.distance_to(centre) < maxf(radius * (1.6 if sooty else 1.0), 0.6):
			_break_pane(i)
	var every := maxi(1, floori(gone.size() / float(SAMPLES)))
	var points := PackedVector3Array()
	var values := PackedByteArray()
	for i in gone.size():
		var cell := gone[i]
		var x := cell % nx
		@warning_ignore("integer_division")
		var rest := cell / nx
		var z := rest % nz
		@warning_ignore("integer_division")
		var y := rest / nz
		var entry := cells[cell] & 63
		removed_by[model.materials[entry]] += 1
		if i % every == 0:
			samples.append({"cell": Vector3(x, y, z) + Vector3.ONE * 0.5, "entry": entry, "from": centre, "power": power})
		wear.erase(cell)
		points.append(Vector3(x, y, z))
		values.append(cells[cell])
		grid.put(x, y, z, 0)
		_touch(x, y, z)
	if gone.size() > 120:
		_heap({"cells": points, "values": values, "drop": 0.0})
	removed += gone.size()
	if gone.size() > 6 or removed_by[VoxelModel.BRICK] + removed_by[VoxelModel.WOOD] + removed_by[VoxelModel.STONE] \
			+ removed_by[VoxelModel.CONCRETE] > 0:
		weakened = true


func _break_pane(i: int) -> void:
	var panes := model.panes
	if grid.value(panes[i], panes[i + 1], panes[i + 2]) & 63 != VoxelModel.PANE and broken_panes.has(i):
		return
	var alive := false
	for y in range(panes[i + 1], panes[i + 4] + 1):
		for z in range(panes[i + 2], panes[i + 5] + 1):
			for x in range(panes[i], panes[i + 3] + 1):
				if grid.value(x, y, z) & 63 == VoxelModel.PANE:
					alive = true
					grid.put(x, y, z, 0)
					_touch(x, y, z)
	if alive and not broken_panes.has(i):
		broken_panes.append(i)


## A pane whose frame is gone breaks too.
func _check_panes() -> void:
	if removed == 0 and falling.is_empty():
		return
	var panes := model.panes
	for i in range(0, panes.size(), 8):
		var low := Vector3i(panes[i], panes[i + 1], panes[i + 2])
		var high := Vector3i(panes[i + 3], panes[i + 4], panes[i + 5])
		if grid.value(low.x, low.y, low.z) & 63 != VoxelModel.PANE:
			continue
		var along := 2 if low.x == high.x else 0
		var held := 0
		var around := 0
		for y in range(low.y, high.y + 1):
			for side in 2:
				var at := low if side == 0 else high
				at.y = y
				at[along] += -1 if side == 0 else 1
				around += 1
				held += 1 if grid.value(at.x, at.y, at.z) & 63 != 0 else 0
		if held * 2 < around:
			_break_pane(i)


## Rubble of a part that landed: some of its voxels stay in the grid as a heap.
func _heap(heap: Dictionary) -> void:
	var points: PackedVector3Array = heap["cells"]
	var values: PackedByteArray = heap["values"]
	var drop: float = heap["drop"]
	var most := grid.size - Vector3i.ONE * 3
	var share := minf(0.3, MAX_HEAP / float(points.size()))
	for i in points.size():
		if _rng.randf() > share or values[i] & 63 == 0:
			continue
		var x := clampi(int(points[i].x) + _rng.randi_range(-3, 3), 2, most.x)
		var z := clampi(int(points[i].z) + _rng.randi_range(-3, 3), 2, most.z)
		var y := clampi(int(points[i].y - drop) + (6 if drop > 0.0 else 0), 1, most.y)
		if grid.value(x, y, z) & 63:
			continue
		y = _floor_below(x, y, z)
		# roll down the slope of the heap
		for tries in 4:
			var best := y
			var to := Vector2i(x, z)
			for side: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var sx := clampi(x + side.x, 2, most.x)
				var sz := clampi(z + side.y, 2, most.z)
				if grid.value(sx, y, sz) & 63:
					continue
				var lower := _floor_below(sx, y, sz)
				if lower < best - 1:
					best = lower
					to = Vector2i(sx, sz)
			if best == y:
				break
			x = to.x
			z = to.y
			y = best
		grid.put(x, y, z, (values[i] & 63) | (_rng.randi_range(0, 1) << 6))
		_touch(x, y, z)


func _floor_below(x: int, y: int, z: int) -> int:
	while y > 0 and grid.value(x, y - 1, z) & 63 in [0, VoxelModel.PANE]:
		y -= 1
	return y


func _drop_unsupported() -> void:
	var loose := grid.unsupported(reach)
	if loose.is_empty():
		return
	var all := grid.pieces(loose)
	for number in all.size():
		var points := all[number]
		var values := PackedByteArray()
		values.resize(points.size())
		var low := points[0]
		var high := points[0]
		for i in points.size():
			var p := points[i]
			values[i] = grid.cells[grid.index(int(p.x), int(p.y), int(p.z))]
			low = low.min(p)
			high = high.max(p)
			grid.put(int(p.x), int(p.y), int(p.z), 0)
		_touch(int(low.x), int(low.y), int(low.z))
		_touch(int(high.x), int(high.y), int(high.z))
		removed += points.size()
		if points.size() < MIN_PIECE or falling.size() >= MAX_PIECES:
			for i in range(0, points.size(), maxi(4, floori(points.size() / 12.0))):
				if samples.size() < SAMPLES:
					samples.append({"cell": points[i] + Vector3.ONE * 0.5, "entry": values[i] & 63, "from": points[i], "power": 0.0})
			continue
		falling.append({"cells": points, "values": values, "low": low, "high": high})
	# shapes and the way down, once every loose voxel is out of the grid
	for piece in falling:
		var points: PackedVector3Array = piece["cells"]
		var values: PackedByteArray = piece["values"]
		var low: Vector3 = piece["low"]
		var high: Vector3 = piece["high"]
		var own := VoxelGrid.new()
		own.setup_empty(Vector3i(high - low) + Vector3i.ONE * 3)
		for i in points.size():
			var p := points[i] - low + Vector3.ONE
			own.put(int(p.x), int(p.y), int(p.z), values[i])
		var middle := (high - low) * 0.5 + Vector3.ONE * 1.5
		piece["grid"] = own
		piece["origin"] = middle
		piece["mesh"] = own.mesh_all(middle)
		var ways: Array[int] = []
		for i in range(0, points.size(), maxi(1, floori(points.size() / 90.0))):
			var p := Vector3i(points[i])
			ways.append(p.y - _floor_below(p.x, p.y, p.z))
		ways.sort()
		@warning_ignore("integer_division")
		var way := ways[ways.size() / 4]
		piece["drop"] = float(maxi(way, 1))


func _rebuild() -> void:
	if _high.x < _low.x:
		return
	for y in range(_low.y, _high.y + 1):
		layers[y] = grid.layer_image(y)
	# a voxel on the edge of a chunk also changes the faces of its neighbour
	var touched := AABB(Vector3(_low) - Vector3.ONE, Vector3(_high - _low) + Vector3.ONE * 3.0)
	for i in chunks.size():
		var box := chunks[i]
		if not box.intersects(touched):
			continue
		var arrays := grid.mesh(Vector3i(box.position), Vector3i(box.end), model.origin)
		meshes[i] = arrays
		if with_shapes:
			shapes[i] = VoxelGrid.triangles(arrays) if not arrays.is_empty() else PackedVector3Array()
		if i < cap_chunks:
			caps[i] = grid.mesh(Vector3i(box.position), Vector3i(box.end), model.origin, true)
