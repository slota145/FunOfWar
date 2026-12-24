extends SceneTree
## Picture for the author: low-poly soldiers (left) next to voxel ones (right), close and from the game's
## top-down camera. Run: xvfb-run godot --path . -s res://tools/compare_soldiers.gd -- <output folder>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.msaa_3d = Viewport.MSAA_4X
	var world := Node3D.new()
	root.add_child(world)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("d9b98c")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("a9b3c9")
	environment.ambient_light_energy = 0.6
	var env := WorldEnvironment.new()
	env.environment = environment
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_color = Color("ffe2b5")
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = load("res://scripts/art/voxel_ground.gd").build(Rect2(-7, -7, 14, 14), -0.6,
		func(x: float, z: float) -> float: return 0.2 if absf(x) > 4.0 or z > 2.4 else 0.0,
		func(x: float, z: float, _y: float, top: bool) -> Color:
			return (Color("7c8a45") if top else Color("7a5a3a")).lightened(float(hash(Vector2(x, z)) % 10) * 0.008))
	world.add_child(ground)
	for i in 6:
		var soldier: Node3D = load("res://scripts/art/%s.gd" % ("soldier_model" if i < 3 else "voxel_soldier_model")).new()
		world.add_child(soldier)
		soldier.position.x = [-2.9, -1.9, -0.9, 0.9, 1.9, 2.9][i]
		soldier.rotation.y = PI + [-0.35, 0.0, 0.35][i % 3]
		match i % 3:
			0:
				soldier.stride(1.0, 0.6)
			1:
				soldier.reach(0.15)
			2:
				_rifle(soldier)
	var camera := Camera3D.new()
	camera.fov = 32.0
	world.add_child(camera)
	camera.look_at_from_position(Vector3(0, 2.1, 7.0), Vector3(0, 0.85, 0))
	await _shot(out, "soldiers_close")
	camera.look_at_from_position(Vector3(0, 7.5, 6), Vector3.ZERO)
	await _shot(out, "soldiers_top")
	quit()


func _rifle(soldier: Node3D) -> void:
	soldier.arm_r.rotation = Vector3(1.0, 0, -0.35)
	soldier.arm_l.rotation = Vector3(1.35, 0, 0.45)
	var rifle := LowPoly.new()
	rifle.box(Vector3(0, 0, 0.12), Vector3(0.06, 0.1, 0.6), Color("7a5230"))
	rifle.box(Vector3(0, 0.03, -0.45), Vector3(0.035, 0.035, 0.7), Color("33362b"))
	rifle.attach(soldier.body, Vector3(0.1, 0.34, -0.45))


func _shot(out: String, name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("saved %s" % name)
