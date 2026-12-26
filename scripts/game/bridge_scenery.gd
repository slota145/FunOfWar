class_name BridgeScenery
extends Node3D
## Fills the country around the bridge: the village, the farm, woods, fences, water and everything that grows.

const TREES: Array[String] = ["tree_spruce", "tree_oak", "tree_birch"]
## Tufts of grass on a square metre of thick meadow, per quality.
const GRASS := {"low": 1.1, "medium": 1.8, "high": 2.8}

var field: Battlefield
var map: BridgeMap
var _rng := RandomNumberGenerator.new()


func _init(on: Battlefield, plan: BridgeMap) -> void:
	field = on
	map = plan
	_rng.seed = 9


func _ready() -> void:
	var bridge := field.add_building("bridge", Vector3(0, -1.6, BridgeMap.RIVER), 0.0)
	bridge.set_meta("sturdy", true)
	for one: Array in map.houses():
		field.add_building(one[0], one[1], one[2])
	_add_water()
	_add_village()
	_add_farm()
	_add_depot()
	_add_poles()
	_add_rocks()
	_add_trees()
	field.woods.finish()
	_add_meadow()
	field.add_child(Horizon.new(field.terrain, map.noise()))


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, field.terrain.height_at(x, z), z)


## Something that stands still and never comes back when it is broken.
func _thing(model: String, x: float, z: float, yaw: float, half: Vector3, kind := "prop", size := 1.0) -> void:
	field.woods.add(model, kind, _ground(x, z), Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), half * size, yaw)


## A row of two-metre pieces from corner to corner. Some are missing.
func _row(model: String, points: Array[Vector2], half: Vector3, whole := 0.9, kind := "tree") -> void:
	for i in range(1, points.size()):
		var way := points[i] - points[i - 1]
		var count := maxi(1, roundi(way.length() / 2.0))
		for k in count:
			var at := points[i - 1] + way * ((k + 0.5) / count)
			if _rng.randf() < whole and map.road_far(at.x, at.y) > 0.5:
				_thing(model, at.x, at.y, -way.angle(), half, kind)


func _fence(points: Array[Vector2], whole := 0.92) -> void:
	_row("fence", points, Vector3(1.0, 0.55, 0.08), whole)


func _wall(points: Array[Vector2], whole := 0.8) -> void:
	_row("stone_wall", points, Vector3(1.0, 0.45, 0.22), whole, "prop")


func _add_village() -> void:
	_wall([Vector2(6.5, -48), Vector2(6.5, -70), Vector2(28, -70), Vector2(28, -48.5)], 0.85)
	_wall([Vector2(7.5, -48), Vector2(14, -48)], 0.8)
	_wall([Vector2(20, -48), Vector2(28, -48)], 0.8)
	_wall([Vector2(-18, -48), Vector2(-18, -62), Vector2(-6, -62)], 0.6)
	_wall([Vector2(-31, -40.5), Vector2(-31, -30), Vector2(-20, -30)], 0.75)
	_wall([Vector2(21, -40.5), Vector2(21, -31), Vector2(33, -31), Vector2(33, -40)], 0.7)
	_wall([Vector2(39, -48), Vector2(39, -58), Vector2(29, -58)], 0.6)
	_fence([Vector2(-6, -27.5), Vector2(-6, -30)], 1.0)
	for one: Array in [["horse_cart", -5.8, -46.6, 1.3, Vector3(0.85, 0.6, 1.2)], ["market_stall", 6.3, -47.0, PI, Vector3(1.0, 1.0, 0.6)],
			["fountain", 7.2, -40.4, 0.0, Vector3(0.9, 0.6, 0.9)], ["bench", 9.6, -40.6, 0.4, Vector3(0.8, 0.4, 0.3)], ["laundry_line", -28, -33, 0.2, Vector3.ZERO],
			["signpost", 6.4, -41.2, 0.5, Vector3(0.12, 1.0, 0.12)], ["street_lamp", -4.6, -41.4, 0.0, Vector3(0.12, 1.4, 0.12)],
			["street_lamp", 13.0, -47.0, PI, Vector3(0.12, 1.4, 0.12)], ["bicycle", 14.6, -47.7, 0.3, Vector3.ZERO], ["civilian_car", 22, -41.6, PI / 2 + 0.1, Vector3(0.85, 0.75, 1.9)],
			["flower_pots", 7.2, -33.0, 0.0, Vector3.ZERO], ["log", -20.5, -57, 0.6, Vector3(1.0, 0.25, 0.27)], ["wheelbarrow", -28.5, -49, 1.1, Vector3.ZERO]]:
		# a tank simply drives over thin posts
		_thing(one[0], one[1], one[2], one[3], one[4], "tree" if (one[4] as Vector3).x == 0.12 else "prop")


func _add_farm() -> void:
	_fence([Vector2(46, 43), Vector2(46, 64), Vector2(75, 64), Vector2(75, 42.5)], 0.95)
	_fence([Vector2(46, 43), Vector2(57, 43)], 0.95)
	_fence([Vector2(63, 43), Vector2(75, 43)], 0.95)
	for one: Array in [["haystack", 56, 58, 0.4, Vector3(1.0, 1.1, 1.0)], ["haystack", 60.5, 60, 1.4, Vector3(1.0, 1.1, 1.0)], ["horse_cart", 63.5, 58.5, 0.7, Vector3(0.85, 0.6, 1.2)],
			["wheelbarrow", 57, 50.5, 2.0, Vector3.ZERO], ["log", 48.4, 55, 0.2, Vector3(1.0, 0.25, 0.27)], ["log", 48.6, 55.7, 0.15, Vector3(1.0, 0.25, 0.27)]]:
		_thing(one[0], one[1], one[2], one[3], one[4])
	_fence_fields()


func _fence_fields() -> void:
	for one: Array in map.fields():
		var middle: Vector2 = one[1]
		var half: Vector2 = one[2] + Vector2(0.8, 0.8)
		if one[0] in ["orchard", "garden"]:
			var corners: Array[Vector2] = []
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
				corners.append(middle + (corner * half).rotated(one[3]))
			_fence(corners, 0.86)


## Bags around the depot with a gap towards the road, a tanker and a stack of drums.
func _add_depot() -> void:
	var pump := BridgeMap.PUMP
	for i in 17:
		var angle := lerpf(-0.42, PI + 0.42, i / 16.0)
		var at := Vector2(pump.x, pump.z + 1.6) + Vector2(cos(angle), sin(angle)) * 6.4
		_thing("sandbags_straight", at.x, at.y, PI / 2 - angle, Vector3(0.98, 0.45, 0.22))
	var lorry := SoldierRig.load_model("truck", self)
	var s := LowPoly.new()
	s.prism(Vector3(0, 1.72, -0.25), 0.82, 0.82, 2.85, 12, FuelDepot.TANK.darkened(0.12), Basis(Vector3.RIGHT, PI / 2))
	for z: float in [-0.25, 1.1, 2.5]:
		s.prism(Vector3(0, 1.72, z), 0.85, 0.85, 0.1, 12, Color("4c5236"), Basis(Vector3.RIGHT, PI / 2))
	s.prism(Vector3(0, 2.5, 1.1), 0.2, 0.2, 0.14, 8, Color("4c5236"))
	s.attach(lorry)
	var at := _ground(pump.x - 4.3, pump.z + 2.0)
	field.add_solid("prop", lorry, at, 0.12, Vector3(1.15, 1.2, 2.9))


func _add_poles() -> void:
	for run: Array in [[Vector2(-76, 30), Vector2(-30, 40)], [Vector2(-30, 40), Vector2(-7.5, 40)], [Vector2(-7.5, 40), Vector2(44, 42)], [Vector2(-76, -40.5), Vector2(-34, -40.8)],
			[Vector2(38, -40.5), Vector2(76, -39)]]:
		_poles(run[0], run[1])


func _poles(from: Vector2, to: Vector2) -> void:
	var way := to - from
	var count := roundi(way.length() / 14.0)
	for i in count:
		var at := from + way * (float(i) / count)
		_thing("telegraph_pole", at.x, at.y, PI / 2 - way.angle(), Vector3(0.14, 2.8, 0.14), "tree")


func _add_rocks() -> void:
	# on the banks, but not where the fighting is
	for i in 300:
		var x := _rng.randf_range(-78, 78)
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		if absf(x) < 13.0:
			continue
		var z := map.river(x) + side * (map.river_half(x) + _rng.randf_range(-1.6, 1.3))
		var big := _rng.randf() < 0.22 and absf(x) > 24.0
		var size := _rng.randf_range(0.7, 1.5) if big else _rng.randf_range(0.5, 1.4)
		_thing("rock_big" if big else "rock_small", x, z, _rng.randf() * TAU, Vector3(0.9, 0.5, 0.55) if big else Vector3.ZERO, "prop", size)
	for i in 420:
		var x := _rng.randf_range(-78, 78)
		var z := _rng.randf_range(-78, 78)
		if not map.is_wild(x, z, 1.4):
			continue
		if i % 14 == 0:  # an outcrop
			for k in 4:
				_thing("rock_big", x + _rng.randf_range(-1.6, 1.6), z + _rng.randf_range(-1.6, 1.6), _rng.randf() * TAU, Vector3(0.9, 0.5, 0.55), "prop", _rng.randf_range(0.8, 1.7))
		elif i % 3 == 0:
			_thing("rock_small", x, z, _rng.randf() * TAU, Vector3.ZERO, "prop", _rng.randf_range(0.6, 1.3))
		else:
			_thing("bush", x, z, _rng.randf() * TAU, Vector3.ZERO, "prop", _rng.randf_range(0.55, 1.1))


func _add_trees() -> void:
	var gap := 2.7
	var steps := int(156.0 / gap)
	for ix in steps:
		for iz in steps:
			var x := -78.0 + (ix + _rng.randf()) * gap
			var z := -78.0 + (iz + _rng.randf()) * gap
			var likely := map.woods_at(x, z)
			if _rng.randf() > likely or not map.is_wild(x, z, 2.2):
				continue
			var spruce := map.noise().get_noise_2d(x * 0.9 - 500.0, z * 0.9) > 0.0
			_tree("tree_spruce" if spruce == (_rng.randf() < 0.85) else TREES[1 + _rng.randi() % 2], x, z, _rng.randf_range(0.7, 1.05))
			if likely > 0.3 and _rng.randf() < 0.16:
				_thing("bush", x + 1.2, z + 0.6, _rng.randf() * TAU, Vector3.ZERO, "prop", _rng.randf_range(0.6, 1.0))
	for one: Array in map.fields():
		if one[0] == "orchard":
			var half: Vector2 = one[2]
			for ix in int(half.x / 1.9):
				for iz in int(half.y / 1.9):
					var at: Vector2 = one[1] + Vector2(-half.x + 1.9 + ix * 3.8, -half.y + 1.9 + iz * 3.8).rotated(one[3])
					_tree("tree_oak", at.x, at.y, _rng.randf_range(0.46, 0.56))


func _tree(model: String, x: float, z: float, size: float) -> void:
	var yaw := _rng.randf() * TAU
	field.woods.add(model, "tree", _ground(x, z) - Vector3(0, 0.1, 0), Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), Vector3(0.22, 1.6, 0.22), yaw)


func _add_meadow() -> void:
	var meadow := Meadow.new(field.terrain)
	field.add_child(meadow)
	meadow.sow(GRASS[Game.quality()], map.noise())
	_plant_wet(meadow)
	_plant_fields(meadow)
	meadow.finish()


## Reeds along the river, not in front of the bridge.
func _plant_wet(meadow: Meadow) -> void:
	for i in 420:
		var x := _rng.randf_range(-79, 79)
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		if absf(x) < 9.0 or map.noise().get_noise_1d(x * 5.0 + side * 300.0) < 0.0:
			continue
		var z := map.river(x) + side * (map.river_half(x) + _rng.randf_range(-1.3, 0.2))
		meadow.plant(Meadow.REEDS, x, z, _rng.randf_range(0.7, 1.05), _rng.randf() * TAU, Color.WHITE)


func _plant_fields(meadow: Meadow) -> void:
	for one: Array in map.fields():
		var crop: int = {"wheat": Meadow.WHEAT, "garden": Meadow.CABBAGE}.get(one[0], -1)
		if crop < 0:
			continue
		var half: Vector2 = one[2]
		var gap := 0.62 if crop == Meadow.WHEAT else 0.75
		for ix in int(half.x * 2.0 / gap):
			for iz in int(half.y * 2.0 / gap):
				var at: Vector2 = one[1] + Vector2(-half.x + (ix + 0.5) * gap, -half.y + (iz + 0.5) * gap).rotated(one[3])
				if map.field_at(at.x, at.y) == BridgeMap.NOTHING:
					continue
				if crop == Meadow.CABBAGE and field.terrain.kind_at(at.x, at.y) != Terrain.SOIL:
					continue
				if crop == Meadow.WHEAT:
					at += Vector2(_rng.randf_range(-0.15, 0.15), _rng.randf_range(-0.15, 0.15))
				meadow.plant(crop, at.x, at.y, _rng.randf_range(0.85, 1.15), _rng.randf() * TAU, Color.WHITE.darkened(_rng.randf() * 0.12))


# --- water ---

func _add_water() -> void:
	var look := ShaderMaterial.new()
	look.shader = preload("res://assets/shaders/water.gdshader")
	look.set_shader_parameter("noise", _wave_noise())
	var line := PackedVector2Array()
	var halves := PackedFloat32Array()
	for x in range(-118, 119):
		line.append(Vector2(x, map.river(clampf(x, -80, 80))))
		halves.append(map.river_half(clampf(x, -80, 80)))
	_stream(line, halves, look)
	look = look.duplicate()
	look.set_shader_parameter("foaming", 0.3)
	line = PackedVector2Array()
	halves = PackedFloat32Array()
	for i in range(1, map.brook().size()):
		for k in 14:
			line.append(map.brook()[i - 1].lerp(map.brook()[i], k / 14.0))
			halves.append(1.55)
	_stream(line, halves, look)


func _wave_noise() -> NoiseTexture2D:
	var waves := NoiseTexture2D.new()
	waves.seamless = true
	waves.width = 256
	waves.height = 256
	waves.generate_mipmaps = true
	waves.noise = FastNoiseLite.new()
	(waves.noise as FastNoiseLite).frequency = 0.02
	return waves


## A ribbon of water along a line.
func _stream(line: PackedVector2Array, halves: PackedFloat32Array, look: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ACROSS := 8
	for i in line.size():
		var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-way.y, way.x)
		for k in ACROSS + 1:
			var off := lerpf(-1.0, 1.0, float(k) / ACROSS) * (halves[i] + 0.9)
			var at := line[i] + side * off
			tool.set_normal(Vector3.UP)
			tool.set_uv(at * 0.1)
			tool.set_uv2(Vector2((halves[i] - 0.35 - absf(off)) * (1.0 if halves[i] > 3.0 else 2.0), i))
			tool.add_vertex(Vector3(at.x, BridgeMap.WATER, at.y))
	for i in line.size() - 1:
		for k in ACROSS:
			var a := i * (ACROSS + 1) + k
			for j: int in [a, a + ACROSS + 1, a + 1, a + 1, a + ACROSS + 1, a + ACROSS + 2]:
				tool.add_index(j)
	tool.generate_tangents()
	var water := MeshInstance3D.new()
	water.mesh = tool.commit()
	water.material_override = look
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
