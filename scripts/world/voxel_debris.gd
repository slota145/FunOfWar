class_name VoxelDebris
extends MultiMeshInstance3D
## Loose cubes, bricks and planks of one building. They fly, bounce and then stay as rubble; when the pool
## is full the oldest ones are used again. One draw call.

const LIMIT := 320
const GRAVITY := 11.0

static var _cube: Mesh

## Positions in the space of the building.
var _at := PackedVector3Array()
var _speed := PackedVector3Array()
var _turn := PackedVector3Array()
var _spin := PackedVector3Array()
var _scale := PackedVector3Array()
var _moving := PackedInt32Array()
var _next := 0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	if _cube == null:
		var shape := LowPoly.new()
		shape.box(Vector3.ZERO, Vector3.ONE, Color.WHITE)
		_cube = shape.commit()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _cube
	multimesh.instance_count = LIMIT
	multimesh.visible_instance_count = 0
	# the pieces never go far: a fixed box saves measuring it every frame
	custom_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 30, 40))
	for list: PackedVector3Array in [_at, _speed, _turn, _spin, _scale]:
		list.resize(LIMIT)


func moving() -> int:
	return _moving.size()


func count() -> int:
	return multimesh.visible_instance_count


## One piece of [param material] (see VoxelModel); wood sometimes becomes a plank.
func throw(at: Vector3, speed: Vector3, color: Color, material: int) -> void:
	var i := _next
	_next = (_next + 1) % LIMIT
	multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, i + 1)
	var shape := Vector3.ONE * _rng.randf_range(0.07, 0.13)
	match material:
		VoxelModel.WOOD:
			if _rng.randf() < 0.45:
				shape = Vector3(0.1, 0.07, _rng.randf_range(0.5, 1.3))
		VoxelModel.BRICK:
			shape = Vector3(0.12, 0.09, 0.2)
		VoxelModel.TILE:
			shape = Vector3(0.18, 0.05, 0.22)
		VoxelModel.STONE, VoxelModel.CONCRETE:
			shape = Vector3(0.17, 0.13, 0.2) * _rng.randf_range(0.7, 1.2)
		VoxelModel.GLASS:
			shape = Vector3(0.09, 0.015, 0.07)
	_at[i] = at
	_speed[i] = speed
	_turn[i] = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
	_spin[i] = Vector3(_rng.randf_range(-9, 9), _rng.randf_range(-5, 5), _rng.randf_range(-9, 9))
	_scale[i] = shape
	multimesh.set_instance_color(i, color.lightened(_rng.randf_range(0.0, 0.12)).darkened(_rng.randf_range(0.0, 0.16)))
	if not _moving.has(i):
		_moving.append(i)
	_place(i)


func _place(i: int) -> void:
	multimesh.set_instance_transform(i, Transform3D(Basis.from_euler(_turn[i]) * Basis.from_scale(_scale[i]), _at[i]))


## Moves everything that flies. [param grid] stops the pieces on floors and walls.
func step(delta: float, grid: VoxelGrid, origin: Vector3) -> void:
	var still := PackedInt32Array()
	for i in _moving:
		var speed := _speed[i]
		speed.y -= GRAVITY * delta
		var at := _at[i] + speed * delta
		var cell := Vector3i((at / VoxelModel.VOXEL + origin).floor())
		var hit := at.y < 0.05 or (speed.y < 0.0 and grid.value(cell.x, cell.y, cell.z) & 63 not in [0, VoxelModel.PANE])
		if hit:
			var ground := 0.0
			if at.y >= 0.05:
				ground = (cell.y + 1) * VoxelModel.VOXEL
				if ground > _at[i].y + VoxelModel.VOXEL * 1.5:
					ground = _at[i].y  # against a wall
			at.y = maxf(ground, 0.0) + _scale[i].y * 0.5
			if speed.y > -1.6:
				# rest: nearly flat, long planks lean on something
				var lean := 0.42 if _scale[i].z > 0.4 else 0.2
				_turn[i] = Vector3(_rng.randf_range(-lean, lean), _turn[i].y, _rng.randf_range(-0.25, 0.25))
				if _scale[i].z > 0.4:
					at.y += absf(sin(_turn[i].x)) * _scale[i].z * 0.42
				_speed[i] = Vector3.ZERO
				_at[i] = at
				_place(i)
				continue
			speed = Vector3(speed.x * 0.55, -speed.y * 0.32, speed.z * 0.55)
			_spin[i] *= 0.5
		_speed[i] = speed
		_at[i] = at
		_turn[i] += _spin[i] * delta
		_place(i)
		still.append(i)
	_moving = still


## Resting pieces whose floor is gone fall again.
func wake(grid: VoxelGrid, origin: Vector3) -> void:
	for i in multimesh.visible_instance_count:
		if _speed[i] == Vector3.ZERO and _at[i].y > 0.35 and not _moving.has(i):
			var cell := Vector3i((_at[i] / VoxelModel.VOXEL + origin).floor())
			var held := false
			for down in 4:
				held = held or grid.value(cell.x, cell.y - down, cell.z) & 63 not in [0, VoxelModel.PANE]
			if not held:
				_speed[i] = Vector3(0, -0.1, 0)
				_moving.append(i)
