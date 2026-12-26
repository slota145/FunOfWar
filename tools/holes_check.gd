extends SceneTree
## Looks at every model from all sides, also from below, for walls that are missing: wherever one sees the inside of a face,
## the model has a hole. Such places are painted red; prints the worst models and saves their pictures.
## Run: xvfb-run godot --path . -s res://tools/holes_check.gd -- <folder> [names]

const SIDE := 200
const VIEWS := 18
const LOOK := "shader_type spatial; render_mode unshaded, cull_disabled;
void fragment() { ALBEDO = FRONT_FACING ? vec3(0.0, 0.25 + 0.5 * abs(NORMAL.y), 0.35 + 0.4 * abs(NORMAL.x)) : vec3(1.0, 0.0, 0.0); }"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = LOOK
	var stage := Node3D.new()
	root.add_child(stage)
	var windows: Array[SubViewport] = []
	var eyes: Array[Camera3D] = []
	for i in VIEWS:
		var window := SubViewport.new()
		window.size = Vector2i(SIDE, SIDE)
		window.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		window.world_3d = root.world_3d
		root.add_child(window)
		var eye := Camera3D.new()
		eye.projection = Camera3D.PROJECTION_ORTHOGONAL
		window.add_child(eye)
		windows.append(window)
		eyes.append(eye)
	var found: Array[Dictionary] = []
	for file in DirAccess.get_files_at("res://assets/models"):
		var named := file.trim_suffix(".glb")
		if not file.ends_with(".glb") or args.size() > 1 and not named in args.slice(1):
			continue
		var model: Node3D = (load("res://assets/models/" + file) as PackedScene).instantiate()
		stage.add_child(model)
		var box := AABB()
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = look
			var own := mesh.global_transform * mesh.get_aabb()
			box = own if box.size == Vector3.ZERO else box.merge(own)
		var reach := box.size.length()
		for i in VIEWS:
			var down: float = [0.35, -0.1, -0.7][i / 6]
			var angle := TAU * ((i % 6) + 0.27) / 6.0
			var way := Vector3(cos(angle) * cos(down), sin(down), sin(angle) * cos(down))
			eyes[i].size = reach
			eyes[i].far = reach * 4.0
			eyes[i].look_at_from_position(box.get_center() + way * reach * 1.5, box.get_center())
		for i in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		var sheet := Image.create(SIDE * 6, SIDE * 3, false, Image.FORMAT_RGB8)
		var worst := 0.0
		for i in VIEWS:
			var image := windows[i].get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(image, Rect2i(0, 0, SIDE, SIDE), Vector2i(i % 6, i / 6) * SIDE)
			var data := image.get_data()
			var red := 0
			for k in range(0, data.size(), 3):
				if data[k] > 240 and data[k + 1] < 20 and data[k + 2] < 20:
					red += 1
			worst = maxf(worst, float(red) / (SIDE * SIDE) * 100.0)
		found.append({"name": named, "red": worst})
		if worst > 0.02:
			sheet.save_png(args[0].path_join(named + ".png"))
		model.free()
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["red"] > b["red"])
	for one in found:
		if one["red"] > 0.02:
			print("%-28s %.2f%%" % [one["name"], one["red"]])
	print("%d models, %d with holes" % [found.size(), found.filter(func(f: Dictionary) -> bool: return f["red"] > 0.02).size()])
	quit()
