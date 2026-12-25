class_name Meadow
extends Node3D
## Everything soft that grows on the ground: tufts of grass, flowers, reeds, wheat and vegetables, drawn in groups.
## Whatever is dug up, blown up, built on or driven over loses its grass.

const GROUP := 20.0
## Metres from which a group is not drawn any more.
const SEEN := 75.0

enum { GRASS, WHITE, YELLOW, REEDS, WHEAT, CABBAGE }

var terrain: Terrain
var _shader := ShaderMaterial.new()
var _meshes := {}
var _groups := {}
## Column -> [[MultiMesh, number in it], ...].
var _roots := {}


func _init(on: Terrain) -> void:
	terrain = on
	_shader.shader = preload("res://assets/shaders/grass.gdshader")


func plant(kind: int, x: float, z: float, size: float, turn: float, tint: Color) -> void:
	var y := terrain.height_at(x, z)
	var at := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), Vector3(x, y - 0.02, z))
	_groups.get_or_add([kind, floori(x / GROUP), floori(z / GROUP)], []).append([at, tint])


## Grass on every meadow, so many tufts on a square metre. [param rule] (x, z) -> how thick it is there (0 to 1), or unset.
func sow(density: float, noise: FastNoiseLite, rule := Callable()) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var gap := 1.0 / sqrt(density)
	var reach := terrain.reach() - 0.5
	var steps := int(reach * 2.0 / gap)
	for iz in steps:
		for ix in steps:
			var x := -reach + (ix + rng.randf()) * gap
			var z := -reach + (iz + rng.randf()) * gap
			if terrain.kind_at(x, z) != Terrain.GRASS:
				continue
			var thick := noise.get_noise_2d(x * 2.6 + 90.0, z * 2.6)
			if rng.randf() > 0.55 + thick * 1.3 or rule.is_valid() and rng.randf() > float(rule.call(x, z)):
				continue
			var tint := Color("6f9440").lerp(Color("a0a850"), clampf(0.5 + thick * 1.2 + rng.randf_range(-0.2, 0.2), 0.0, 1.0))
			plant(GRASS, x, z, rng.randf_range(0.7, 1.25), rng.randf() * TAU, tint)
			var bloom := noise.get_noise_2d(x * 4.0 - 200.0, z * 4.0)
			if bloom > 0.36 and rng.randf() < 0.75:
				plant(WHITE if noise.get_noise_2d(x * 0.8, z * 0.8 + 70.0) > 0.0 else YELLOW, x + 0.2, z + 0.1, rng.randf_range(0.8, 1.2),
					rng.randf() * TAU, Color.WHITE)


## Draws what was planted.
func finish() -> void:
	for key: Array in _groups:
		var things: Array = _groups[key]
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = _mesh(key[0])
		many.instance_count = things.size()
		for i in things.size():
			var at: Transform3D = things[i][0]
			many.set_instance_transform(i, at)
			many.set_instance_color(i, things[i][1])
			_roots.get_or_add(_column(at.origin.x, at.origin.z), []).append([many, i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = _shader
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = SEEN
		add_child(node)
	_groups.clear()
	terrain.touched = _mow


func _column(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / Terrain.VOXEL + terrain.size * 0.5), floori(z / Terrain.VOXEL + terrain.size * 0.5))


func _mow(x: int, z: int) -> void:
	var column := Vector2i(x, z)
	if _roots.has(column):
		for one: Array in _roots[column]:
			(one[0] as MultiMesh).set_instance_transform(one[1], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -30, 0)))
		_roots.erase(column)


func _mesh(kind: int) -> ArrayMesh:
	if not _meshes.has(kind):
		_meshes[kind] = _make(kind)
	return _meshes[kind]


## Blades are single triangles, dark at the root and light at the tip.
static func _make(kind: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + kind
	match kind:
		GRASS:
			for i in 11:
				_blade(tool, rng, 0.22, rng.randf_range(0.15, 0.36), 0.06, 0.13, Color(0.66, 0.70, 0.62), Color(1.12, 1.12, 1.05))
		WHITE, YELLOW:
			var petal := Color("f4f1e2") if kind == WHITE else Color("f2cf3e")
			for i in 5:
				var at := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
				var high := rng.randf_range(0.20, 0.34)
				_triangle(tool, at + Vector3(-0.012, 0, 0), at + Vector3(0.012, 0, 0), at + Vector3(0, high, 0), Color("5f7f38"), Color("6d8f40"))
				for k in 4:
					var a := TAU * k / 4.0 + 0.4
					var b := a + 1.1
					var top := at + Vector3(0, high, 0)
					_triangle(tool, top + Vector3(cos(a), 0.12, sin(a)) * 0.062, top + Vector3(cos(b), 0.12, sin(b)) * 0.062, top, petal, Color("e0a52c") if kind == WHITE else petal.darkened(0.15))
		REEDS:
			for i in 20:
				_blade(tool, rng, 0.45, rng.randf_range(0.8, 1.45), 0.10, 0.22, Color("4f6a30"), Color("8fa650"))
			for i in 5:
				var at := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
				var high := rng.randf_range(1.15, 1.6)
				_triangle(tool, at + Vector3(-0.012, 0, 0), at + Vector3(0.012, 0, 0), at + Vector3(0, high, 0), Color("5b7336"), Color("8a8f4a"))
				for turn: float in [0.0, PI / 2]:
					var side := Vector3(cos(turn), 0, sin(turn)) * 0.032
					var low := at + Vector3(0, high * 0.80, 0)
					var top := at + Vector3(0, high * 0.99, 0)
					_triangle(tool, low - side, low + side, top + side, Color("6e4526"), Color("80522e"))
					_triangle(tool, low - side, top + side, top - side, Color("6e4526"), Color("80522e"))
		WHEAT:
			for i in 14:
				var at := Vector3(rng.randf_range(-0.27, 0.27), 0, rng.randf_range(-0.27, 0.27))
				var lean := Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1))
				var high := rng.randf_range(0.62, 0.86)
				var side := Vector3(cos(i * 1.9), 0, sin(i * 1.9))
				_triangle(tool, at - side * 0.02, at + side * 0.02, at + lean + Vector3(0, high, 0), Color("a37c30"), Color("d9ae4a"))
				var ear := at + lean + Vector3(0, high - 0.04, 0)
				_triangle(tool, ear - side * 0.045, ear + side * 0.045, ear + lean * 0.6 + Vector3(0, 0.22, 0), Color("dcb04c"), Color("f2cf72"))
		CABBAGE:
			for i in 8:
				var a := TAU * i / 8.0
				var out := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-sin(a), 0, cos(a)) * 0.09
				_triangle(tool, out * 0.03 - side, out * 0.03 + side, out * 0.20 + Vector3(0, 0.22, 0), Color("4d7434"), Color("86ab4e"))
	return tool.commit()


static func _blade(tool: SurfaceTool, rng: RandomNumberGenerator, spread: float, high: float, thick: float, lean: float, low: Color, top: Color) -> void:
	var a := rng.randf() * TAU
	var at := Vector3(cos(a), 0, sin(a)) * spread * sqrt(rng.randf())
	var side := Vector3(cos(a * 3.0), 0, sin(a * 3.0)) * thick * 0.5
	var over := Vector3(rng.randf_range(-lean, lean), high, rng.randf_range(-lean, lean)) + at * 0.5
	_triangle(tool, at - side, at + side, at + over, low, top)


static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, low: Color, top: Color) -> void:
	for one: Array in [[a, low], [b, low], [c, top]]:
		tool.set_color(one[1])
		tool.set_normal(Vector3.UP)
		tool.add_vertex(one[0])
