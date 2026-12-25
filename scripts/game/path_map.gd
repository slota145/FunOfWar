class_name PathMap
extends RefCounted
## Finds the way for soldiers who walk by themselves: around walls, props and vehicles. Trenches can be crossed.

const CELL := 0.5
## How much room to leave beside obstacles, in metres.
const ROOM := 0.34
## Seconds for which the picture of the obstacles is good enough.
const FRESH := 1.5

var field: Battlefield
## Room beside obstacles; machines need more of it than people and do not mind each other.
var room := ROOM
var for_machines := false
var _grid := AStarGrid2D.new()
var _until := -1.0
## Building -> its blocked cells; forgotten when the building changes.
var _walls := {}
var _marked: Array[Vector2i] = []
## Water, which nobody crosses.
var _closed := {}


func _init(on: Battlefield) -> void:
	field = on
	var side := int(field.terrain.reach() * 2.0 / CELL)
	_grid.region = Rect2i(0, 0, side, side)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	if field.deep.is_valid():
		for x in side:
			for y in side:
				var at := _point(Vector2i(x, y))
				if field.is_deep(at.x, at.z):
					_closed[Vector2i(x, y)] = true
					_grid.set_point_solid(Vector2i(x, y))


## Points to walk through, the last one as near to [param to] as one can get. Empty if already there.
func find(from: Vector3, to: Vector3) -> PackedVector3Array:
	_refresh()
	var start := _free_near(_cell(from))
	var out := PackedVector3Array()
	for cell in _grid.get_id_path(start, _free_near(_cell(to)), true):
		out.append(_point(cell))
	if not out.is_empty():
		out.remove_at(0)
	return out


## Looks at everything again at the next question.
func forget() -> void:
	_until = 0.0


func _cell(at: Vector3) -> Vector2i:
	var reach := field.terrain.reach()
	var last := _grid.region.size - Vector2i.ONE
	return Vector2i(floori((at.x + reach) / CELL), floori((at.z + reach) / CELL)).clamp(Vector2i.ZERO, last)


func _point(cell: Vector2i) -> Vector3:
	var reach := field.terrain.reach()
	return Vector3((cell.x + 0.5) * CELL - reach, 0, (cell.y + 0.5) * CELL - reach)


## The nearest open cell, looked for in growing squares.
func _free_near(cell: Vector2i) -> Vector2i:
	for far in 12:
		var best := Vector2i(-1, -1)
		for x in range(-far, far + 1):
			for y in range(-far, far + 1):
				if maxi(absi(x), absi(y)) != far:
					continue
				var one := cell + Vector2i(x, y)
				if _grid.is_in_boundsv(one) and not _grid.is_point_solid(one) \
						and (best.x < 0 or one.distance_squared_to(cell) < best.distance_squared_to(cell)):
					best = one
		if best.x >= 0:
			return best
	return cell


func _refresh() -> void:
	var now := field.now if field.now > 0.0 else Time.get_ticks_msec() / 1000.0
	if now < _until:
		return
	_until = now + FRESH
	for cell in _marked:
		if not _closed.has(cell):
			_grid.set_point_solid(cell, false)
	_marked.clear()
	for building in field.buildings:
		if building.has_meta("sturdy"):
			continue  # a bridge: Battlefield.deep knows where its deck is
		if not _walls.has(building):
			_walls[building] = _look_at(building)
			if not building.changed.is_connected(_on_changed):
				building.changed.connect(_on_changed.bind(building))
		for cell: Vector2i in _walls[building]:
			_mark(cell)
	for solid in field.solids:
		if solid.fallen or for_machines and solid.node is Machine:
			continue
		var wide := Vector2(solid.half.x, solid.half.z).length() + room
		var low := _cell(solid.at - Vector3(wide, 0, wide))
		var high := _cell(solid.at + Vector3(wide, 0, wide))
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				var p := solid.to_own(_point(Vector2i(x, y)))
				if absf(p.x) < solid.half.x + room and absf(p.z) < solid.half.z + room:
					_mark(Vector2i(x, y))


func _mark(cell: Vector2i) -> void:
	_grid.set_point_solid(cell)
	_marked.append(cell)


func _on_changed(building: VoxelBuilding) -> void:
	_walls.erase(building)


## Cells with something between the knees and the head; walls may be as thin as one voxel, so every column counts.
func _look_at(building: VoxelBuilding) -> Array[Vector2i]:
	var spread := ceili((room - ROOM) / CELL)
	var found := {}
	var grid := building.grid
	var origin := building.model.origin
	var low := Vector3(origin)
	for z in grid.size.z:
		for x in grid.size.x:
			for y: int in [7, 11, 15]:
				if y < grid.size.y and grid.value(x, y, z):
					found[_cell(building.to_global((Vector3(x + 0.5, y, z + 0.5) - low) * VoxelModel.VOXEL))] = true
					break
	var out: Array[Vector2i] = []
	for cell: Vector2i in found.keys():
		for x in range(-spread, spread + 1):
			for y in range(-spread, spread + 1):
				var one := cell + Vector2i(x, y)
				if _grid.is_in_boundsv(one):
					found[one] = true
	out.assign(found.keys())
	return out
