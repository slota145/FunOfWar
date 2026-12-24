class_name VoxelGrid
extends RefCounted
## Voxels of one building or of one falling piece, and a fast mesher for them.
## Next to the bytes it keeps the solid voxels as rows of bits (60 per word) along z and along x, so
## faces are found and merged dozens of voxels at a time. Colours are not in the mesh: the shader reads them from
## a texture with the same bytes, which is why whole walls merge into a few triangles.
## The outermost voxels of a grid are always air. No nodes here: safe to use on a worker thread.

## Rows of a chunk are at most this long, and never cross the border of a word.
const LONGEST_CHUNK := 44
const WORD := 60
## Merged faces overlap by a hair, so no background shines through where a long edge meets short ones.
const _OVERLAP := 0.004

## Number of the lowest set bit of a power of two p: _bit_number[p % 67].
static var _bit_number := _make_bit_numbers()

var size := Vector3i.ZERO
var words_z := 1
var words_x := 1
var cells := PackedByteArray()
## Row (x, y): index (y * size.x + x) * words_z + z / 60.
var bits_z := PackedInt64Array()
## Row (z, y): index (y * size.z + z) * words_x + x / 60.
var bits_x := PackedInt64Array()


static func _make_bit_numbers() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(67)
	for i in 62:
		out[(1 << i) % 67] = i
	return out


## Number of the only set bit of [param power].
static func bit_number(power: int) -> int:
	return _bit_number[power % 67]


func setup(new_size: Vector3i) -> void:
	size = new_size
	@warning_ignore("integer_division")
	words_z = (size.z + WORD - 1) / WORD
	@warning_ignore("integer_division")
	words_x = (size.x + WORD - 1) / WORD


func setup_empty(new_size: Vector3i) -> void:
	setup(new_size)
	cells.resize(size.x * size.y * size.z)
	bits_z.resize(size.x * size.y * words_z)
	bits_x.resize(size.z * size.y * words_x)


## The arrays are copied only when one of the two grids changes.
func copy() -> VoxelGrid:
	var out := VoxelGrid.new()
	out.setup(size)
	out.cells = cells.duplicate()
	out.bits_z = bits_z.duplicate()
	out.bits_x = bits_x.duplicate()
	return out


func contains(x: int, y: int, z: int) -> bool:
	return x >= 0 and y >= 0 and z >= 0 and x < size.x and y < size.y and z < size.z


func index(x: int, y: int, z: int) -> int:
	return (y * size.z + z) * size.x + x


## 0 outside the grid.
func value(x: int, y: int, z: int) -> int:
	return cells[(y * size.z + z) * size.x + x] if contains(x, y, z) else 0


func put(x: int, y: int, z: int, new_value: int) -> void:
	cells[(y * size.z + z) * size.x + x] = new_value
	@warning_ignore("integer_division")
	var row_z := (y * size.x + x) * words_z + z / WORD
	@warning_ignore("integer_division")
	var row_x := (y * size.z + z) * words_x + x / WORD
	if new_value & 63 in [0, VoxelModel.PANE]:
		bits_z[row_z] &= ~(1 << (z % WORD))
		bits_x[row_x] &= ~(1 << (x % WORD))
	else:
		bits_z[row_z] |= 1 << (z % WORD)
		bits_x[row_x] |= 1 << (x % WORD)


func solid_count() -> int:
	var count := cells.size() - cells.count(0)
	for soot in 4:
		count -= cells.count(VoxelModel.PANE | soot << 6)
	return count


## One layer as an image: x to the right, z down.
func layer_image(y: int) -> Image:
	var area := size.x * size.z
	return Image.create_from_data(size.x, size.z, false, Image.FORMAT_R8, cells.slice(y * area, (y + 1) * area))


func texture() -> Texture2DArray:
	var images: Array[Image] = []
	for y in size.y:
		images.append(layer_image(y))
	var out := Texture2DArray.new()
	out.create_from_images(images)
	return out


## Borders of the chunks along an axis: [0, ..., length].
static func splits(length: int) -> PackedInt32Array:
	var out := PackedInt32Array([0])
	for start in range(0, length, WORD):
		var end := mini(start + WORD, length)
		if end - start > LONGEST_CHUNK:
			@warning_ignore("integer_division")
			out.append((start + end) / 2)
		out.append(end)
	return out


## Visible faces of the box [param low] .. [param high] (exclusive, both within one word along x and z) as arrays for ArrayMesh, or [] when there is nothing to see.
## [param origin] is the cell at (0, 0, 0). With [param cap] only the top faces that are covered by the
## next layer: they close the walls when the roof is hidden.
func mesh(low: Vector3i, high: Vector3i, origin: Vector3, cap := false) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var nx := size.x
	var nz := size.z
	var wz := words_z
	var wx := words_x
	var bz := bits_z
	var bx := bits_x
	@warning_ignore("integer_division")
	var word_z := low.z / WORD
	var shift_z := low.z % WORD
	@warning_ignore("integer_division")
	var word_x := low.x / WORD
	var shift_x := low.x % WORD
	var mask_z := (1 << (high.z - low.z)) - 1
	var mask_x := (1 << (high.x - low.x)) - 1
	var front := PackedInt64Array()
	var back := PackedInt64Array()
	if cap:
		front.resize(high.x - low.x)
		for x in range(low.x, high.x):
			var row := ((high.y - 1) * nx + x) * wz + word_z
			front[x - low.x] = ((bz[row] & bz[row + nx * wz]) >> shift_z) & mask_z
		_merge(front, 1, true, high.y - 1, low, origin, points, normals)
		return _arrays(points, normals)
	# faces towards +x and -x: rows of z bits, one row per layer
	front.resize(high.y - low.y)
	back.resize(high.y - low.y)
	for x in range(low.x, high.x):
		var any_front := 0
		var any_back := 0
		var at := (low.y * nx + x) * wz + word_z
		for row in high.y - low.y:
			var here := bz[at]
			if here:
				var a := ((here & ~bz[at + wz]) >> shift_z) & mask_z if x < nx - 1 else 0
				var b := ((here & ~bz[at - wz]) >> shift_z) & mask_z if x > 0 else 0
				front[row] = a
				back[row] = b
				any_front |= a
				any_back |= b
			else:
				front[row] = 0
				back[row] = 0
			at += nx * wz
		if any_front:
			_merge(front, 0, true, x, low, origin, points, normals)
		if any_back:
			_merge(back, 0, false, x, low, origin, points, normals)
	# up and down (never below the ground): rows of z bits, one row per x
	front.resize(high.x - low.x)
	back.resize(high.x - low.x)
	for y in range(low.y, high.y):
		var any_front := 0
		var any_back := 0
		var at := (y * nx + low.x) * wz + word_z
		for row in high.x - low.x:
			var here := bz[at]
			if here:
				var a := ((here & ~bz[at + nx * wz]) >> shift_z) & mask_z if y < size.y - 1 else 0
				var b := ((here & ~bz[at - nx * wz]) >> shift_z) & mask_z if y > 0 else 0
				front[row] = a
				back[row] = b
				any_front |= a
				any_back |= b
			else:
				front[row] = 0
				back[row] = 0
			at += wz
		if any_front:
			_merge(front, 1, true, y, low, origin, points, normals)
		if any_back:
			_merge(back, 1, false, y, low, origin, points, normals)
	# faces towards +z and -z: rows of x bits, one row per layer
	front.resize(high.y - low.y)
	back.resize(high.y - low.y)
	for z in range(low.z, high.z):
		var any_front := 0
		var any_back := 0
		var at := (low.y * nz + z) * wx + word_x
		for row in high.y - low.y:
			var here := bx[at]
			if here:
				var a := ((here & ~bx[at + wx]) >> shift_x) & mask_x if z < nz - 1 else 0
				var b := ((here & ~bx[at - wx]) >> shift_x) & mask_x if z > 0 else 0
				front[row] = a
				back[row] = b
				any_front |= a
				any_back |= b
			else:
				front[row] = 0
				back[row] = 0
			at += nz * wx
		if any_front:
			_merge(front, 2, true, z, low, origin, points, normals)
		if any_back:
			_merge(back, 2, false, z, low, origin, points, normals)
	return _arrays(points, normals)


## Turns the bits of one slice into as few rectangles as a quick greedy pass finds. Clears [param rows].
func _merge(rows: PackedInt64Array, axis: int, positive: bool, slice: int, low: Vector3i, origin: Vector3,
		points: PackedVector3Array, normals: PackedVector3Array) -> void:
	var numbers := _bit_number
	var count := rows.size()
	var voxel := VoxelModel.VOXEL
	var normal := Vector3.ZERO
	normal[axis] = 1.0 if positive else -1.0
	var depth := slice + (1 if positive else 0)
	var row_base := low.x if axis == 1 else low.y
	var bit_base := low.x if axis == 2 else low.z
	for row in count:
		var bits := rows[row]
		while bits:
			var first := numbers[(bits & -bits) % 67]
			var run := bits >> first
			var end := ~run & (run + 1)
			run = (end - 1) << first
			bits &= ~run
			var last := row + 1
			while last < count and rows[last] & run == run:
				rows[last] &= ~run
				last += 1
			var r0 := row_base + row - _OVERLAP
			var r1 := row_base + last + _OVERLAP
			var b0 := bit_base + first - _OVERLAP
			var b1 := bit_base + first + numbers[end % 67] + _OVERLAP
			var p0: Vector3
			var p1: Vector3
			var p2: Vector3
			var p3: Vector3
			match axis:
				0:
					p0 = Vector3(depth, r0, b0)
					p1 = Vector3(depth, r1, b0)
					p2 = Vector3(depth, r1, b1)
					p3 = Vector3(depth, r0, b1)
				1:
					p0 = Vector3(r0, depth, b0)
					p1 = Vector3(r0, depth, b1)
					p2 = Vector3(r1, depth, b1)
					p3 = Vector3(r1, depth, b0)
				_:
					p0 = Vector3(b0, r0, depth)
					p1 = Vector3(b1, r0, depth)
					p2 = Vector3(b1, r1, depth)
					p3 = Vector3(b0, r1, depth)
			points.append((p0 - origin) * voxel)
			if positive:
				points.append((p3 - origin) * voxel)
				points.append((p2 - origin) * voxel)
				points.append((p1 - origin) * voxel)
			else:
				points.append((p1 - origin) * voxel)
				points.append((p2 - origin) * voxel)
				points.append((p3 - origin) * voxel)
			normals.append(normal)
			normals.append(normal)
			normals.append(normal)
			normals.append(normal)


static func _arrays(points: PackedVector3Array, normals: PackedVector3Array) -> Array:
	if points.is_empty():
		return []
	@warning_ignore("integer_division")
	var quads := points.size() / 4
	var indices := PackedInt32Array()
	indices.resize(quads * 6)
	for quad in quads:
		var i := quad * 6
		var p := quad * 4
		indices[i] = p
		indices[i + 1] = p + 1
		indices[i + 2] = p + 2
		indices[i + 3] = p
		indices[i + 4] = p + 2
		indices[i + 5] = p + 3
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## The same faces as plain triangles for a collision shape.
static func triangles(arrays: Array) -> PackedVector3Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var out := PackedVector3Array()
	out.resize(indices.size())
	for i in indices.size():
		out[i] = points[indices[i]]
	return out


## The whole grid as one mesh (falling pieces, doors and sails).
func mesh_all(origin: Vector3) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var along_x := splits(size.x)
	var along_z := splits(size.z)
	for i in along_x.size() - 1:
		for j in along_z.size() - 1:
			var part := mesh(Vector3i(along_x[i], 0, along_z[j]), Vector3i(along_x[i + 1], size.y, along_z[j + 1]), origin)
			if not part.is_empty():
				points.append_array(part[Mesh.ARRAY_VERTEX])
				normals.append_array(part[Mesh.ARRAY_NORMAL])
	return _arrays(points, normals)


## Voxels that nothing holds up, as {row of bits_z: bits}. Weight goes straight down or up to 45 degrees
## sideways for free; every voxel further sideways (or hanging down) costs 1, and [param reach] is the most
## a structure can bear. So a floor may span a room, but it falls when the walls below are gone.
func unsupported(reach: int) -> Dictionary[int, int]:
	var bz := bits_z
	var wz := words_z
	var layer := size.x * wz
	var total := bz.size()
	var held := PackedInt64Array()
	held.resize(total)
	var rows := PackedInt32Array()
	var bits := PackedInt64Array()
	for row in layer:
		if bz[row]:
			held[row] = bz[row]
			rows.append(row)
			bits.append(bz[row])
	for step in reach + 1:
		# up for free, also one voxel aside when that voxel is solid too
		var i := 0
		while i < rows.size():
			var row := rows[i]
			var b := bits[i]
			i += 1
			var up := row + layer
			if up >= total:
				continue
			if bz[up]:
				var add := bz[up] & (b | (((b << 1) | (b >> 1)) & bz[row])) & ~held[up]
				if add:
					held[up] |= add
					rows.append(up)
					bits.append(add)
			for side: int in [wz, -wz]:
				var aside := b & bz[row + side]
				if aside:
					var add := bz[up + side] & aside & ~held[up + side]
					if add:
						held[up + side] |= add
						rows.append(up + side)
						bits.append(add)
		if step == reach:
			break
		var next_rows := PackedInt32Array()
		var next_bits := PackedInt64Array()
		# a ragged edge where the reach ends
		var ragged := step > reach - 7
		for j in rows.size():
			var row := rows[j]
			var b := bits[j]
			var add := ((b << 1) | (b >> 1)) & bz[row] & ~held[row]
			if ragged:
				add &= hash(row)
			if add:
				held[row] |= add
				next_rows.append(row)
				next_bits.append(add)
			if wz > 1:
				# across the border of two words
				var word := row % wz
				if b & 1 and word > 0 and bz[row - 1] & ~held[row - 1] & (1 << (WORD - 1)):
					held[row - 1] |= 1 << (WORD - 1)
					next_rows.append(row - 1)
					next_bits.append(1 << (WORD - 1))
				if b >> (WORD - 1) and word < wz - 1 and bz[row + 1] & ~held[row + 1] & 1:
					held[row + 1] |= 1
					next_rows.append(row + 1)
					next_bits.append(1)
			for side: int in [wz, -wz, -layer]:
				var to := row + side
				if to < 0:
					continue
				add = b & bz[to] & ~held[to]
				if ragged:
					add &= hash(to)
				if add:
					held[to] |= add
					next_rows.append(to)
					next_bits.append(add)
		if next_rows.is_empty():
			break
		rows = next_rows
		bits = next_bits
	var loose: Dictionary[int, int] = {}
	for row in total:
		var rest := bz[row] & ~held[row]
		if rest:
			loose[row] = rest
	return loose


## Splits [param loose] into connected pieces, each a list of voxel positions; the biggest first.
func pieces(loose: Dictionary[int, int]) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var left: Dictionary[int, int] = loose.duplicate()
	var layer := size.x * words_z
	while not left.is_empty():
		var start: int = left.keys()[0]
		var piece := PackedVector3Array()
		var rows := PackedInt32Array([start])
		var bits := PackedInt64Array([left[start] & -left[start]])
		left[start] &= ~bits[0]
		var i := 0
		while i < rows.size():
			var row := rows[i]
			var b := bits[i]
			i += 1
			# along the row
			var rest: int = left.get(row, 0)
			while rest:
				var add := ((b << 1) | (b >> 1)) & rest
				if add == 0:
					break
				b |= add
				rest &= ~add
			if rest:
				left[row] = rest
			else:
				left.erase(row)
			var word := row % words_z
			@warning_ignore("integer_division")
			var cell := row / words_z
			@warning_ignore("integer_division")
			var y := cell / size.x
			var x := cell % size.x
			for side: int in [words_z, -words_z, layer, -layer]:
				if left.has(row + side):
					var add := b & left[row + side]
					if add:
						left[row + side] &= ~add
						rows.append(row + side)
						bits.append(add)
			if b & 1 and word > 0 and left.get(row - 1, 0) >> (WORD - 1):
				left[row - 1] &= ~(1 << (WORD - 1))
				rows.append(row - 1)
				bits.append(1 << (WORD - 1))
			if b >> (WORD - 1) and left.get(row + 1, 0) & 1 and word < words_z - 1:
				left[row + 1] &= ~1
				rows.append(row + 1)
				bits.append(1)
			while b:
				var one := b & -b
				b &= ~one
				piece.append(Vector3(x, y, word * WORD + _bit_number[one % 67]))
		out.append(piece)
	out.sort_custom(func(a: PackedVector3Array, b: PackedVector3Array) -> bool: return a.size() > b.size())
	return out
