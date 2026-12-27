class_name BeachScenery
extends BridgeScenery
## Fills the coast (docs/references/beach_view.jpg): the sea with ships on the horizon, rocks, barriers on the sand,
## the lighthouse, and behind the cliffs the same kind of country as at the bridge.

## Half of the size of a barrier; tanks press them flat.
const HEDGEHOG := Vector3(0.55, 0.5, 0.55)
## Distance from the shore -> a row of points of the water.
const ROWS: Array[float] = [-3.0, -1.6, -0.6, 0.4, 1.4, 2.6, 4.0, 6.0, 9.0, 13.0, 18.0, 25.0, 34.0, 46.0, 62.0, 85.0, 120.0, 170.0, 250.0, 390.0]
const SHIPS: Array[Vector3] = [Vector3(-96, 0, -196), Vector3(-44, 0, -238), Vector3(6, 0, -190), Vector3(52, 0, -226), Vector3(104, 0, -186), Vector3(-150, 0, -172),
	Vector3(168, 0, -210), Vector3(24, 0, -280)]

var _ships: Array[Node3D] = []
var _t := 0.0


func _ready() -> void:
	for one: Array in map.houses():
		field.add_building(one[0], one[1], one[2])
	_add_stairs()
	_add_sea()
	_add_ships()
	_add_farm()
	_add_depot()
	_add_poles()
	_add_beach()
	_add_rocks()
	_add_trees()
	field.woods.finish()
	_add_meadow()
	field.add_child(Horizon.new(field.terrain, map.noise(), BeachMap.SHORE))


func _process(delta: float) -> void:
	_t += delta
	for i in _ships.size():
		_ships[i].position.y = BeachMap.SEA - 0.6 + 0.35 * sin(_t * 0.5 + i * 1.7)
		_ships[i].rotation.z = 0.018 * sin(_t * 0.43 + i)


## Shorter ways up, for people only. Nobody shoots them down: BeachMap knows where they are.
func _add_stairs() -> void:
	for x in BeachMap.STAIRS:
		var stairs := field.add_building("cliff_stairs", Vector3(x, 0.0, BeachMap.STAIRS_TOP + BeachMap.STAIRS_LONG * 0.5), PI)
		stairs.set_meta("sturdy", true)


func _add_farm() -> void:
	_fence([Vector2(46, 45), Vector2(46, 64), Vector2(75, 64), Vector2(75, 44.5)], 0.95)
	_fence([Vector2(46, 45), Vector2(57, 45)], 0.95)
	_fence([Vector2(63, 45), Vector2(75, 45)], 0.95)
	_fence([Vector2(-66, 15), Vector2(-66, 31), Vector2(-52, 31)], 0.8)
	_wall([Vector2(-34, 15), Vector2(-34, 29)], 0.7)
	for one: Array in [["haystack", 56, 60, 0.4, Vector3(1.0, 1.1, 1.0)], ["haystack", 60.5, 61, 1.4, Vector3(1.0, 1.1, 1.0)], ["horse_cart", 63.5, 59.5, 0.7, Vector3(0.85, 0.6, 1.2)],
			["wheelbarrow", 57, 53.5, 2.0, Vector3.ZERO], ["laundry_line", -56, 29, 0.2, Vector3.ZERO], ["signpost", 2.6, 9.0, 0.5, Vector3(0.12, 1.0, 0.12)],
			["horse_cart", -43, 18, 0.4, Vector3(0.85, 0.6, 1.2)]]:
		_thing(one[0], one[1], one[2], one[3], one[4], "tree" if (one[4] as Vector3).x == 0.12 else "prop")
	_fence_fields()


func _add_poles() -> void:
	for run: Array in [[Vector2(-76, 30), Vector2(-30, 40)], [Vector2(-30, 40), Vector2(-7.5, 40)], [Vector2(-7.5, 40), Vector2(44, 42)]]:
		_poles(run[0], run[1])


# --- the sand ---

## Hedgehogs, stakes, pieces of wire and what the sea has left.
func _add_beach() -> void:
	for x in range(-70, 71, 5):
		if absf(x) < 4.0:
			continue
		var at := Vector2(x + _rng.randf_range(-1.2, 1.2), -33.0 + _rng.randf_range(-1.6, 1.2) + (1.6 if posmod(x, 10) else 0.0))
		if _rng.randf() < 0.86:
			_thing("hedgehog", at.x, at.y, _rng.randf() * TAU, HEDGEHOG)
	for x in range(-74, 75, 4):
		if _rng.randf() < 0.55:
			var z := -36.4 + _rng.randf_range(-0.8, 0.8)
			_thing("beach_stake", x, z, _rng.randf_range(-0.3, 0.3), Vector3(0.12, 0.9, 0.12), "tree", _rng.randf_range(0.8, 1.05))
	for run: Array in [[-17.0, -27.5, 3], [11.0, -28.5, 3], [-43.0, -29.0, 4], [38.0, -27.0, 4], [-63.0, -27.0, 3], [60.0, -28.0, 4]]:
		for k in int(run[2]):
			_thing("fence", run[0] + k * 2.05, run[1] + 0.25 * sin(k * 1.9), 0.06 * k, Vector3(1.0, 0.55, 0.08), "tree")
	for i in 16:
		var x := _rng.randf_range(-70, 70)
		if absf(x) > 5.0:
			_thing("log", x, _rng.randf_range(-36.0, -24.0), _rng.randf() * TAU, Vector3(1.0, 0.25, 0.27) if i % 2 else Vector3.ZERO, "prop", _rng.randf_range(0.7, 1.0))
	_thing("planks", -10.6, -19.0, 0.6, Vector3.ZERO)
	_thing("barrel", -9.6, -16.2, 0.0, Vector3(0.3, 0.45, 0.3))
	_thing("barrel", 10.4, -18.4, 0.0, Vector3(0.3, 0.45, 0.3))


func _add_rocks() -> void:
	var beach: BeachMap = map
	# fallen blocks at the foot of the cliffs
	for i in 900:
		var x := _rng.randf_range(-79, 79)
		var z := _rng.randf_range(BeachMap.FRONT - 5.0, BeachMap.BACK + 4.0)
		var up := beach.cliff(x, z)
		if up > -0.7 or up < -2.4 or absf(x) < BeachMap.GAP - 2.4 or absf(x) < BeachMap.GAP + 0.5 and z > -14.0 and z < 0.0 or BeachMap.rise(x, z) >= 0.0 or BeachMap.rise(x - 1.4, z) >= 0.0 or BeachMap.rise(x + 1.4, z) >= 0.0:
			continue
		var big := _rng.randf() < 0.32
		_thing("rock_big" if big else "rock_small", x, z, _rng.randf() * TAU, Vector3(0.9, 0.5, 0.55) if big else Vector3.ZERO, "prop",
			_rng.randf_range(0.7, 1.35) if big else _rng.randf_range(0.7, 1.6))
	for reef in BeachMap.REEFS:
		for i in int(reef.z * 5.0):
			var off := Vector2.from_angle(_rng.randf() * TAU) * reef.z * sqrt(_rng.randf())
			var size := _rng.randf_range(1.6, 3.4) * (1.25 - off.length() / reef.z * 0.6)
			var at := Vector3(reef.x + off.x * 1.4, BeachMap.SEA - 0.55 * size * 0.5, reef.y + off.y)
			field.woods.add("rock_big", "prop", at, Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(1.0, _rng.randf_range(1.0, 1.7), 1.0) * size), Vector3(0.9, 0.5, 0.55) * size)
	for i in 40:
		var x := _rng.randf_range(-76, 76)
		if absf(x) > 7.0:
			_thing("rock_small", x, _rng.randf_range(-36.0, -21.0), _rng.randf() * TAU, Vector3.ZERO, "prop", _rng.randf_range(0.6, 1.5))
	for i in 420:
		var x := _rng.randf_range(-78, 78)
		var z := _rng.randf_range(BeachMap.FRONT, 78)
		if not map.is_wild(x, z, 1.4):
			continue
		if i % 14 == 0:
			for k in 4:
				_thing("rock_big", x + _rng.randf_range(-1.6, 1.6), z + _rng.randf_range(-1.6, 1.6), _rng.randf() * TAU, Vector3(0.9, 0.5, 0.55), "prop", _rng.randf_range(0.8, 1.7))
		elif i % 3 == 0:
			_thing("rock_small", x, z, _rng.randf() * TAU, Vector3.ZERO, "prop", _rng.randf_range(0.6, 1.3))
		else:
			_thing("bush", x, z, _rng.randf() * TAU, Vector3.ZERO, "prop", _rng.randf_range(0.55, 1.1))


## Tufts of dry grass on the sand below the cliffs, instead of reeds.
func _plant_wet(meadow: Meadow) -> void:
	for i in 1500:
		var x := _rng.randf_range(-79, 79)
		var z := _rng.randf_range(-31.0, -9.0)
		if field.terrain.kind_at(x, z) == Terrain.SAND and map.road_far(x, z) > 0.4 and map.noise().get_noise_2d(x * 3.0, z * 3.0 + 40.0) > 0.18:
			meadow.plant(Meadow.GRASS, x, z, _rng.randf_range(0.7, 1.2), _rng.randf() * TAU, Color("b7a75c").darkened(_rng.randf() * 0.15))


# --- the sea ---

func _add_sea() -> void:
	var look := ShaderMaterial.new()
	look.shader = preload("res://assets/shaders/sea.gdshader")
	look.set_shader_parameter("noise", _wave_noise())
	var across := PackedFloat32Array()
	for x in range(-80, 81, 2):
		across.append(x)
	for k in 9:
		across.append(80.0 + pow(k + 1.0, 1.9) * 7.0)
		across.insert(0, -across[-1])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var beach: BeachMap = map
	for x in across:
		var line := BeachMap.SHORE - beach.shore(clampf(x, -80.0, 80.0), BeachMap.SHORE)
		for far in ROWS:
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(x, far) * 0.1)
			tool.set_uv2(Vector2(far, x))
			tool.add_vertex(Vector3(x, BeachMap.SEA, lerpf(line, BeachMap.SHORE, clampf(far / 60.0, 0.0, 1.0)) - far))
	for i in across.size() - 1:
		for k in ROWS.size() - 1:
			var a := i * ROWS.size() + k
			for j: int in [a, a + 1, a + ROWS.size(), a + ROWS.size(), a + 1, a + ROWS.size() + 1]:
				tool.add_index(j)
	tool.generate_tangents()
	var water := MeshInstance3D.new()
	water.mesh = tool.commit()
	water.material_override = look
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _add_ships() -> void:
	for i in SHIPS.size():
		var ship := SoldierRig.load_model("far_ship", self)
		ship.position = SHIPS[i]
		ship.rotation.y = PI + (0.9 if i % 3 == 0 else -1.0 if i % 3 == 1 else 0.35)
		for mesh: GeometryInstance3D in ship.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ships.append(ship)
