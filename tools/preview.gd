extends SceneTree
## Pictures of any models from assets/models, for checking them against docs/references.
## Run (software Vulkan: export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json):
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1600x900 -s res://tools/preview.gd -- <file.png> <views|row> <model> [model ...]
## views: one model from the front, side, back and top; row: all of them side by side, seen from a corner.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	root.msaa_3d = Viewport.MSAA_4X
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("d8d4c8")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c3cad8")
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	root.add_child(world)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 200.0
	root.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0d8")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 200.0
	root.add_child(sun)
	var screen := Vector2(root.size)
	var views := args[1] == "views"
	var names := args.slice(2)
	var side := Basis(Vector3.UP, PI / 2)
	var turns: Array[Basis] = [Basis(Vector3.UP, PI), side, Basis.IDENTITY, Basis(Vector3.RIGHT, PI / 2) * side]
	var holders: Array[Node3D] = []
	var width := 0.0
	var height := 0.0
	var tilt := Basis.IDENTITY if views else Basis(Vector3.RIGHT, 0.5)
	for i in (4 if views else names.size()):
		var holder := Node3D.new()
		root.add_child(holder)
		var model: Node3D = load("res://scripts/art/soldier_rig.gd").load_model(names[0 if views else i], holder)
		model.basis = turns[i] if views else tilt * Basis(Vector3.UP, PI + 0.6)
		var box := AABB()
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
			var local: AABB = Transform3D(model.basis, Vector3.ZERO) * mesh.get_aabb()
			box = local if box.size == Vector3.ZERO else box.merge(local)
		model.position = -box.get_center()
		holder.set_meta("size", box.size)
		holders.append(holder)
		width += box.size.x
		height = maxf(height, box.size.y)
	if views:
		var cell := Vector2.ZERO
		for holder in holders:
			var size: Vector3 = holder.get_meta("size")
			cell = cell.max(Vector2(size.x, size.y))
		cell *= 1.08
		for i in 4:
			holders[i].position = Vector3((i % 2 - 0.5) * cell.x, (0.5 - floorf(i / 2.0)) * cell.y, 0)
		camera.size = maxf(cell.y * 2.0, cell.x * 2.0 * screen.y / screen.x)
		sun.rotation_degrees = Vector3(-35, 30, 0)
	else:
		var gap := width * 0.06 / names.size()
		var x := -(width + gap * (names.size() - 1)) * 0.5
		for holder in holders:
			var size: Vector3 = holder.get_meta("size")
			holder.position.x = x + size.x * 0.5
			x += size.x + gap
		camera.size = maxf(height, (width + gap * names.size()) * screen.y / screen.x) * 1.06
		sun.rotation_degrees = Vector3(-35, 30, 0)
	camera.position.z = 100.0
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0])
	quit()
