class_name BeachMap
extends BridgeMap
## The country behind the beach (docs/references/beach_overview.jpg). The base lies where it does at the bridge; in the
## north there are two cliffs with a gap between them, then the sand and the open sea.

const GROUND := "res://assets/maps/beach.res"
const SEA := -1.0
## So much deeper than the water nobody can wade any more.
const WADE := 0.8
## The cliffs: their edge over the beach and the one over the base, half of the gap, and how high they are.
const FRONT := -16.5
const BACK := 1.5
const GAP := 9.4
const HIGH := 3.5
## The water begins here, and boats run aground a little farther out.
const SHORE := -38.0
const AGROUND := -41.5
## Roads up to the cliffs from the base, and slides of sand up from the beach: x, half of the width.
const RAMPS: Array[Vector2] = [Vector2(-19, 2.9), Vector2(20, 2.9)]
const SLIDES: Array[Vector2] = [Vector2(-29, 2.6), Vector2(33, 2.6)]
const RAMP_LONG := 9.5
## Wooden stairs up from the base: x; and where they end above.
const STAIRS: Array[float] = [-13.0, 12.0]
const STAIRS_TOP := 0.5
const STAIRS_LONG := 5.6
const SLIDE_LONG := 9.0
## Our gun starts here, on the right cliff over the gap.
const CLIFF_GUN := Vector3(13.0, 0, -11.0)
const LIGHTHOUSE := Vector3(15.5, 0, -4.5)
const STEEP := 0.45

const PLACES: Array[Array] = [["lighthouse", LIGHTHOUSE, PI, 3.4], ["shed", Vector3(-46, 0, 14), 0.3, 5.0], ["cottage", Vector3(-58, 0, 24), 0.2, 5.0],
	["farmhouse", Vector3(53, 0, 50), PI, 6.5], ["barn", Vector3(68, 0, 54), PI / 2, 8.0], ["cottage", Vector3(-50, 0, 47), PI, 5.0], ["well", Vector3(-54, 0, 42), 0.0, 2.0]]
const LANDS: Array[Array] = [["wheat", Vector2(58, 18), Vector2(9, 8), 0.12], ["orchard", Vector2(-50, 58), Vector2(9, 7), 0.0], ["garden", Vector2(-62, 42), Vector2(5, 6), 0.0],
	["wheat", Vector2(28, 58), Vector2(8, 8), 0.05], ["plough", Vector2(-30, 58), Vector2(8, 7), -0.08]]
const WAYS: Array[Array] = [
	[[Vector2(-80, 33), Vector2(-52, 36), Vector2(-28, 36), Vector2(28.4, 36), Vector2(42, 38), Vector2(56, 40), Vector2(80, 37)], 1.5],
	[[Vector2(60, 40), Vector2(61, 52)], 1.2], [[Vector2(9.5, 36), Vector2(9.5, 41)], 1.9],
	[[Vector2(UNLOADING.x, UNLOADING.z - 1.5), Vector2(UNLOADING.x, HAUL_Z)], 1.5], [[Vector2(BAY.x, BAY.z - 1.5), Vector2(BAY.x, HAUL_Z)], 1.5],
	# along the cliffs, up to them, and on to the places from which one sees the sea
	[[Vector2(-1.5, 13), Vector2(-9, 9.5), Vector2(-17, 8.5), Vector2(-19, 3), Vector2(-19, -8)], 1.3],
	[[Vector2(-0.5, 12), Vector2(8, 8.5), Vector2(17, 8), Vector2(20, 3), Vector2(20, -8)], 1.3],
	[[Vector2(-19, 8.5), Vector2(-46, 11), Vector2(-80, 14)], 1.0],
	[[Vector2(-58, 26), Vector2(-57, 35)], 1.0],
	[[Vector2(0, -14), Vector2(-7, -23), Vector2(-22, -28)], 1.1], [[Vector2(0, -14), Vector2(8, -23), Vector2(24, -27)], 1.1],
]
const TREES_AT: Array[Vector3] = [Vector3(-76, 70, 22), Vector3(78, 74, 17), Vector3(4, 78, 15), Vector3(76, 6, 12), Vector3(-74, 0, 12), Vector3(-70, -8, 9), Vector3(66, -6, 9),
	Vector3(-78, 24, 9), Vector3(44, 74, 12), Vector3(-26, 77, 12), Vector3(-42, -6, 5), Vector3(48, -8, 5)]
## Rocks and sandbanks in the water: middle and radius.
const REEFS: Array[Vector3] = [Vector3(-37, -49, 3.0), Vector3(41, -51, 3.6), Vector3(-56, -46, 2.6), Vector3(60, -47, 2.6), Vector3(-68, -58, 3.0), Vector3(72, -60, 3.4)]
const BANKS: Array[Vector3] = [Vector3(-44, -46.5, 6.0), Vector3(50, -47.5, 6.5)]


func baked_file() -> String:
	return GROUND


func houses() -> Array[Array]:
	return PLACES


func fields() -> Array[Array]:
	return LANDS


func roads() -> Array[Array]:
	return WAYS


func brook() -> Array[Vector2]:
	return []


func dense_woods() -> Array[Vector3]:
	return TREES_AT


func water() -> float:
	return SEA


func _road_from() -> int:
	return -16


func _more_flats() -> Array[Array]:
	return []


## Nothing of the river is left here.
func river(_x: float) -> float:
	return -1000.0


# --- the ground ---

## Stones break in blocks: the noise of the edges goes in steps.
func _ragged(along: float, off: float) -> float:
	var step := floorf(along / 1.5) * 1.5
	return _noise.get_noise_2d(step * 1.6, off) * 3.4 + _noise.get_noise_2d(step * 7.0, off + 90.0) * 1.1


## Metres inside of a cliff, less than 0 outside.
func cliff(x: float, z: float) -> float:
	var side := signf(x)
	var into_gap := smoothstep(0.0, 1.0, (FRONT + 7.0 - z) / 7.0) * 2.5  # it opens towards the beach
	var out := minf(z - FRONT - _ragged(x, 10.0), BACK + _ragged(x, 200.0) * 0.7 - z)
	out = minf(out, absf(x) - GAP - into_gap - _ragged(z, 400.0 + side * 40.0) * 0.45)
	return out


## Roads up from behind and slides from the beach, from 0 to 1 along their way, or -1 beside them.
static func rise(x: float, z: float) -> float:
	for ramp in RAMPS:
		if absf(x - ramp.x) < ramp.y and z > BACK + 2.5 - RAMP_LONG and z < BACK + 5.0:
			return clampf((BACK + 2.5 - z) / RAMP_LONG, 0.0, 1.0)
	for slide in SLIDES:
		if absf(x - slide.x) < slide.y + 0.6 and z < FRONT + 4.5 and z > FRONT - SLIDE_LONG:
			return clampf((z - FRONT + SLIDE_LONG - 4.0) / SLIDE_LONG, 0.0, 1.0)
	for x_ in STAIRS:
		if absf(x - x_) < 1.45 and z > STAIRS_TOP - 2.0 and z < STAIRS_TOP + STAIRS_LONG + 1.0:
			return 1.0 if z < STAIRS_TOP else 0.0
	return -1.0


static func on_stairs(x: float, z: float) -> bool:
	return STAIRS.any(func(at: float) -> bool: return absf(x - at) < 0.7) and z > STAIRS_TOP - 0.8 and z < STAIRS_TOP + STAIRS_LONG + 0.8


## Metres from the water, less than 0 in the sea.
func shore(x: float, z: float) -> float:
	return z - SHORE - _noise.get_noise_1d(x * 1.3 + 50.0) * 4.5 * smoothstep(3.0, 14.0, absf(x))


func height(x: float, z: float) -> float:
	var up := cliff(x, z)
	var sand := shore(x, z)
	var h := 0.0
	if z > BACK - 6.0 and up < 0.0:
		h = super(x, z)
		h = lerpf(minf(h, 0.35), h, smoothstep(6.0, 22.0, z))
	# the beach falls to the sea, and goes on under it
	var beach := lerpf(SEA, 0.15, clampf(sand / 17.0, 0.0, 1.0)) + _noise.get_noise_2d(x * 2.0, z * 2.0) * 0.35 * smoothstep(1.0, 9.0, sand)
	if sand < 0.0:
		beach = SEA + maxf(sand * 0.17, -0.9) + minf(0.0, sand + 6.0) * 0.10
		for bank in BANKS:
			beach = maxf(beach, lerpf(-0.65, beach, smoothstep(0.35, 1.1, Vector2((x - bank.x) * 0.7, z - bank.y).length() / bank.z)))
	h = lerpf(beach, h, smoothstep(-15.0, -4.0, z))
	if up > -1.6:
		var ledge := 0.55 if _noise.get_noise_2d(floorf(x / 1.5) * 12.0, floorf(z / 1.5) * 12.0) > 0.05 else 0.0
		var top := HIGH + _noise.get_noise_2d(x * 1.4, z * 1.4 + 900.0) * 1.0 + smoothstep(30.0, 60.0, absf(x)) * 0.75
		if up > 0.0:
			h = top
		elif up > -1.1 and ledge > 0.0:
			h = lerpf(h, top, ledge)
	var climb := rise(x, z)
	if climb >= 0.0:
		var bottom := 0.0 if z > FRONT + 6.0 else 0.1
		h = lerpf(bottom, HIGH, climb)
	return h


## Too deep, or too steep to climb. Asked before a hole is dug, so digging does not change it.
var _closed := PackedByteArray()


func close_steep(terrain: Terrain) -> void:
	_closed.resize(_size * _size)
	for z in _size:
		for x in _size:
			var at := Vector2(_point(x), _point(z))
			var here := terrain.height_at(at.x, at.y)
			if here < SEA - WADE:
				_closed[z * _size + x] = 1
			elif at.y < BACK + 6.0 and at.y > FRONT - 8.0:
				for way: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
					if x + way.x < _size and z + way.y < _size and absf(terrain.height_at(_point(x + way.x), _point(z + way.y)) - here) > STEEP:
						# both columns and one on each side
						for k in range(-1, 3):
							var a := clampi(x + way.x * k, 0, _size - 1)
							var b := clampi(z + way.y * k, 0, _size - 1)
							_closed[b * _size + a] = 1
	# nobody climbs the stairs from the side
	for x in STAIRS:
		for side: float in [-1.0, 1.0]:
			for i in 12:
				for k in roundi(STAIRS_LONG * 4.0) + 2:
					_closed[_index(x + side * (0.72 + i * 0.1), STAIRS_TOP + k * 0.25)] = 1


func is_deep(x: float, z: float) -> bool:
	return not _closed.is_empty() and _closed[_index(x, z)] != 0 and not on_stairs(x, z)


func kind(x: float, z: float) -> int:
	var rough := _noise.get_noise_2d(x * 6.0, z * 6.0)
	var up := cliff(x, z)
	var climb := rise(x, z)
	if climb >= 0.0 and z < FRONT + 6.0:
		return Terrain.SAND if climb < 0.97 else Terrain.GRASS
	if up > -1.15 and climb < 0.0:
		if up < 0.3:
			return Terrain.ROCK
		if up < 0.8 + rough:
			return Terrain.GRASS if rough > -0.1 else Terrain.ROCK
	var sand := shore(x, z)
	if up <= 0.0 and climb < 0.0 and z < BACK + 2.0 + rough * 5.0 and (z < -2.0 or absf(x) < GAP + 3.0):
		var road_ := _roads[_index(x, z)]
		if sand > 3.0 and road_ < -0.2 and absf(-road_ - 0.75) < 0.24 and rough > -0.45:
			return Terrain.RUT
		if sand < 2.2 + rough * 2.0:
			return Terrain.WET
		return Terrain.SAND
	return super(x, z)


func is_wild(x: float, z: float, room: float) -> bool:
	if z < BACK + 4.0:
		if cliff(x, z) < room + 0.4 or rise(x, z) >= 0.0 or absf(x) < 27.0:
			return false  # on the cliffs only at the sides: the middle is for fortifications
		if _roads[_index(x, z)] < room or rise(x - room, z) >= 0.0 or rise(x + room, z) >= 0.0:
			return false
		return houses().all(func(h: Array) -> bool: return Vector2(x - h[1].x, z - h[1].z).length() > float(h[3]) + room)
	return super(x, z, room) and not (absf(x) < 24.0 and z < 12.0)
