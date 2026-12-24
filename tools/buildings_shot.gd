extends SceneTree
## Pictures of the voxel buildings, for checking them against docs/references, and their measurements.
## Run (software Vulkan: export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json):
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1600x900 -s res://tools/buildings_shot.gd -- <folder> <shot> [name ...]
## Shots: views <name> (front, side, back, roof off), stages <name> (intact and three stages of destruction),
## corner <name> [name ...] (each from a corner), inside <name> (roof off, seen from above), eyes <name>.

const GRAY := Color("cfcfcc")

var _camera := Camera3D.new()
var _stage := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0]
	DirAccess.make_dir_recursive_absolute(folder)
	_light()
	var names := args.slice(2)
	match args[1]:
		"views":
			await _views(names[0], folder)
		"stages":
			await _stages(names[0], folder)
		"corner":
			for one in names:
				_clear()
				_add(one, Vector3.ZERO)
				await _shoot_corner(folder.path_join(one + "_corner.png"), Vector3(-0.72, 0.62, -1.0))
		"behind":
			for one in names:
				_clear()
				_add(one, Vector3.ZERO)
				await _shoot_corner(folder.path_join(one + "_behind.png"), Vector3(0.8, 0.62, 1.0))
		"inside":
			for one in names:
				_clear()
				_add(one, Vector3.ZERO).roof_visible = false
				await _shoot_corner(folder.path_join(one + "_inside.png"), Vector3(0, 1.9, -1.0))
		"eyes":
			_clear()
			_add(names[0], Vector3.ZERO)
			_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
			_camera.fov = 65.0
			_camera.look_at_from_position(Vector3(4.6, 1.9, -6.5), Vector3(-0.6, 2.2, 0))
			await _save(folder.path_join(names[0] + "_eyes.png"))
	quit()


func _light() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = GRAY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c3cad8")
	environment.ambient_light_energy = 0.5
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0d8")
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 130.0
	sun.rotation_degrees = Vector3(-48, 148, 0)
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	var gray := StandardMaterial3D.new()
	gray.albedo_color = GRAY
	gray.roughness = 1.0
	plane.material = gray
	ground.mesh = plane
	root.add_child(ground)
	_camera.far = 200.0
	root.add_child(_camera)
	root.add_child(_stage)


func _clear() -> void:
	for child in _stage.get_children():
		_stage.remove_child(child)
		child.free()


func _add(kind: String, at: Vector3, turn := 0.0) -> VoxelBuilding:
	var building := VoxelBuilding.create(kind)
	building.threaded = false
	building.solid = false
	_stage.add_child(building)
	building.position = at
	building.rotation.y = turn
	print("%s: %d triangles, %d chunks" % [kind, building.triangle_count(), building.chunk_count()])
	return building


func _save(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


## Looks at everything on the stage from a direction, orthogonal, and fills the picture.
func _shoot_corner(path: String, from: Vector3, zoom := 1.0) -> void:
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var box := AABB()
	for node: MeshInstance3D in _stage.find_children("*", "MeshInstance3D", true, false):
		if node.is_visible_in_tree() and node.mesh:
			var local := node.global_transform * node.get_aabb()
			box = local if box.size == Vector3.ZERO else box.merge(local)
	var middle := box.get_center()
	_camera.look_at_from_position(middle + from.normalized() * 60.0, middle)
	var seen := Rect2(Vector2.ZERO, Vector2.ZERO)
	for i in 8:
		var p := _camera.global_transform.affine_inverse() * box.get_endpoint(i)
		seen = seen.expand(Vector2(p.x, p.y))
	var screen := Vector2(root.size)
	_camera.size = maxf(seen.size.y, seen.size.x * screen.y / screen.x) * 1.04 / zoom
	await _save(path)


func _views(kind: String, folder: String) -> void:
	for view: Array in [["front", Vector3(0, 0.12, -1)], ["side", Vector3(-1, 0.12, 0)], ["back", Vector3(0, 0.12, 1)]]:
		_clear()
		_add(kind, Vector3.ZERO)
		await _shoot_corner(folder.path_join("%s_%s.png" % [kind, view[0]]), view[1])


func _stages(kind: String, folder: String) -> void:
	_clear()
	var turn := -0.62
	for stage in 4:
		var building := _add(kind, Vector3(16.5 - stage * 11.0, 0, 0), turn)
		_ruin(building, stage)
		print("stage %d: %d triangles, %.0f%% stands" % [stage + 1, building.triangle_count(), building.integrity() * 100.0])
	await _shoot_corner(folder.path_join(kind + "_stages.png"), Vector3(0, 0.62, -1.0), 0.95)
	for stage in 4:
		_clear()
		_ruin(_add(kind, Vector3.ZERO, turn), stage)
		await _shoot_corner(folder.path_join("%s_stage_%d.png" % [kind, stage + 1]), Vector3(0, 0.62, -1.0))


## Stage 1 is intact; 2 has holes in the roof and bullet marks, 3 lost a corner, 4 is a ruin.
func _ruin(house: VoxelBuilding, stage: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var at := func(x: float, y: float, z: float) -> Vector3: return house.to_global(Vector3(x, y, z))
	if stage >= 1:
		for i in 26:
			var target: Vector3 = at.call(rng.randf_range(-4, 4), rng.randf_range(0.8, 2.9), 0.0)
			var hit := house.raycast(at.call(rng.randf_range(-6, 6), 1.5, -12), target)
			if not hit.is_empty():
				house.explode(hit["position"], VoxelBuilding.BULLET)
		house.explode(at.call(1.9, 4.6, -1.4), VoxelBuilding.SHELL)
		house.explode(at.call(-3.1, 3.7, -2.4), VoxelBuilding.GRENADE)
	if stage >= 2:
		house.explode(at.call(2.2, 3.6, -2.3), VoxelBuilding.BOMB * Vector2(0.75, 0.9))
		house.explode(at.call(-0.6, 5.2, -1.2), VoxelBuilding.HEAVY_SHELL)
		house.explode(at.call(0.2, 5.9, 0.2), VoxelBuilding.HEAVY_SHELL)
		house.explode(at.call(4.2, 1.8, -1.0), VoxelBuilding.SHELL)
	if stage >= 3:
		house.explode(at.call(1.5, 4.6, 0.6), VoxelBuilding.BOMB)
		house.explode(at.call(-1.0, 2.2, -2.7), VoxelBuilding.BOMB * Vector2(0.75, 1.0))
		house.explode(at.call(2.8, 3.4, 2.4), VoxelBuilding.BOMB * Vector2(0.9, 1.0))
		house.explode(at.call(-3.6, 4.4, -0.4), VoxelBuilding.BOMB)
	house.flush()
