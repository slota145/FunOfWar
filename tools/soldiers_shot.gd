extends SceneTree
## Pictures of soldiers in the poses of SoldierRig, for checking clothes in motion and faces up close.
## Run (software Vulkan: export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json):
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1600x900 -s res://tools/soldiers_shot.gd -- <file.png> <shot> <body> [body ...]
## shot: "sheet" (arms apart, from the front and the back, like the references), "faces" (up close, from the front and a corner),
## "game" (from above, like the camera in the game), or "walk", "shoot" and "dig": six moments of every body, a row each.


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
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_color = Color("fff0d8")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 200.0
	root.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 200.0
	camera.position.z = 100.0
	root.add_child(camera)

	var shot := args[1]
	var names := args.slice(2)
	var count := names.size()
	var cell := Vector2(1.35, 1.95)
	var grid := Vector2i(count, 2)
	match shot:
		"faces":
			cell = Vector2(0.70, 0.66)
		"game":
			cell = Vector2(1.3, 1.9)
			grid = Vector2i(ceili(count / 2.0), 2)
		"walk", "shoot", "dig":
			cell = Vector2(1.7, 1.95)
			grid = Vector2i(6, count)
	var screen := Vector2(root.size)
	camera.size = maxf(cell.y * grid.y, cell.x * grid.x * screen.y / screen.x)
	for row in grid.y:
		for column in grid.x:
			var index := column
			if shot == "game":
				index = row * grid.x + column
			elif shot in ["walk", "shoot", "dig"]:
				index = row
			if index >= count:
				continue
			var rig := SoldierRig.new(names[index])
			var holder := Node3D.new()
			root.add_child(holder)
			holder.add_child(rig)
			holder.position = Vector3((column - (grid.x - 1) * 0.5) * cell.x, ((grid.y - 1) * 0.5 - row) * cell.y, 0)
			if shot == "faces" and row == 1:
				holder.position.z = 6.0  # in front of the paper that hides the bodies of the upper row
			var turn := PI
			match shot:
				"sheet":
					_spread(rig)
					rig.position.y = -0.9
					turn = 0.0 if row == 1 else PI
				"faces":
					_spread(rig)
					rig.position.y = -1.5
					turn = PI + 0.7 if row == 1 else PI
				"game":
					rig.pose_stand(0.9)
					rig.position.y = -0.8
					holder.basis = Basis(Vector3.RIGHT, 0.95)
					turn = PI + 0.6
				_:
					var length: float = {"walk": SoldierRig.WALK_TIME, "shoot": SoldierRig.SHOOT_TIME, "dig": SoldierRig.DIG_TIME}[shot]
					rig.call("pose_" + shot, length * column / 6.0)
					rig.position.y = -0.85
					# from the front, from behind and from the side
					turn = [PI + 0.6, 0.6, PI / 2, PI - 0.6, -0.6, -PI / 2][column]
			rig.rotation.y = turn
	if shot == "faces":
		var paper := MeshInstance3D.new()
		var plane := QuadMesh.new()
		plane.size = Vector2(cell.x * count * 2.0, cell.y * 4.0)
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.albedo_color = environment.background_color
		plane.material = look
		paper.mesh = plane
		paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		paper.position = Vector3(0, -cell.y * 2.0, 3.0)
		root.add_child(paper)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0])
	quit()


## Arms apart and no tools, so that nothing is hidden.
func _spread(rig: SoldierRig) -> void:
	rig.pose_stand(0.0)
	rig.rifle.hide()
	rig.skeleton.reset_bone_poses()
	for side: String in ["l", "r"]:
		var angle := -0.65 if side == "l" else 0.65
		rig.skeleton.set_bone_pose_rotation(rig.skeleton.find_bone("arm_" + side), Quaternion(Vector3.BACK, angle))
