class_name BridgeMap
extends RefCounted
## The country around the bridge, 160 metres wide (docs/references/map_overview.jpg): the shape of the ground, the river,
## roads and fields, and where everything stands. What costs time is drawn into grids once, before the ground is made.

const CHUNKS := 20
## Its shape, saved by tools/bake_map.gd.
const BAKED := "res://assets/maps/bridge.res"
const START := Vector3(-1, 0, 19)
const HQ := Vector3(-9, 0, 25)
const HOSPITAL := Vector3(10.5, 0, 27)
const BED := Vector3(6.4, 0, 25.4)
const SCRAP := Vector3(-20, 0, 32)
const FUEL := Vector3(-16.5, 0, 32)
const JUNK := Vector3(-20.5, 0, 25.5)
## The fuel depot lies by the road between the base and the great scrapyard.
const PUMP := Vector3(9.5, 0, 41.5)
## The great scrapyard: the heap, the dump at its foot, the container, the crane, and the truck beside them.
const BIG_JUNK := Vector3(32.5, 0, 21.5)
const DUMP := Vector3(27.2, 0, 28.6)
const BOX := Vector3(36.4, 0, 30.0)
const CRANE := Vector3(31.6, 0, 29.6)
const BAY := Vector3(24.0, 0, 27.5)
## Where the truck is unloaded, and the road between the two.
const UNLOADING := Vector3(-23.6, 0, 30.2)
const HAUL_Z := 36.0
const BEND := 4.4
const GUN := Vector3(2.6, 0, 11.5)
## The river along X: its middle and half of its width; the bridge crosses it at x = 0.
const RIVER := -7.0
const RIVER_HALF := 5.2
const BRIDGE_HALF := 3.2
const BRIDGE_LONG := 7.0
const WATER := -0.62
const FARM := Vector3(56, 0, 50)
const STREET := -44.0

## Buildings: kind, place, turn, how far around it the ground is level.
const HOUSES: Array[Array] = [
	["house", Vector3(16, 0, 8), PI / 2, 6.5],
	["barn", Vector3(-17, 0, -23), 0.0, 8.5], ["shed", Vector3(16, 0, -22), PI / 2, 5.0],
	# the village on the other side
	["town_house", Vector3(-10.5, 0, -35), -PI / 2, 5.5], ["plaster_house", Vector3(11.0, 0, -35), PI / 2, 5.5],
	["church", Vector3(17, 0, -58), PI, 10.0], ["ruin", Vector3(-11, 0, -53.5), PI, 5.5],
	["cottage", Vector3(-24, 0, -52.5), PI, 5.0], ["plaster_house", Vector3(-24.5, 0, -36), 0.0, 5.5],
	["cottage", Vector3(27, 0, -36.5), 0.0, 5.0], ["ruin", Vector3(33, 0, -52.5), PI, 5.5],
	["town_house", Vector3(-9, 0, -67), -PI / 2, 5.5],
	["windmill", Vector3(56, 0, -58), 2.6, 7.0],
	# the farm in the south-east
	["farmhouse", Vector3(53, 0, 47), PI, 6.5], ["barn", Vector3(68, 0, 53), PI / 2, 8.0], ["well", Vector3(60, 0, 48), 0.0, 2.0],
	["chicken_coop", Vector3(52, 0, 60), 0.3, 2.5], ["outhouse", Vector3(-31, 0, -50), PI, 1.5],
]
## Fields: kind, middle, half of the size, turn.
const FIELDS: Array[Array] = [
	["wheat", Vector2(-27, -66), Vector2(8, 7), 0.08], ["plough", Vector2(-57, -29), Vector2(8, 7), -0.1], ["wheat", Vector2(-57, -62), Vector2(7, 9), 0.15],
	["garden", Vector2(33, -65), Vector2(6, 5), 0.0], ["wheat", Vector2(53, -34), Vector2(9, 7), -0.06], ["orchard", Vector2(45, -20), Vector2(8, 5), 0.1],
	["wheat", Vector2(58, 13), Vector2(9, 8), 0.12], ["orchard", Vector2(-48, 20), Vector2(9, 7), 0.0], ["wheat", Vector2(-46, 52), Vector2(9, 9), -0.12],
	["garden", Vector2(42, 60), Vector2(5, 6), 0.0], ["plough", Vector2(28, 57), Vector2(7, 8), 0.05],
]
## Roads: points, half of the width.
const ROADS: Array[Array] = [
	[[Vector2(-80, -47), Vector2(-60, -45), Vector2(-38, -44), Vector2(-2, -44), Vector2(30, -44), Vector2(48, -47), Vector2(80, -43)], 1.6],
	[[Vector2(-80, 33), Vector2(-52, 37), Vector2(-28, 36), Vector2(28.4, 36), Vector2(42, 38), Vector2(56, 40), Vector2(80, 37)], 1.5],
	[[Vector2(60, 40), Vector2(61, 52)], 1.2], [[Vector2(9.5, 36), Vector2(9.5, 41)], 1.9],
	[[Vector2(UNLOADING.x, UNLOADING.z - 1.5), Vector2(UNLOADING.x, HAUL_Z)], 1.5], [[Vector2(BAY.x, BAY.z - 1.5), Vector2(BAY.x, HAUL_Z)], 1.5],
	[[Vector2(-19, -44), Vector2(-20, -33)], 1.0], [[Vector2(48, -47), Vector2(54, -54)], 1.0],
]
## A brook that comes from the north-west; one can wade through it.
const BROOK: Array[Vector2] = [Vector2(-33, -9), Vector2(-37, -20), Vector2(-42, -32), Vector2(-39, -44), Vector2(-45, -58), Vector2(-42, -80)]
## Dense woods: middle and radius.
const WOODS: Array[Vector3] = [Vector3(-74, -74, 26), Vector3(74, -74, 22), Vector3(-78, -14, 15), Vector3(76, -14, 16), Vector3(-74, 66, 24),
	Vector3(78, 74, 17), Vector3(4, 78, 16), Vector3(36, 80, 13), Vector3(-72, 12, 11), Vector3(78, 24, 9), Vector3(-26, 76, 14), Vector3(10, -80, 11)]

enum { NOTHING, WHEAT, PLOUGH, GARDEN, ORCHARD }

var _noise: FastNoiseLite
var _size := CHUNKS * Terrain.CHUNK
## For every column: metres to the edge of a road (at most FAR), to the brook, how much of the hills is left, and the field.
var _roads := PackedFloat32Array()
var _brook := PackedFloat32Array()
var _hills := PackedFloat32Array()
var _fields := PackedByteArray()

const FAR := 6.0


func _init(noise: FastNoiseLite) -> void:
	_noise = noise
	_roads.resize(_size * _size)
	_roads.fill(FAR)
	_brook.resize(_size * _size)
	_brook.fill(FAR)
	_hills.resize(_size * _size)
	_hills.fill(1.0)
	_fields.resize(_size * _size)
	for one: Array in roads():
		for i in range(1, one[0].size()):
			_draw_line(_roads, one[0][i - 1], one[0][i], one[1])
	for z in range(_road_from(), 80, 2):
		_draw_line(_roads, Vector2(road(z), z), Vector2(road(z + 2), z + 2), 1.7)
	var stream := brook()
	for i in range(1, stream.size()):
		_draw_line(_brook, stream[i - 1], stream[i], 0.0)
	var flats: Array[Array] = [[HQ, 6.0], [HOSPITAL, 6.0], [FUEL, 8.0], [JUNK, 4.5], [GUN, 4.0], [Vector3(30, 0, 29), 9.0], [Vector3(30, 0, 18), 7.5],
		[UNLOADING, 4.5], [PUMP + Vector3(0, 0, 1), 6.0], [Vector3(BIG_JUNK.x + 4, 0, 22), 7.0]]
	for house: Array in houses():
		flats.append([house[1], house[3]])
	flats.append_array(_more_flats())
	for flat in flats:
		_draw_flat(flat[0], flat[1])
	for field: Array in fields():
		_draw_field(field)


func noise() -> FastNoiseLite:
	return _noise


# --- what other places have instead ---

func baked_file() -> String:
	return BAKED


func houses() -> Array[Array]:
	return HOUSES


func fields() -> Array[Array]:
	return FIELDS


func roads() -> Array[Array]:
	return ROADS


func brook() -> Array[Vector2]:
	return BROOK


func dense_woods() -> Array[Vector3]:
	return WOODS


## Height of the water.
func water() -> float:
	return WATER


func _road_from() -> int:
	return -80


func _more_flats() -> Array[Array]:
	return [[FARM + Vector3(6, 0, 0), 5.0]]


func _column(at: float) -> int:
	return clampi(floori(at / Terrain.VOXEL + _size * 0.5), 0, _size - 1)


func _point(column: int) -> float:
	return (column - _size * 0.5 + 0.5) * Terrain.VOXEL


func _index(x: float, z: float) -> int:
	return _column(z) * _size + _column(x)


func _draw_line(on: PackedFloat32Array, a: Vector2, b: Vector2, half: float) -> void:
	var room := FAR + half
	for z in range(_column(minf(a.y, b.y) - room), _column(maxf(a.y, b.y) + room) + 1):
		var pz := _point(z)
		for x in range(_column(minf(a.x, b.x) - room), _column(maxf(a.x, b.x) + room) + 1):
			var p := Vector2(_point(x), pz)
			var far := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) - half
			var i := z * _size + x
			if far < on[i]:
				on[i] = far


func _draw_flat(at: Vector3, room: float) -> void:
	var wide := room + 5.0
	for z in range(_column(at.z - wide), _column(at.z + wide) + 1):
		for x in range(_column(at.x - wide), _column(at.x + wide) + 1):
			_hills[z * _size + x] *= smoothstep(room, wide, Vector2(_point(x) - at.x, _point(z) - at.z).length())


func _draw_field(field: Array) -> void:
	var middle: Vector2 = field[1]
	var half: Vector2 = field[2]
	var kind: int = {"wheat": WHEAT, "plough": PLOUGH, "garden": GARDEN, "orchard": ORCHARD}[field[0]]
	var wide := half.length()
	for z in range(_column(middle.y - wide), _column(middle.y + wide) + 1):
		for x in range(_column(middle.x - wide), _column(middle.x + wide) + 1):
			var p := (Vector2(_point(x), _point(z)) - middle).rotated(-float(field[3]))
			if absf(p.x) < half.x and absf(p.y) < half.y and _roads[z * _size + x] > 0.8:
				_fields[z * _size + x] = kind
				_hills[z * _size + x] *= lerpf(1.0, 0.4, smoothstep(0.0, 3.0, minf(half.x - absf(p.x), half.y - absf(p.y))))


# --- the ground ---

## The river winds, but not at the bridge.
func river(x: float) -> float:
	return RIVER + _noise.get_noise_1d(x * 1.1) * 7.0 * smoothstep(5.0, 22.0, absf(x))


## Half of its width: it is wider where it bends.
func river_half(x: float) -> float:
	return RIVER_HALF + (0.6 + _noise.get_noise_1d(x * 1.7 + 400.0)) * 1.6 * smoothstep(8.0, 24.0, absf(x))


func is_deep(x: float, z: float) -> bool:
	if absf(z - RIVER) < BRIDGE_LONG + 0.3:
		if absf(x) < BRIDGE_HALF - 0.1:
			return false
		if absf(x) < BRIDGE_HALF + 0.5:
			return true  # the parapets
	if absf(z - RIVER) > 16.0:
		return false
	return absf(z - river(x)) < river_half(x) - 0.6


func height(x: float, z: float) -> float:
	var i := _index(x, z)
	var far := maxf(absf(x), absf(z))
	var h := _noise.get_noise_2d(x, z) * 1.3 + 0.35
	h += (_noise.get_noise_2d(x * 0.45 + 300.0, z * 0.45) + 0.35) * 3.2 * smoothstep(26.0, 50.0, far)
	h += smoothstep(66.0, 80.0, far) * 2.2
	h *= _hills[i]
	h *= smoothstep(0.7, 4.3, _roads[i])
	if _fields[i] != NOTHING:
		h = lerpf(h, roundf(h * 2.0) * 0.5, 0.8)
	if absf(z - RIVER) < 20.0:
		var bank := absf(z - river(x))
		var half := river_half(x)
		h = lerpf(minf(h, 0.1), h, smoothstep(half + 0.4, half + 5.0, bank))
		h = lerpf(-1.5, h, smoothstep(half - 1.4, half + 0.4, bank))
	if _brook[i] < 4.0:
		var bed := -1.0 if _roads[i] > 0.5 else -0.72  # a ford
		h = minf(h, lerpf(bed, maxf(h, bed), smoothstep(0.9, 3.4, _brook[i])))
	return h


## The road: straight over the bridge, then it bends to the headquarters.
static func road(z: float) -> float:
	if z < -12.0:
		return sin((z + 12.0) * 0.16) * 3.0
	return -3.2 * smoothstep(12.0, 24.0, z)


## Metres from the edge of the nearest road (6 at most).
func road_far(x: float, z: float) -> float:
	return _roads[_index(x, z)]


func brook_far(x: float, z: float) -> float:
	return _brook[_index(x, z)]


func field_at(x: float, z: float) -> int:
	return _fields[_index(x, z)]


func kind(x: float, z: float) -> int:
	var i := _index(x, z)
	var rough := _noise.get_noise_2d(x * 6.0, z * 6.0)
	if absf(z - RIVER) < 18.0:
		var bank := absf(z - river(x))
		var half := river_half(x)
		if bank < half + 0.8 + rough * 1.6:
			return Terrain.SAND if bank > half - 1.5 else Terrain.SOIL
	if _brook[i] < 1.5 + rough * 0.8:
		return Terrain.SAND
	var edge := _roads[i] + rough * 0.45
	if edge < 0.0:
		# two wheel tracks in the middle, some grass between them
		var in_road := -_roads[i]
		if absf(in_road - 0.75) < 0.22 and rough > -0.45:
			return Terrain.TRACK
		return Terrain.GRASS if in_road > 1.35 and rough > 0.24 else Terrain.ROAD
	if Vector2((x - 30.0) / 8.5, (z - 25.0) / 8.0).length() + rough * 0.25 < 1.0:
		return Terrain.SOIL
	if Vector2(x - PUMP.x, z - PUMP.z - 1.2).length() < 4.6 + rough or Vector2(x - FARM.x - 6.0, z - FARM.z).length() < 5.5 + rough * 2.0:
		return Terrain.ROAD
	match _fields[i]:
		PLOUGH, GARDEN:
			return Terrain.TRACK if fposmod(x if absf(x) > 40.0 else z, 1.5) < 0.75 else Terrain.SOIL
		WHEAT:
			return Terrain.STUBBLE
	return Terrain.GRASS


## Where the machines of the scrapyard work and drive; [param ground] puts a point on the ground.
static func scrap_places(ground: Callable) -> Dictionary:
	var out := {"heap": BIG_JUNK, "dump": DUMP, "box": BOX, "crane": CRANE, "bay": BAY, "base": UNLOADING, "hands": Vector3(25.5, 0, 28.9)}
	for name_: String in out:
		out[name_] = ground.call(out[name_])
	var axle := Vector3(0, 0, 1.42)
	out["bay_in"] = PackedVector3Array([Vector3(12, 0, HAUL_Z)]) + _bend(BAY.x, -1.0) + PackedVector3Array([BAY + axle])
	out["bay_out"] = PackedVector3Array([Vector3(BAY.x, 0, HAUL_Z - BEND)]) + _backwards(_bend(BAY.x, 1.0))
	out["base_in"] = PackedVector3Array([Vector3(-12, 0, HAUL_Z)]) + _bend(UNLOADING.x, 1.0) + PackedVector3Array([UNLOADING + axle])
	out["base_out"] = _backwards(_bend(UNLOADING.x, -1.0))
	# beside the pump, with the bed at its door, on the way back from the bay
	var stop := Vector3(PUMP.x - 1.2, 0, HAUL_Z)
	out["pump_stop"] = ground.call(stop)
	out["pump_in"] = PackedVector3Array([Vector3(PUMP.x + 7.0, 0, HAUL_Z), stop + Vector3(1.42, 0, 0)])
	out["push"] = [ground.call(Vector3(DUMP.x, 0, 15.0)), ground.call(DUMP - Vector3(0, 0, 2.45))]
	out["haul"] = PackedVector3Array([Vector3(DUMP.x - 1.0, 0, 32), Vector3(22, 0, HAUL_Z), Vector3(SCRAP.x, 0, HAUL_Z), Vector3(SCRAP.x, 0, 35.3)])
	out["home"] = PackedVector3Array([Vector3(-15, 0, HAUL_Z), Vector3(20, 0, HAUL_Z)])
	return out


## A quarter of a circle from the road to the north at this x; the road part lies to the west (-1) or to the east (1).
static func _bend(x: float, side: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 6:
		var angle := PI / 2 * i / 5.0
		out.append(Vector3(x + side * BEND * (1.0 - sin(angle)), 0, HAUL_Z - BEND * (1.0 - cos(angle))))
	return out


static func _backwards(way: PackedVector3Array) -> PackedVector3Array:
	way.reverse()
	return way


## The whole ground in a form that loads at once.
func bake() -> BakedGround:
	var out := BakedGround.new()
	for z in _size:
		for x in _size:
			out.tops.append(roundi(height(_point(x), _point(z)) / Terrain.VOXEL) + BakedGround.LIFT)
			out.kinds.append(kind(_point(x), _point(z)))
	return out


# --- where what grows ---

## How likely a tree is here, 0 to 1.
func woods_at(x: float, z: float) -> float:
	var out := 0.012
	for one in dense_woods():
		var far := Vector2(x - one.x, z - one.y).length() / one.z
		if far < 1.2:
			out = maxf(out, smoothstep(1.15, 0.8, far + _noise.get_noise_2d(x * 3.0, z * 3.0) * 0.25) * 0.8)
	return out


## Whether there is room for something that grows: no road, water, field, building or yard within so many metres.
func is_wild(x: float, z: float, room: float) -> bool:
	var i := _index(x, z)
	if _roads[i] < room or _fields[i] != NOTHING or _brook[i] < room + 0.5 or absf(z - river(x)) < river_half(x) + room:
		return false
	if x > -31.0 and x < 25.0 and z > -3.0 and z < 38.0:
		return false  # here the base will grow
	if x > 20.0 and x < 44.0 and z > 10.0 and z < 38.0 or absf(x - PUMP.x) < 8.0 and absf(z - PUMP.z) < 9.0:
		return false
	if x > 45.0 and x < 76.0 and z > 41.0 and z < 65.0:
		return false
	if absf(x) < 9.0 and z > -34.0 and z < 0.0:
		return false  # a free field of fire
	return houses().all(func(h: Array) -> bool: return Vector2(x - h[1].x, z - h[1].z).length() > float(h[3]) + room)
