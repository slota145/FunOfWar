extends PlayScreen
## The training range: walk, dig, shoot at targets, take a tank for a ride,
## pull houses down, and build fortifications with two helpers. No enemy and no way to lose.

const START := Vector3(0, 0, 14)
const HOUSE := Vector3(13, 0, -11)
const BARN := Vector3(-16, 0, -13)
const SHED := Vector3(24, 0, 4)
const CAMP := Vector3(-9, 0, 17)
## Piles of scrap and drums, the pump of the fuel depot and the scrapyard.
const SCRAP := Vector3(-3.0, 0, 21.5)
const FUEL := Vector3(0.2, 0, 21.5)
const PUMP := Vector3(5.0, 0, 21.5)
const JUNK := Vector3(10.8, 0, 21.5)
const TANKS := {"medium_tank": Vector3(7, 0, 13), "heavy_tank": Vector3(13.5, 0, 13)}
const TARGETS: Array[Vector3] = [Vector3(-6, 0, -9), Vector3(-2.5, 0, -12), Vector3(1, 0, -8), Vector3(3.5, 0, -14), Vector3(0, 0, -19)]


func _place(what: String) -> Vector3:
	return {"start": START, "scrap": SCRAP, "fuel": FUEL, "pump": PUMP, "junk": JUNK}[what]


func _prepare_ground() -> void:
	_dig_trench()


func _fill_yard() -> void:
	# new trenches can join the one that is already here
	for run: Array in [[-9.0, -7.5], [-7.5, -5.0], [-5.0, -2.5], [-2.5, 0.0], [0.0, 2.5], [2.5, 4.5]]:
		var z := _trench((run[0] + run[1]) * 0.5)
		yard.lines.append({"kind": "trench", "a": Vector3(run[0], 0, z), "b": Vector3(run[1], 0, z), "front": Vector3.FORWARD,
			"built": true})
		yard.lining.board(_on_ground(Vector3((run[0] + run[1]) * 0.5, 0, z)), 0.0, (run[1] - run[0]) * 0.5)
	yard.give("scrap", 4)
	yard.give("fuel", 3)


func _paper() -> Texture2D:
	return load("res://assets/maps/training_range_paper.jpg")


func _height(x: float, z: float) -> float:
	var h := _noise.get_noise_2d(x, z) * 1.3 + 0.35
	var edge := maxf(absf(x), absf(z))
	h += smoothstep(26.0, 36.0, edge) * 1.6
	for flat: Array in [[HOUSE, 7.5], [BARN, 8.5], [SHED, 5.5], [CAMP, 6.0], [START, 5.0], [FUEL, 9.0], [JUNK, 4.0], [TANKS["medium_tank"], 5.0], [TANKS["heavy_tank"], 5.0]]:
		var far := Vector2(x - flat[0].x, z - flat[0].z).length()
		h = lerpf(0.0, h, smoothstep(float(flat[1]), float(flat[1]) + 5.0, far))
	return h


## A stretch of trench to start with, its soil thrown forward.
func _dig_trench() -> void:
	for i in 54:
		var x := -8.9 + i * 0.25
		for k in 12:
			var off := -1.6 + k * 0.25
			field.terrain.shift(x, _trench(x) + off, Yard.BANK if off < -1.0 or off > 0.7 else -Yard.STEP_DEPTH if off < -0.3 else -Yard.TRENCH_DEPTH)


static func _trench(x: float) -> float:
	return 3.0 + (0.75 if fposmod(x, 5.0) < 2.5 else 0.0)


func _kind(x: float, z: float) -> int:
	if x > -10.0 and x < 5.5 and absf(z - _trench(x) + 0.25) < 1.6:
		return Terrain.SOIL
	if Vector2(x - PUMP.x, z - PUMP.z - 1.0).length() < 3.2 + _noise.get_noise_2d(x * 9.0, z * 9.0) * 0.8:
		return Terrain.ROAD
	var road := 9.5 + _noise.get_noise_1d(x * 3.0) * 4.0
	return Terrain.ROAD if absf(z - road) < 1.5 else Terrain.GRASS


func _add_world() -> void:
	field.add_building("house", HOUSE, PI)
	field.add_building("barn", BARN, PI)
	field.add_building("shed", SHED, PI / 2)
	field.add_building("outhouse", HOUSE + Vector3(8.5, 0, 1.0), PI)
	for kind: String in TANKS:
		var one := Tank.new(field, kind)
		one.place(_on_ground(TANKS[kind]), 0.0)
		tanks.append(one)
	var board := _target_mesh()
	for at in TARGETS:
		var node := MeshInstance3D.new()
		node.mesh = board
		field.add_solid("target", node, _on_ground(at), _noise.get_noise_2d(at.x * 9.0, at.z) * 0.8, Vector3(0.36, 0.85, 0.07))
	_prop("big_tent", CAMP, 0.3, Vector3(3.3, 1.5, 2.6))
	_prop("truck", CAMP + Vector3(-9, 0, -3), 1.2, Vector3(1.15, 1.2, 2.9))
	_prop("field_kitchen", CAMP + Vector3(6.2, 0, -1.5), 2.6, Vector3(0.75, 0.9, 0.9))
	for i in 4:
		_prop("ammo_crate", CAMP + Vector3(4.6 + 0.95 * (i % 2), 0, 1.4 + 0.6 * (i / 2)), 0.08 * i, Vector3(0.4, 0.17, 0.2))
	for i in 3:
		_prop("sandbags_straight", Vector3(-7.5 + i * 2.05, 0, -2.5), 0.0, Vector3(1.0, 0.5, 0.23))
	for i in 3:
		_prop("barbed_wire", Vector3(5.6 + i * 2.0, 0, 0.5), 0.0, Vector3(1.0, 0.5, 0.35), "wire")
	_prop("hedgehog", Vector3(6.5, 0, -3.5), 0.5, Vector3(0.6, 0.6, 0.6))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var kinds := ["tree_spruce", "tree_oak", "tree_birch"]
	for i in 44:
		var angle := TAU * i / 44.0 + rng.randf_range(-0.05, 0.05)
		var far := rng.randf_range(27.0, 33.5)
		var at := Vector3(cos(angle), 0, sin(angle)) * far
		if i % 9 == 0:
			at *= 0.72
		if at.distance_to(CAMP) < 9.0 or at.distance_to(FUEL) < 9.5 or at.distance_to(JUNK) < 5.0 or at.distance_to(BARN) < 10.0 or at.distance_to(SHED) < 8.0 or at.distance_to(HOUSE) < 10.0:
			continue
		var tree := SoldierRig.load_model(kinds[rng.randi() % 3], field)
		field.add_solid("tree", tree, _on_ground(at) - Vector3(0, 0.1, 0), rng.randf() * TAU, Vector3(0.22, 1.6, 0.22))
		tree.scale = Vector3.ONE * rng.randf_range(0.65, 0.95)
	var meadow := Meadow.new(field.terrain)
	field.add_child(meadow)
	meadow.sow(BridgeScenery.GRASS[Game.quality()], _noise)
	meadow.finish()
	field.add_child(Horizon.new(field.terrain, _noise))


## A wooden fellow with a painted ring on his chest.
static func _target_mesh() -> ArrayMesh:
	var s := LowPoly.new()
	var wood := Color("b08a57")
	for x: float in [-0.14, 0.14]:
		s.box(Vector3(x, 0.3, 0.03), Vector3(0.07, 0.6, 0.05), wood.darkened(0.3))
	s.box(Vector3(0, 0.88, 0), Vector3(0.62, 0.72, 0.06), wood, Basis.IDENTITY, 0.94)
	s.box(Vector3(0, 1.43, 0), Vector3(0.30, 0.34, 0.06), wood.lightened(0.05))
	s.box(Vector3(0, 1.60, 0), Vector3(0.42, 0.13, 0.08), Color("5b6a78"), Basis.IDENTITY, 0.7)
	var flat := Basis(Vector3.RIGHT, PI / 2)
	for ring: Array in [[0.23, Color("efe6cc")], [0.16, Color("b8402e")], [0.08, Color("efe6cc")]]:
		s.prism(Vector3(0, 0.92, 0.031 + 0.004 * (0.23 - ring[0]) * 20.0), ring[0], ring[0], 0.006, 12, ring[1], flat)
		s.prism(Vector3(0, 0.92, -0.037 - 0.004 * (0.23 - ring[0]) * 20.0), ring[0], ring[0], 0.006, 12, ring[1], flat)
	return s.commit()
