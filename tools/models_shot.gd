extends SceneTree
## A picture of the weapons and supplies laid out like docs/references/weapons.jpg, with a soldier for scale.
## Run: xvfb-run godot --path . --resolution 1600x900 -s res://tools/models_shot.gd -- <file.png>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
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
	sun.rotation_degrees = Vector3(-46, 28, 0)
	sun.light_color = Color("fff0d8")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 20.0
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	var look := StandardMaterial3D.new()
	look.albedo_color = Color("c9c4b4")
	plane.material = look
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	# name, where, size on the picture, turn in degrees (weapons point right)
	for item: Array in [["submachine_gun", Vector3(-2.35, 2.25, 0), 1.5, -90], ["rifle", Vector3(-2.35, 1.6, 0), 1.5, -90],
			["machine_gun", Vector3(-2.35, 0.95, 0), 1.5, -90], ["shovel", Vector3(-2.35, 0.25, 0), 1.2, -90],
			["gun_carriage", Vector3(0.75, 0, -0.4), 1.0, -62], ["gun_barrel", Vector3(0.75, 0.88, -0.4), 1.0, -62],
			["ammo_crate", Vector3(-0.75, 0, 1.0), 1.0, 24], ["shell", Vector3(0.15, 0.06, 1.35), 1.0, -80],
			["shell_case", Vector3(0.75, 0.06, 1.5), 1.0, -115]]:
		var model: Node3D = load("res://scripts/art/soldier_rig.gd").load_model(item[0], root)
		model.position = item[1]
		model.scale = Vector3.ONE * float(item[2])
		model.rotation_degrees.y = item[3]
	var soldier: Node3D = load("res://scripts/art/soldier_rig.gd").new()
	root.add_child(soldier)
	soldier.position = Vector3(2.75, 0, 0.3)
	soldier.rotation.y = PI + 0.4
	soldier.pose_stand(0.0)
	var camera := Camera3D.new()
	camera.fov = 26.0
	root.add_child(camera)
	camera.look_at_from_position(Vector3(-0.05, 2.9, 8.6), Vector3(-0.05, 1.22, 0))
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
