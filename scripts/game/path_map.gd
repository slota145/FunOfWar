class_name PathMap
extends RefCounted
## Finds the way for soldiers who walk by themselves: around walls, props and vehicles. Trenches can be crossed.

const CELL := 0.5
## How much room to leave beside obstacles, in metres.
const ROOM := 0.34
const EDGE := 0.26
## Seconds for which the picture of the obstacles is good enough.
const FRESH := 1.5

## In voxels: what one can step on, and how much of a body is above that.
const LOW := 5
const TALL := 11

var field: Battlefield
## Room beside obstacles; machines need more of it than people and do not mind each other.
var room := ROOM
var for_machines := false
var _grid := AStarGrid2D.new()
var _until := -1.0
## Building -> its blocked cells; forgotten when the building changes.
var _walls := {}
## Cell -> how many things close it; the water, which nobody crosses, counts as one.
var _closed := {}
## Building or solid -> [how it stood, the cells it closes]; only what has changed is looked at again.
var _held := {}
var _trees: Array[Battlefield.Solid] = []
var _woods_seen := false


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
				# a body needs some room beside the edge, too
				if [Vector2.ZERO, Vector2(EDGE, 0), Vector2(-EDGE, 0), Vector2(0, EDGE), Vector2(0, -EDGE)].any(func(off: Vector2) -> bool:
						return field.is_deep(at.x + off.x, at.z + off.y)):
					_closed[Vector2i(x, y)] = 1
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


## Whether somebody who stands here can walk to a place (or nearly there).
func leads(from: Vector3, to: Vector3) -> bool:
	_refresh()
	if _grid.is_point_solid(_cell(from)):
		return false
	var path := _grid.get_id_path(_cell(from), _free_near(_cell(to)), false)
	return not path.is_empty()


## The nearest place under the open sky from which one can walk to [param to], or INF.
func way_out(at: Vector3, to: Vector3) -> Vector3:
	_refresh()
	var middle := _cell(at)
	for far in range(1, 30):
		var best := Vector3.INF
		for x in range(-far, far + 1):
			for y in range(-far, far + 1):
				var cell := middle + Vector2i(x, y)
				if maxi(absi(x), absi(y)) != far or not _grid.is_in_boundsv(cell) or _grid.is_point_solid(cell):
					continue
				var place := _point(cell)
				place.y = field.terrain.height_at(place.x, place.z)
				if field.roof_over(place) or not field.has_room(place) or best != Vector3.INF and best.distance_to(at) < place.distance_to(at):
					continue
				if leads(place, to):
					best = place
		if best != Vector3.INF:
			return best
	return Vector3.INF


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
	var there := {}
	for building in field.buildings:
		if building.has_meta("sturdy"):
			continue  # a bridge: Battlefield.deep knows where its deck is
		if not _walls.has(building):
			_walls[building] = _look_at(building)
			_release(building)
			if not building.changed.is_connected(_on_changed):
				building.changed.connect(_on_changed.bind(building))
		there[building] = true
		if not _held.has(building):
			_hold(building, Vector4.ZERO, _walls[building])
	if not _woods_seen:
		_woods_seen = true
		for solid: Battlefield.Solid in field.woods.all():
			_trees.append(solid)
			_hold(solid, Vector4.ZERO, _cells_of(solid))
	for i in range(_trees.size() - 1, -1, -1):
		if _trees[i].fallen:
			_release(_trees[i])
			_trees.remove_at(i)
	for solid in field.solids:
		if solid.fallen or for_machines and (solid.node is Machine or solid.node is Tank):
			continue
		there[solid] = true
		var stands := Vector4(solid.at.x, solid.at.z, solid.yaw, solid.half.x)
		if not _held.has(solid):
			_hold(solid, stands, _cells_of(solid))
		elif _held[solid][0] != stands:
			_release(solid)
			_hold(solid, stands, _cells_of(solid))
	for thing: Variant in _held.keys():
		if not is_instance_valid(thing):
			_release(thing)
			continue
		if not there.has(thing) and not (thing is Battlefield.Solid and field.woods.has(thing)):
			_release(thing)


func _cells_of(solid: Battlefield.Solid) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var wide := Vector2(solid.half.x, solid.half.z).length() + room
	var low := _cell(solid.at - Vector3(wide, 0, wide))
	var high := _cell(solid.at + Vector3(wide, 0, wide))
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var p := solid.to_own(_point(Vector2i(x, y)))
			if absf(p.x) < solid.half.x + room and absf(p.z) < solid.half.z + room:
				out.append(Vector2i(x, y))
	return out


## Closes the cells under a thing; several things may close the same one.
func _hold(thing: Variant, stands: Vector4, cells: Array[Vector2i]) -> void:
	_held[thing] = [stands, cells]
	for cell in cells:
		var count: int = _closed.get(cell, 0) + 1
		_closed[cell] = count
		if count == 1:
			_grid.set_point_solid(cell)


func _release(thing: Variant) -> void:
	if not _held.has(thing):
		return
	for cell: Vector2i in _held[thing][1]:
		var count: int = _closed.get(cell, 0) - 1
		_closed[cell] = count
		if count == 0:
			_grid.set_point_solid(cell, false)
	_held.erase(thing)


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
			# the same question as in Battlefield.blocked: he steps on what is low, and then his head needs room
			var feet := 0
			for y in range(mini(LOW, grid.size.y) - 1, -1, -1):
				if grid.value(x, y, z):
					feet = y + 1
					break
			for y in range(feet + LOW, mini(feet + LOW + TALL, grid.size.y)):
				if grid.value(x, y, z):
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
