class_name Terrain
extends Node3D
## Ground made of voxel columns that can be dug, blown up and driven over. Heights are whole voxels.
## Changed chunks get their new mesh on worker threads, so a hole shows up a frame or two later.

enum { GRASS, SOIL, ROAD, SCORCHED, RUT, SAND, TRACK, STUBBLE, ROCK, WET }

## Blasts dig no deeper than this many voxels below the first ground.
const CRATER_DEPTH := -3
const VOXEL := 0.25
## Columns along one side of a chunk.
const CHUNK := 32
## Metres around the middle that are drawn before the game begins.
const AT_ONCE := 46.0
const COLORS: Array[Color] = [Color("67823b"), Color("7d5b3a"), Color("a08053"), Color("55452f"), Color("75603d"),
	Color("b8a273"), Color("876843"), Color("a88b48"), Color("8a857b"), Color("93805a")]
const SIDE := Color("7a5a3a")
## Layers of a cliff, from the bottom of the sea upwards, each so many voxels high.
const LAYERS: Array[Color] = [Color("7d7a72"), Color("8d8980"), Color("76695a"), Color("99948a"), Color("827c72"), Color("7f6b55")]
const LAYER := 3
## How far digging and blasts may go from the original ground, in voxels.
const DEEPEST := 6
const HIGHEST := 4

## Columns along one side of the field; the middle of the field is at the origin.
var size := 0
## Farther work waits; switch off to get meshes at once (tests, pictures).
var threaded := true
var _tops := PackedInt32Array()
var _first := PackedInt32Array()
var _kinds := PackedByteArray()
var _nodes: Array[MeshInstance3D] = []
var _dirty := {}
## Chunks that have not been drawn yet: (metres from the middle, chunk), the nearest last.
var _waiting: Array[Vector2] = []
## Running jobs: chunk -> {"task", "out"}.
var _jobs := {}
var _material := ShaderMaterial.new()
var _highest := 0
## Told about every column that is dug, piled up or driven over: (x, z in columns).
var touched: Callable


## [param height] (x, z) -> metres and [param kind] (x, z) -> GRASS..., sampled at column centres.
## With [param baked] they are not asked. Only what lies near the middle is drawn at once, the rest soon after.
func setup(chunks: int, height: Callable, kind: Callable, baked: BakedGround = null) -> void:
	size = chunks * CHUNK
	_tops.resize(size * size)
	_kinds.resize(size * size)
	if baked and baked.tops.size() == size * size:
		for i in size * size:
			_tops[i] = baked.tops[i] - BakedGround.LIFT
		_kinds = baked.kinds.duplicate()
	else:
		_measure(height, kind)
	for top in _tops:
		_highest = maxi(_highest, top)
	_first = _tops.duplicate()
	_highest += HIGHEST
	_material.shader = preload("res://assets/shaders/ground.gdshader")
	var middle := (chunks - 1) * 0.5
	for i in chunks * chunks:
		var node := MeshInstance3D.new()
		node.material_override = _material
		add_child(node)
		_nodes.append(node)
		@warning_ignore("integer_division")
		var far := Vector2(i % chunks - middle, i / chunks - middle).length() * CHUNK * VOXEL
		if far < AT_ONCE:
			_dirty[i] = true
		else:
			_waiting.append(Vector2(far, i))
	_waiting.sort()
	_waiting.reverse()  # the nearest at the end
	_draw_dirty()


## Every row on its own thread.
func _measure(height: Callable, kind: Callable) -> void:
	var rows: Array = []
	rows.resize(size)
	var measure := func(z: int) -> void:
		var tops := PackedInt32Array()
		var kinds := PackedByteArray()
		tops.resize(size)
		kinds.resize(size)
		for x in size:
			var at := _centre(x, z)
			tops[x] = roundi(float(height.call(at.x, at.y)) / VOXEL)
			kinds[x] = kind.call(at.x, at.y)
		rows[z] = [tops, kinds]
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(measure, size, -1, true, "ground"))
	_tops.clear()
	_kinds.clear()
	for row: Array in rows:
		_tops.append_array(row[0])
		_kinds.append_array(row[1])


func _exit_tree() -> void:
	for job: Dictionary in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(job["task"])
	_jobs.clear()


## Half of the field's side in metres.
func reach() -> float:
	return size * VOXEL * 0.5


func height_at(x: float, z: float) -> float:
	return _tops[_index(x, z)] * VOXEL


func kind_at(x: float, z: float) -> int:
	return _kinds[_index(x, z)]


## Depth below (or height above) the original ground in metres.
func change_at(x: float, z: float) -> float:
	var i := _index(x, z)
	return (_tops[i] - _first[i]) * VOXEL


## One bite of a shovel: every column of the disc loses a voxel, down to [param deepest] below the original ground.
## Returns how many did.
func dig(at: Vector3, radius: float, deepest := DEEPEST - 1) -> int:
	var dug := 0
	for i in _disc(at, radius):
		if _tops[i] - _first[i] > -deepest:
			_change(i, -1, SOIL)
			dug += 1
	return dug


## Raises or lowers one column by so many voxels at once (for places that are dug before the game starts).
func shift(x: float, z: float, by: int) -> void:
	_change(_index(x, z), by, SOIL)


## Makes the ground flat at [param y] in a box turned by [param yaw]; from now on that is its original height.
func level(at: Vector3, half: Vector3, yaw: float, y: float) -> void:
	var top := roundi(y / VOXEL)
	for i in _disc(at, Vector2(half.x, half.z).length()):
		@warning_ignore("integer_division")
		var middle := _centre(i % size, i / size)
		var own := (Vector3(middle.x, 0, middle.y) - Vector3(at.x, 0, at.z)).rotated(Vector3.UP, -yaw)
		if absf(own.x) <= half.x and absf(own.z) <= half.z:
			_first[i] = top
			_tops[i] = top
			_change(i, 0, SOIL)


## Throws up to [param count] voxels of soil on a heap, the lowest columns first.
## Holes stay open, and nothing grows higher than [param most] above the original ground.
func pile(at: Vector3, radius: float, count: int, most := HIGHEST - 1) -> void:
	var free: Array = _disc(at, radius)
	free = free.filter(func(i: int) -> bool: return _tops[i] >= _first[i] and _tops[i] - _first[i] < most)
	free.sort_custom(func(a: int, b: int) -> bool: return _tops[a] < _tops[b])
	for i: int in free.slice(0, count):
		_change(i, 1, SOIL)


## A crater with a scorched bowl and a low rim.
## Many of them in one place never make a pit that nobody can leave, nor a wall around it.
func crater(at: Vector3, radius: float) -> void:
	for i in _disc(at, radius * 1.45):
		var x := i % size
		@warning_ignore("integer_division")
		var far := _centre(x, i / size).distance_to(Vector2(at.x, at.z)) / radius
		if far < 1.0:
			var bowl := at.y - radius * 0.62 * sqrt(1.0 - far * far)
			var down := mini(0, roundi(bowl / VOXEL) - _tops[i])
			_change(i, maxi(maxi(down, -3), mini(0, CRATER_DEPTH - _tops[i] + _first[i])), SCORCHED if far < 0.75 else SOIL)
		elif _tops[i] - _first[i] < 1 and randf() < 0.55:
			_change(i, 1, SOIL)


## Tracks press the grass into bare earth.
func rut(at: Vector3) -> void:
	var i := _index(at.x, at.z)
	if _kinds[i] == GRASS:
		_change(i, 0, RUT)


## First point of the ground on the way, or Vector3.INF.
func raycast(from: Vector3, to: Vector3) -> Vector3:
	var way := to - from
	var length := way.length()
	if length < 0.001:
		return Vector3.INF
	var ceiling := _highest * VOXEL
	var start := 0.0
	if from.y > ceiling:
		if to.y > ceiling:
			return Vector3.INF
		start = (from.y - ceiling) / (from.y - to.y)
	var step := 0.12 / length
	var t := start
	while t <= 1.0:
		var p := from + way * t
		if p.y < height_at(p.x, p.z) and absf(p.x) < reach() and absf(p.z) < reach():
			return from + way * maxf(0.0, t - step * 0.5)
		t += step
	return Vector3.INF


## Shows all changes now.
func flush() -> void:
	for one in _waiting:
		_dirty[int(one.y)] = true
	_waiting.clear()
	_draw_dirty()


func _draw_dirty() -> void:
	while not _dirty.is_empty() or not _jobs.is_empty():
		for i: int in _dirty.keys():
			_start(i)
		for i: int in _jobs.keys():
			_finish(i)


func _process(_delta: float) -> void:
	for i: int in _jobs.keys():
		if WorkerThreadPool.is_task_completed(_jobs[i]["task"]):
			_finish(i)
	for i: int in _dirty.keys():
		if _jobs.size() >= 3:
			break
		_start(i)
	while _jobs.size() < 6 and not _waiting.is_empty():
		_start(int(_waiting.pop_back().y))
	if not threaded:
		flush()


# --- columns ---

func _centre(x: int, z: int) -> Vector2:
	return Vector2((x - size * 0.5 + 0.5) * VOXEL, (z - size * 0.5 + 0.5) * VOXEL)


func _index(x: float, z: float) -> int:
	return clampi(floori(z / VOXEL + size * 0.5), 0, size - 1) * size + clampi(floori(x / VOXEL + size * 0.5), 0, size - 1)


func _disc(at: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var r := ceili(radius / VOXEL)
	var middle := Vector2(at.x, at.z)
	var cx := floori(at.x / VOXEL + size * 0.5)
	var cz := floori(at.z / VOXEL + size * 0.5)
	for z in range(maxi(cz - r, 0), mini(cz + r, size - 1) + 1):
		for x in range(maxi(cx - r, 0), mini(cx + r, size - 1) + 1):
			if _centre(x, z).distance_to(middle) <= radius:
				out.append(z * size + x)
	return out


func _change(i: int, by: int, kind: int) -> void:
	_tops[i] = clampi(_tops[i] + by, _first[i] - DEEPEST, _first[i] + HIGHEST)
	_kinds[i] = kind
	var x := i % size
	@warning_ignore("integer_division")
	var z := i / size
	if touched.is_valid():
		touched.call(x, z)
	# a column on the border also changes the side of its neighbour's chunk
	for way: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var nx := x + way.x
		var nz := z + way.y
		if nx >= 0 and nz >= 0 and nx < size and nz < size:
			@warning_ignore("integer_division")
			_dirty[nz / CHUNK * (size / CHUNK) + nx / CHUNK] = true


# --- meshes ---

func _start(i: int) -> void:
	if _jobs.has(i):
		return  # its result is stale, but the chunk stays marked and gets another turn
	_dirty.erase(i)
	@warning_ignore("integer_division")
	var corner := Vector2i(i % (size / CHUNK), i / (size / CHUNK)) * CHUNK
	# the chunk with a border of one column
	var n := CHUNK + 2
	var tops := PackedInt32Array()
	var kinds := PackedByteArray()
	tops.resize(n * n)
	kinds.resize(n * n)
	for z in n:
		for x in n:
			var from := clampi(corner.y + z - 1, 0, size - 1) * size + clampi(corner.x + x - 1, 0, size - 1)
			tops[z * n + x] = _tops[from]
			kinds[z * n + x] = _kinds[from]
	var at := Vector2(corner) * VOXEL - Vector2.ONE * reach()
	var out: Array = []
	_jobs[i] = {"out": out,
		"task": WorkerThreadPool.add_task(func() -> void: out.append(_mesh(tops, kinds, at)), false, "terrain")}


func _finish(i: int) -> void:
	var job: Dictionary = _jobs[i]
	WorkerThreadPool.wait_for_task_completion(job["task"])
	_jobs.erase(i)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, job["out"][0])
	_nodes[i].mesh = mesh


## Equal neighbours merge into one face: tops into rectangles, sides into strips.
static func _mesh(tops: PackedInt32Array, kinds: PackedByteArray, at: Vector2) -> Array:
	var n := CHUNK + 2
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var done := PackedByteArray()
	done.resize(n * n)
	for z in range(1, CHUNK + 1):
		for x in range(1, CHUNK + 1):
			var i := z * n + x
			if done[i]:
				continue
			var wide := 1
			while x + wide <= CHUNK and not done[i + wide] and tops[i + wide] == tops[i] and kinds[i + wide] == kinds[i]:
				wide += 1
			var deep := 1
			while z + deep <= CHUNK:
				var same := true
				for k in wide:
					var j := i + deep * n + k
					if done[j] or tops[j] != tops[i] or kinds[j] != kinds[i]:
						same = false
						break
				if not same:
					break
				deep += 1
			for dz in deep:
				for dx in wide:
					done[i + dz * n + dx] = 1
			var x0 := at.x + (x - 1) * VOXEL
			var z0 := at.y + (z - 1) * VOXEL
			var y := tops[i] * VOXEL
			_quad(points, normals, colors, Vector3(x0, y, z0), Vector3(wide * VOXEL, 0, 0), Vector3(0, 0, deep * VOXEL),
				Vector3.UP, COLORS[kinds[i]])
	# sides: along each border between columns, runs with the same top and bottom
	for way: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var along_z := way.x != 0
		var next := way.y * n + way.x
		var step := n if along_z else 1
		for a in range(1, CHUNK + 1):
			var b := 1
			while b <= CHUNK:
				var i := b * n + a if along_z else a * n + b
				var top := tops[i]
				var low := tops[i + next]
				if low >= top:
					b += 1
					continue
				var long := 1
				while b + long <= CHUNK and tops[i + long * step] == top and tops[i + long * step + next] == low:
					long += 1
				var x := a if along_z else b
				var z := b if along_z else a
				var corner := Vector3(at.x + (x - 1 + maxi(way.x, 0)) * VOXEL, low * VOXEL, at.y + (z - 1 + maxi(way.y, 0)) * VOXEL)
				var run := Vector3(0, 0, long * VOXEL) if along_z else Vector3(long * VOXEL, 0, 0)
				if kinds[i] == ROCK and top - low > 1:
					# blocks of stone: the seams between the layers are not at the same height everywhere
					var shift := posmod(roundi(corner.x / 2.0) * 7 + roundi(corner.z / 2.0) * 5, 4)
					var from := low
					while from < top:
						var to := mini(top, (floori((from + shift) / float(LAYER)) + 1) * LAYER - shift)
						_quad(points, normals, colors, Vector3(corner.x, from * VOXEL, corner.z), run, Vector3(0, (to - from) * VOXEL, 0),
							Vector3(way.x, 0, way.y), LAYERS[posmod(floori((from + shift) / float(LAYER)) + shift, LAYERS.size())])
						from = to
				else:
					_quad(points, normals, colors, corner, run, Vector3(0, (top - low) * VOXEL, 0), Vector3(way.x, 0, way.y),
						COLORS[kinds[i]].darkened(0.16) if top - low == 1 else SIDE)
				b += long
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


## A rectangle a hair larger than its place, so that no background shines through the joints.
static func _quad(points: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, corner: Vector3,
		u: Vector3, v: Vector3, normal: Vector3, color: Color) -> void:
	var hair := u.normalized() * 0.004 + v.normalized() * 0.004
	var a := corner - hair
	var b := corner + u + u.normalized() * 0.004 - v.normalized() * 0.004
	var c := corner + u + v + hair
	var d := corner + v + v.normalized() * 0.004 - u.normalized() * 0.004
	if u.cross(v).dot(normal) > 0.0:  # clockwise corners face the viewer
		points.append_array([a, c, b, a, d, c])
	else:
		points.append_array([a, b, c, a, c, d])
	for i in 6:
		normals.append(normal)
		colors.append(color)
