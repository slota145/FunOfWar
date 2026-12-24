class_name LowPoly
extends RefCounted
## Builds flat-shaded low-poly meshes from tapered prisms and boxes, coloured per vertex.
## One shared material for everything, so a model made of many shapes is a single draw call.
##   var lp := LowPoly.new()
##   lp.prism(Vector3.ZERO, 0.2, 0.1, 0.5, 6, Color.RED)
##   var mesh := lp.commit()

static var _material: StandardMaterial3D

var _tool := SurfaceTool.new()


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.95
	return _material


## One flat triangle; corners clockwise when seen from outside.
func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_tool.set_normal((c - a).cross(b - a).normalized())
	_tool.set_color(color)
	_tool.add_vertex(a)
	_tool.add_vertex(b)
	_tool.add_vertex(c)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(a, b, c, color)
	triangle(a, c, d, color)


## A prism standing on [param base] along Y, [param bottom] and [param top] being its radii (0 = a point).
## [param basis] turns it around the base; [param squash] scales the cross-section.
func prism(base: Vector3, bottom: float, top: float, height: float, sides: int, color: Color,
		basis := Basis.IDENTITY, squash := Vector2.ONE) -> void:
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for i in sides:
		var angle := TAU * (i + 0.5) / sides
		var ring := Vector3(cos(angle) * squash.x, 0.0, sin(angle) * squash.y)
		low.append(base + basis * (ring * bottom))
		high.append(base + basis * (ring * top + Vector3.UP * height))
	var low_mid := base
	var high_mid := base + basis * (Vector3.UP * height)
	for i in sides:
		var j := (i + 1) % sides
		if top > 0.0:
			triangle(high[i], low[j], high[j], color)
			triangle(high_mid, high[i], high[j], color)
		if bottom > 0.0:
			triangle(high[i], low[i], low[j], color)
			triangle(low_mid, low[j], low[i], color)


## A box centred on [param centre]; [param taper] scales the top face.
func box(centre: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY, taper := 1.0) -> void:
	var h := size * 0.5
	var p := PackedVector3Array()
	for y: float in [-1.0, 1.0]:
		var k := taper if y > 0.0 else 1.0
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(centre + basis * Vector3(corner.x * h.x * k, y * h.y, corner.y * h.z * k))
	quad(p[4], p[5], p[6], p[7], color)
	quad(p[3], p[2], p[1], p[0], color)
	for i in 4:
		var j := (i + 1) % 4
		quad(p[i], p[j], p[j + 4], p[i + 4], color)


func commit() -> ArrayMesh:
	var mesh := _tool.commit()
	mesh.surface_set_material(0, material())
	return mesh


## The mesh as a node under [param parent].
func attach(parent: Node3D, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = commit()
	node.position = at
	parent.add_child(node)
	return node
