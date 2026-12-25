class_name VoxelBuilding
extends Node3D
## A building of 10 cm voxels that can be shot to pieces. The front faces -z, the origin lies on the ground.
##   var house := VoxelBuilding.create("house")
##   add_child(house)
##   house.explode(point, VoxelBuilding.SHELL)
## Intact buildings of one kind share their meshes and textures. The first hit gives a building its own copy.
## All destruction is computed on a worker thread, so a hole shows up a frame or two after the hit.

## Something was knocked off: [param material] is the most common one (VoxelModel.PLASTER...).
signal hit(point: Vector3, material: int, voxels: int)
signal pane_broken(point: Vector3, is_net: bool)
signal door_broken(point: Vector3)
## A part lost its support and starts to fall, then hits the ground.
signal part_fell(point: Vector3, voxels: int)
signal part_landed(point: Vector3, voxels: int)
## The new shape is visible and solid.
signal changed

## Typical hits as (radius in metres, power). Walls: a bullet only chips plaster, a shell opens about 1 m.
const BULLET := Vector2(0.05, 1.0)
const HEAVY_BULLET := Vector2(0.05, 1.6)
const GRENADE := Vector2(0.6, 5.0)
const SHELL := Vector2(0.72, 12.0)
const HEAVY_SHELL := Vector2(1.25, 16.0)
const BOMB := Vector2(3.2, 16.0)

const FOLDER := "res://assets/buildings/"
const _SHADER := preload("res://assets/shaders/voxel.gdshader")
const _PANE_SHADER := preload("res://assets/shaders/voxel_pane.gdshader")

static var _kinds: Dictionary[String, Dictionary] = {}
static var _pane_material: ShaderMaterial

@export var kind := "house"
## Walls that people and vehicles bump into (windows and doors are open to them).
@export var solid := true
## Results on a worker thread; switch off to get them at once (tests, pictures).
## Metres from which the building is drawn in one piece, and from which panes and doors are not drawn at all.
const FAR_OFF := 32.0
const SMALL_SEEN := 60.0

@export var threaded := true
## Turns per second of the sails of a windmill.
@export var sail_speed := 0.06

var roof_visible := true:
	set(value):
		roof_visible = value
		_apply_roof()

var model: VoxelModel
var grid: VoxelGrid
## No part of it is farther from its middle than this, along x or z.
var wide := 0.0
## Time the last steps took, in microseconds, for measuring.
var last_worker_usec := 0
var last_apply_usec := 0

var _shared := true
var _chunks: Array[AABB] = []
var _cap_chunks := 0
var _nodes: Array[MeshInstance3D] = []
var _caps: Array[MeshInstance3D] = []
var _shapes: Array[CollisionShape3D] = []
var _material: ShaderMaterial
var _texture: Texture2DArray
## Panes below and above the cut.
var _pane_nodes: Array[MeshInstance3D] = []
## The whole building in one piece, drawn from afar while nothing is broken: a village would be hundreds of draw calls.
var _whole: MeshInstance3D
var _broken: Dictionary[int, bool] = {}
var _doors: Array[Node3D] = []
var _sails: Node3D
var _debris: VoxelDebris
var _wear: Dictionary[int, float] = {}
var _blasts: Array[Dictionary] = []
var _heaps: Array[Dictionary] = []
var _needs_check := false
var _job: VoxelDamage
## New collision faces by chunk. The physics engine needs 1-2 ms for each, so one is set per frame.
var _late_shapes: Dictionary[int, PackedVector3Array] = {}
var _task := -1
## Falling parts: {"node", "speed", "way", "spin", "piece"}.
var _falling: Array[Dictionary] = []
var _full_count := 1
var _rng := RandomNumberGenerator.new()


static func create(new_kind: String) -> VoxelBuilding:
	var building := VoxelBuilding.new()
	building.kind = new_kind
	return building


## Loads and meshes a kind ahead of time, for example behind a loading screen.
static func warm_up(names: Array[String]) -> void:
	for one in names:
		_load_kind(one)


## Only the picture of a kind, without rooms to break: for ghosts of what is not built yet.
static func picture(named: String) -> Node3D:
	var out := Node3D.new()
	for mesh: Mesh in _load_kind(named)["meshes"]:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		out.add_child(node)
	return out


static func forget_kinds() -> void:
	_kinds.clear()


static func _load_kind(named: String) -> Dictionary:
	if _kinds.has(named):
		return _kinds[named]
	var loaded: VoxelModel = load(FOLDER + named + ".tres")
	var base := loaded.grid()
	var size := base.size
	var cut := clampi(loaded.cut_y, 0, size.y)
	var chunks: Array[AABB] = []
	var cap_chunks := 0
	var along_x := VoxelGrid.splits(size.x)
	var along_z := VoxelGrid.splits(size.z)
	# the lower storeys first, and never a chunk across the cut, so the roof is hidden by hiding chunks
	for level: Vector2i in _levels(cut, size.y):
		for j in along_z.size() - 1:
			for i in along_x.size() - 1:
				var low := Vector3(along_x[i], level.x, along_z[j])
				chunks.append(AABB(low, Vector3(along_x[i + 1], level.y, along_z[j + 1]) - low))
	# caps close the walls right below the cut
	chunks.sort_custom(func(a: AABB, b: AABB) -> bool: return int(a.end.y) == cut and int(b.end.y) != cut)
	for box in chunks:
		if int(box.end.y) == cut and cut < size.y:
			cap_chunks += 1
	var meshes: Array[Mesh] = []
	var caps: Array[Mesh] = []
	for i in chunks.size():
		var low := Vector3i(chunks[i].position)
		var high := Vector3i(chunks[i].end)
		meshes.append(_to_mesh(base.mesh(low, high, loaded.origin)))
		if i < cap_chunks:
			caps.append(_to_mesh(base.mesh(low, high, loaded.origin, true)))
	var out := {
		"model": loaded, "grid": base, "chunks": chunks, "cap_chunks": cap_chunks, "meshes": meshes, "caps": caps,
		"shapes": {}, "texture": base.texture(), "palette": loaded.palette_texture(), "count": base.solid_count(), "parts": [],
	}
	out["material"] = _make_material(out["texture"], out["palette"], loaded.origin)
	out["whole"] = _merge(meshes)
	out["panes"] = [_pane_mesh(loaded, {}, 0, cut), _pane_mesh(loaded, {}, cut)]
	for part in loaded.parts:
		var own := part.grid()
		var texture := own.texture()
		(out["parts"] as Array).append({"model": part, "grid": own, "mesh": _to_mesh(own.mesh_all(part.origin)),
			"material": _make_material(texture, out["palette"], part.origin), "panes": _pane_mesh(part, {})})
	_kinds[named] = out
	return out


static func _levels(cut: int, top: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for part: Vector2i in [Vector2i(0, cut), Vector2i(cut, top)]:
		var count := ceili((part.y - part.x) / 44.0)
		for i in count:
			@warning_ignore("integer_division")
			out.append(Vector2i(part.x + (part.y - part.x) * i / count, part.x + (part.y - part.x) * (i + 1) / count))
	return out


static func _to_mesh(arrays: Array) -> ArrayMesh:
	if arrays.is_empty():
		return null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Chunks put together, vertices and all.
static func _merge(meshes: Array[Mesh]) -> ArrayMesh:
	var out := []
	for mesh in meshes:
		if mesh == null:
			continue
		var arrays := mesh.surface_get_arrays(0)
		if out.is_empty():
			out = arrays
			continue
		var first: int = (out[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for i in Mesh.ARRAY_MAX:
			if arrays[i] == null:
				continue
			if i == Mesh.ARRAY_INDEX:
				var indices: PackedInt32Array = arrays[i]
				for k in indices.size():
					indices[k] += first
				arrays[i] = indices
			out[i] += arrays[i]
	return _to_mesh(out)


static func _make_material(texture: Texture2DArray, palette: Texture2D, origin: Vector3) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = _SHADER
	material.set_shader_parameter("cells", texture)
	material.set_shader_parameter("palette", palette)
	material.set_shader_parameter("origin", origin)
	return material


## Whole panes and nets that start between two layers, as one mesh of flat sheets.
static func _pane_mesh(of: VoxelModel, broken: Dictionary, from := 0, to := 100000) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var sizes := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in range(0, of.panes.size(), 8):
		if broken.has(i) or of.panes[i + 1] < from or of.panes[i + 1] >= to:
			continue
		var low := Vector3(of.panes[i], of.panes[i + 1], of.panes[i + 2])
		var high := Vector3(of.panes[i + 3], of.panes[i + 4], of.panes[i + 5]) + Vector3.ONE
		var thin := (high - low).min_axis_index()
		var u := Vector3.BACK if thin == Vector3.AXIS_X else Vector3.RIGHT
		var v := Vector3.BACK if thin == Vector3.AXIS_Y else Vector3.UP
		var extent := Vector2((high - low).dot(u), (high - low).dot(v))
		var corner := low
		corner[thin] += 0.5
		var normal := Vector3.ZERO
		normal[thin] = 1.0
		var first := points.size()
		for k: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			points.append((corner + u * k.x * extent.x + v * k.y * extent.y - of.origin) * VoxelModel.VOXEL)
			normals.append(normal)
			uvs.append(k * extent * VoxelModel.VOXEL)
			sizes.append(extent * VoxelModel.VOXEL)
			colors.append(Color(of.panes[i + 6], 0, 0))
		indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	if points.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = sizes
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	if _pane_material == null:
		_pane_material = ShaderMaterial.new()
		_pane_material.shader = _PANE_SHADER
	var mesh := _to_mesh(arrays)
	mesh.surface_set_material(0, _pane_material)
	return mesh


func _ready() -> void:
	var data := _load_kind(kind)
	model = data["model"]
	grid = data["grid"]
	_chunks = data["chunks"]
	_cap_chunks = data["cap_chunks"]
	_texture = data["texture"]
	_material = data["material"]
	_full_count = data["count"]
	_rng.seed = hash(kind) + get_index()
	var body: StaticBody3D
	if solid:
		body = StaticBody3D.new()
		add_child(body)
	for i in _chunks.size():
		var node := MeshInstance3D.new()
		node.mesh = data["meshes"][i]
		node.material_override = _material
		add_child(node)
		_nodes.append(node)
		if i < _cap_chunks:
			var cap := MeshInstance3D.new()
			cap.mesh = data["caps"][i]
			cap.material_override = _material
			cap.visible = false
			add_child(cap)
			_caps.append(cap)
		if solid:
			var shape := CollisionShape3D.new()
			var shared: Dictionary = data["shapes"]
			if not shared.has(i):
				var mesh: ArrayMesh = data["meshes"][i]
				shared[i] = _to_shape(VoxelGrid.triangles(mesh.surface_get_arrays(0))) if mesh else null
			shape.shape = shared[i]
			body.add_child(shape)
			_shapes.append(shape)
	_whole = MeshInstance3D.new()
	_whole.mesh = data["whole"]
	_whole.material_override = _material
	_whole.visibility_range_begin = FAR_OFF
	add_child(_whole)
	# all are as far away as the building, so that they change places at once
	for node in _nodes:
		node.custom_aabb = _whole.mesh.get_aabb()
	for mesh: Mesh in data["panes"]:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = SMALL_SEEN
		add_child(node)
		_pane_nodes.append(node)
	for part: Dictionary in data["parts"]:
		_add_part(part)
	_apply_roof()
	set_process(_sails != null)


static func _to_shape(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	if faces.is_empty():
		return null
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	return shape


func _add_part(part: Dictionary) -> void:
	var of: VoxelModel = part["model"]
	var hinge := Node3D.new()
	hinge.position = of.pivot
	hinge.set_meta("part", part)
	add_child(hinge)
	var node := MeshInstance3D.new()
	node.mesh = part["mesh"]
	node.material_override = part["material"]
	if not of.part_name.contains("sails"):
		node.visibility_range_end = SMALL_SEEN
	hinge.add_child(node)
	if part["panes"]:
		var panes := MeshInstance3D.new()
		panes.mesh = part["panes"]
		hinge.add_child(panes)
	if of.part_name.contains("sails"):
		_sails = hinge
		hinge.rotation.z = PI / 4
	else:
		_doors.append(hinge)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_job = null


# --- for the game ---

func door_count() -> int:
	return _doors.size()


## The hinge of a door in the world, or Vector3.INF once the door is gone.
func door_place(number: int) -> Vector3:
	return _doors[number].global_position if _doors[number] else Vector3.INF


## Swings a door inwards or shuts it.
func set_door_open(number: int, open: bool, seconds := 0.35) -> void:
	var door := _doors[number]
	if door == null:
		return
	var inwards := 1.0 if (door.get_meta("part")["model"] as VoxelModel).pivot.z < 0.0 else -1.0
	var angle := inwards * 1.75 if open else 0.0
	if seconds <= 0.0:
		door.rotation.y = angle
	else:
		create_tween().tween_property(door, "rotation:y", angle, seconds).set_trans(Tween.TRANS_SINE)


## Share of the building that still stands, 0 to 1.
func integrity() -> float:
	return clampf(grid.solid_count() / float(_full_count), 0.0, 1.0)


## Something is still being computed or falling.
func busy() -> bool:
	return _job != null or not _blasts.is_empty() or not _heaps.is_empty() or _needs_check or not _falling.is_empty() or not _late_shapes.is_empty()


func triangle_count() -> int:
	var count := 0
	for node: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if node != _whole and node.is_visible_in_tree() and node.mesh is ArrayMesh:
			@warning_ignore("integer_division")
			count += (node.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
	return count


## Draw calls of the walls and roof.
func chunk_count() -> int:
	return _nodes.filter(func(node: MeshInstance3D) -> bool: return node.mesh != null).size()


## First voxel on the way between two global points: {"position", "normal", "material"} or {} when free.
func raycast(from: Vector3, to: Vector3) -> Dictionary:
	var start := to_local(from) / VoxelModel.VOXEL + model.origin
	var end := to_local(to) / VoxelModel.VOXEL + model.origin
	var way := end - start
	# only the part inside the grid
	var enter := 0.0
	var leave := 1.0
	var side := way.abs().max_axis_index()
	for a in 3:
		if absf(way[a]) < 0.00001:
			if start[a] < 0.0 or start[a] >= grid.size[a]:
				return {}
			continue
		var t0 := -start[a] / way[a]
		var t1 := (grid.size[a] - start[a]) / way[a]
		if minf(t0, t1) > enter:
			enter = minf(t0, t1)
			side = a
		leave = minf(leave, maxf(t0, t1))
	if enter >= leave:
		return {}
	var at := start + way * (enter + 0.00001)
	var cell := Vector3i(at.floor())
	var step := Vector3i(way.sign())
	var next := Vector3.INF
	var each := Vector3.INF
	for a in 3:
		if step[a] != 0:
			each[a] = absf(1.0 / way[a])
			next[a] = enter + ((cell[a] + (1 if step[a] > 0 else 0)) - at[a]) / way[a]
	var t := enter
	while t <= leave and grid.contains(cell.x, cell.y, cell.z):
		var value := grid.value(cell.x, cell.y, cell.z) & 63
		if value:
			var normal := Vector3.ZERO
			normal[side] = -step[side]
			var point := (start + way * t - model.origin) * VoxelModel.VOXEL
			return {"position": to_global(point), "normal": (global_basis * normal).normalized(),
				"material": VoxelModel.GLASS if value == VoxelModel.PANE else model.materials[value]}
		side = next.min_axis_index()
		t = next[side]
		next[side] += each[side]
		cell[side] += step[side]
	return {}


func explode(point: Vector3, what: Vector2) -> void:
	damage(point, what.x, what.y)


## Hits the building at a global point. Radius in metres; compare power with VoxelDamage.STRENGTH.
func damage(point: Vector3, radius: float, power: float) -> void:
	var local := to_local(point)
	var cell := local / VoxelModel.VOXEL + model.origin
	if radius < 0.15:
		cell = _nearest_solid(cell)
	_blasts.append({"cell": cell, "radius": radius / VoxelModel.VOXEL, "power": power})
	_damage_parts(local, radius, power)
	if threaded:
		set_process(true)
	else:
		_finish_all()


## Shows everything that is still being computed; falling parts land at once.
func flush() -> void:
	_finish_all()
	while not _falling.is_empty():
		for part in _falling.duplicate():
			_land(part)
		_finish_all()
	for i in 400:
		if _debris == null or _debris.moving() == 0:
			break
		_debris.step(0.03, grid, model.origin)


# --- destruction ---

func _nearest_solid(cell: Vector3) -> Vector3:
	var best := cell
	var least := 4.0
	var base := Vector3i(cell.floor())
	for y in range(-1, 2):
		for z in range(-1, 2):
			for x in range(-1, 2):
				var at := base + Vector3i(x, y, z)
				if grid.value(at.x, at.y, at.z) & 63:
					var middle := Vector3(at) + Vector3.ONE * 0.5
					var far := middle.distance_squared_to(cell)
					if far < least:
						least = far
						best = middle
	return best


func _start_job() -> void:
	if _shared:
		_unshare()
	_job = VoxelDamage.new()
	_job.grid = grid.copy()
	_job.model = model
	_job.chunks = _chunks
	_job.cap_chunks = _cap_chunks
	_job.reach = model.reach
	_job.wear = _wear
	_job.with_shapes = solid
	if _blasts.is_empty() and _heaps.is_empty():
		_job.check = true
		_needs_check = false
	else:
		_job.blasts = _blasts
		_job.heaps = _heaps
		_blasts = []
		_heaps = []
	if threaded:
		_task = WorkerThreadPool.add_task(_job.run, false, "building damage")
	else:
		_job.run()


## The first damage: from now on this building has its own colours. Meshes stay shared until they change.
func _unshare() -> void:
	_shared = false
	grid = grid.copy()
	_texture = grid.texture()
	var palette: Texture2D = _material.get_shader_parameter("palette")
	_material = _make_material(_texture, palette, model.origin)
	for node: MeshInstance3D in _nodes + _caps:
		node.material_override = _material
	_apply_roof()


func _pending() -> bool:
	return _needs_check or not _blasts.is_empty() or not _heaps.is_empty()


func _finish_all() -> void:
	while _job != null or _pending():
		if _job == null:
			_start_job()
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		_show_result()
	while not _late_shapes.is_empty():
		_set_late_shape()


func _process(delta: float) -> void:
	if _sails:
		_sails.rotation.z = wrapf(_sails.rotation.z + sail_speed * TAU * delta, 0.0, TAU)
	if not _late_shapes.is_empty():
		_set_late_shape()
	if _job != null and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_show_result()
	if _job == null and _pending():
		_start_job()
	for part in _falling.duplicate():
		_fall(part, delta)
	if _debris and _debris.moving():
		_debris.step(minf(delta, 0.05), grid, model.origin)
	if not busy() and _sails == null and (_debris == null or _debris.moving() == 0):
		set_process(false)


func _set_late_shape() -> void:
	var i: int = _late_shapes.keys()[0]
	_shapes[i].shape = _to_shape(_late_shapes[i])
	_late_shapes.erase(i)


func _show_result() -> void:
	var start := Time.get_ticks_usec()
	var done := _job
	_job = null
	grid = done.grid
	last_worker_usec = done.microseconds
	for y: int in done.layers:
		_texture.update_layer(done.layers[y], y)
	for i: int in done.meshes:
		_nodes[i].mesh = _to_mesh(done.meshes[i])
		if solid:
			_late_shapes[i] = done.shapes[i]
	for i: int in done.caps:
		_caps[i].mesh = _to_mesh(done.caps[i])
	if not done.broken_panes.is_empty():
		for i in done.broken_panes:
			_broken[i] = true
			_shatter(i)
		_pane_nodes[0].mesh = _pane_mesh(model, _broken, 0, model.cut_y)
		_pane_nodes[1].mesh = _pane_mesh(model, _broken, model.cut_y)
	if done.weakened or done.check and done.removed > 0:
		_needs_check = true  # until nothing more comes down
	if not done.samples.is_empty():
		_throw_debris(done.samples)
	for piece in done.falling:
		_drop(piece)
	if _debris and done.weakened or not done.falling.is_empty():
		_debris.wake(grid, model.origin)
	last_apply_usec = Time.get_ticks_usec() - start
	if done.removed > 0 and not done.check:
		var most := 0
		for material in done.removed_by.size():
			if done.removed_by[material] > done.removed_by[most]:
				most = material
		hit.emit(_from_cell(done.samples[0]["from"]), most, done.removed)
	if not done.meshes.is_empty():
		changed.emit()


func _from_cell(cell: Vector3) -> Vector3:
	return to_global((cell - model.origin) * VoxelModel.VOXEL)


func _make_debris() -> VoxelDebris:
	if _debris == null:
		_debris = VoxelDebris.new()
		add_child(_debris)
	return _debris


func _throw_debris(samples: Array[Dictionary]) -> void:
	var debris := _make_debris()
	for sample in samples:
		var cell: Vector3 = sample["cell"]
		var from: Vector3 = sample["from"]
		var entry: int = sample["entry"]
		if entry == 0 or entry >= model.materials.size():
			continue
		var strength := minf(sqrt(float(sample["power"])) * 0.7, 2.6)
		# most of it bursts out of the wall, towards the open air
		var out := cell - Vector3(model.origin.x, cell.y, model.origin.z)
		var way := (cell - from).normalized() * 0.6 + out.normalized() * 0.7
		way += Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.1, 1.0), _rng.randf_range(-0.6, 0.6))
		debris.throw((cell - model.origin) * VoxelModel.VOXEL, way * strength * _rng.randf_range(0.4, 1.0),
			model.colors[entry], model.materials[entry])


func _shatter(i: int) -> void:
	var low := Vector3(model.panes[i], model.panes[i + 1], model.panes[i + 2])
	var high := Vector3(model.panes[i + 3], model.panes[i + 4], model.panes[i + 5]) + Vector3.ONE
	var net := model.panes[i + 6] == 1
	var debris := _make_debris()
	for shard in 7:
		var at := Vector3(_rng.randf_range(low.x, high.x), _rng.randf_range(low.y, high.y), _rng.randf_range(low.z, high.z))
		var out := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0, 1), _rng.randf_range(-1, 1))
		debris.throw((at - model.origin) * VoxelModel.VOXEL, out, Color("7d8f96"), VoxelModel.METAL if net else VoxelModel.GLASS)
	pane_broken.emit(_from_cell((low + high) * 0.5), net)


## A part without support becomes a node of its own and falls.
func _drop(piece: Dictionary) -> void:
	var own: VoxelGrid = piece["grid"]
	var node := MeshInstance3D.new()
	node.mesh = _to_mesh(piece["mesh"])
	node.material_override = _make_material(own.texture(), _material.get_shader_parameter("palette"), piece["origin"])
	add_child(node)
	var low: Vector3 = piece["low"]
	var high: Vector3 = piece["high"]
	node.position = ((low + high) * 0.5 + Vector3.ONE * 0.5 - model.origin) * VoxelModel.VOXEL
	node.visible = roof_visible or low.y < model.cut_y
	_make_debris()
	# it tips away from the middle of the building
	var out := node.position * Vector3(1, 0, 1)
	var axis := Vector3.UP.cross(out).normalized() if out.length() > 0.3 else Vector3(_rng.randf(), 0, _rng.randf()).normalized()
	_falling.append({"node": node, "speed": 0.0, "way": float(piece["drop"]) * VoxelModel.VOXEL, "axis": axis,
		"spin": _rng.randf_range(0.1, 0.35), "piece": piece})
	part_fell.emit(node.global_position, (piece["cells"] as PackedVector3Array).size())


func _fall(part: Dictionary, delta: float) -> void:
	var node: MeshInstance3D = part["node"]
	part["speed"] = float(part["speed"]) + 9.8 * delta
	var move := float(part["speed"]) * delta
	part["way"] = float(part["way"]) - move
	node.position.y -= move
	node.rotate(part["axis"], float(part["spin"]) * float(part["speed"]) * 0.12 * delta)
	if float(part["way"]) <= 0.0:
		_land(part)


func _land(part: Dictionary) -> void:
	_falling.erase(part)
	var piece: Dictionary = part["piece"]
	var node: MeshInstance3D = part["node"]
	var cells: PackedVector3Array = piece["cells"]
	var values: PackedByteArray = piece["values"]
	var drop: float = piece["drop"]
	node.queue_free()
	_heaps.append({"cells": cells, "values": values, "drop": drop})
	var debris := _make_debris()
	var pieces := mini(60, floori(cells.size() / 8.0))
	for i in pieces:
		var pick := _rng.randi_range(0, cells.size() - 1)
		var entry := values[pick] & 63
		if entry == 0:
			continue
		var at := (cells[pick] - Vector3(0, drop - 3.0, 0) - model.origin) * VoxelModel.VOXEL
		var out := at * Vector3(1, 0, 1)
		var speed := out.normalized() * _rng.randf_range(0.2, 2.2) + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.5, 2.5), _rng.randf_range(-1, 1))
		debris.throw(at, speed, model.colors[entry], model.materials[entry])
	part_landed.emit(node.global_position, cells.size())
	set_process(true)


## Doors and sails break as a whole.
func _damage_parts(local: Vector3, radius: float, power: float) -> void:
	if power < 3.0:
		return
	for hinge: Node3D in _doors + [_sails]:
		if hinge == null:
			continue
		var mesh := hinge.get_child(0) as MeshInstance3D
		var inside := (hinge.transform * mesh.transform).affine_inverse() * local
		var box := mesh.get_aabb()
		if inside.clamp(box.position, box.end).distance_to(inside) > radius * 0.8:
			continue
		_break_part(hinge)


func _break_part(hinge: Node3D) -> void:
	var part: Dictionary = hinge.get_meta("part")
	var own: VoxelGrid = part["grid"]
	var of: VoxelModel = part["model"]
	var debris := _make_debris()
	var solid_cells := PackedInt32Array()
	for i in own.cells.size():
		if own.cells[i] & 63 not in [0, VoxelModel.PANE]:
			solid_cells.append(i)
	for k in mini(26, solid_cells.size()):
		var i := solid_cells[_rng.randi_range(0, solid_cells.size() - 1)]
		@warning_ignore("integer_division")
		var rest := i / own.size.x
		@warning_ignore("integer_division")
		var at := Vector3(i % own.size.x, rest / own.size.z, rest % own.size.z) + Vector3.ONE * 0.5
		var entry := own.cells[i] & 63
		debris.throw(hinge.transform * ((at - of.origin) * VoxelModel.VOXEL),
			Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(0, 2), _rng.randf_range(-1.5, 1.5)), of.colors[entry], of.materials[entry])
	if hinge == _sails:
		_sails = null
	else:
		_doors[_doors.find(hinge)] = null
	door_broken.emit(hinge.global_position)
	hinge.queue_free()


func _apply_roof() -> void:
	if _nodes.is_empty():
		return
	var cut := model.cut_y
	var hides := cut < grid.size.y
	for i in _nodes.size():
		_nodes[i].visible = roof_visible or not hides or int(_chunks[i].position.y) < cut
	_whole.visible = _shared and roof_visible
	for node in _nodes:
		node.visibility_range_end = FAR_OFF if _whole.visible else 0.0
	if _pane_nodes.size() > 1:
		_pane_nodes[1].visible = roof_visible
	if _sails:
		_sails.visible = roof_visible
	for cap in _caps:
		cap.visible = not roof_visible and hides
	if _shared and not roof_visible and hides:
		# the hidden layers must not shade the wall tops, and other houses keep their roofs
		_material = _make_material(_texture, _material.get_shader_parameter("palette"), model.origin)
		for node: MeshInstance3D in _nodes + _caps:
			node.material_override = _material
	if not roof_visible or not _shared:
		_material.set_shader_parameter("cut", float(cut) if not roof_visible else 100000.0)
	elif hides:
		_material = _kinds[kind]["material"]
		for node: MeshInstance3D in _nodes + _caps:
			node.material_override = _material
