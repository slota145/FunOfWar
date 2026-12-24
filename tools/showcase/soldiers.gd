extends SceneTree
## Films the soldier in both styles (low poly on the left, voxels on the right). Run: tools/showcase/film.sh
## Arguments after "--": <output folder> <still|front|top> [first frame] [step].
## Films are saved as numbered frames, 25 a second; first and step split the work between processes.

const FPS := 25
const SECONDS := 6.8
const POSES := ["pose_walk", "pose_shoot", "pose_dig"]

var _rigs: Array[Node3D] = []
var _camera := Camera3D.new()
var _bits: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	root.msaa_3d = Viewport.MSAA_4X
	_build_stage()
	var rig_script: GDScript = load("res://scripts/art/soldier_rig.gd")
	if args[1] == "still":
		await _stills(out, rig_script)
		quit()
		return
	for style in 2:
		for i in 3:
			_rigs.append(_stand(rig_script, style, [-4.0, -2.75, -1.4, 1.0, 2.25, 3.6][style * 3 + i], PI + 0.45))
	# a long lens, so that both groups are seen from the same angle
	_camera.fov = 12.0
	var from := Vector3(0, 15.0, 13.5) if args[1] == "top" else Vector3(0, 4.0, 20.0)
	_camera.look_at_from_position(from + Vector3(0.1, 0, 0), Vector3(0.1, 0.85, 0))
	var step := int(args[3]) if args.size() > 3 else 1
	for frame in range(int(args[2]) if args.size() > 2 else 0, roundi(SECONDS * FPS), step):
		var t := float(frame) / FPS
		for i in _rigs.size():
			_rigs[i].call(POSES[i % 3], t)
		_draw_bits(t)
		await _save(out.path_join("%04d.png" % frame))
	quit()


func _stand(rig_script: GDScript, style: int, x: float, turn: float) -> Node3D:
	var rig: Node3D = rig_script.new(style)
	root.add_child(rig)
	rig.position = Vector3(x, 0, 0)
	rig.rotation.y = turn
	return rig


## Portraits like the reference sheets: front, side and back of one style in one picture.
func _stills(out: String, rig_script: GDScript) -> void:
	for style in 2:
		var row: Array[Node3D] = []
		for i in 3:
			var rig := _stand(rig_script, style, (i - 1) * 1.25, [PI + 0.25, PI / 2 + 0.2, -0.3][i])
			rig.pose_stand(0.0)
			row.append(rig)
		_camera.fov = 28.0
		_camera.look_at_from_position(Vector3(0, 1.35, 4.7), Vector3(0, 0.88, 0))
		await _save(out.path_join("portrait_%s.png" % ["low", "voxel"][style]))
		_camera.look_at_from_position(Vector3(-1.05, 1.62, 2.1), Vector3(-1.2, 1.33, 0))
		await _save(out.path_join("face_%s.png" % ["low", "voxel"][style]))
		for rig in row:
			rig.free()


func _build_stage() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("cdbf9f")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b9c2d6")
	environment.ambient_light_energy = 0.6
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44, 32, 0)
	sun.light_color = Color("fff0d8")
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 30.0
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = load("res://scripts/art/voxel_ground.gd").build(Rect2(-8, -9, 16, 16), -0.4,
		func(_x: float, _z: float) -> float: return 0.0,
		func(x: float, z: float, _y: float, _top: bool) -> Color:
			return Color("87904f").lightened(float(hash(Vector2(snappedf(x, 0.01), snappedf(z, 0.01))) % 10) * 0.008))
	root.add_child(ground)
	_camera.fov = 30.0
	root.add_child(_camera)


## Muzzle flashes, spent cases and thrown soil: computed from time, so any frame can be drawn alone.
func _draw_bits(t: float) -> void:
	if _bits:
		_bits.free()
	_bits = Node3D.new()
	root.add_child(_bits)
	for i in _rigs.size():
		var rig := _rigs[i]
		var kind: String = POSES[i % 3]
		if kind == "pose_shoot":
			var since := fmod(t, rig.SHOOT_TIME) - float(rig.SHOT_AT)
			var gun: Node3D = rig.rifle
			if since >= 0.0 and since < 0.07:
				for turn in 3:
					_bit(gun.to_global(Vector3(0, 0.032, -0.74)), 0.17 - turn * 0.04, Color("ffd56a"), turn * 0.5, true)
			if since >= 0.0 and since < 0.8:
				for n in 5:
					_bit(gun.to_global(Vector3(0, 0.05 + since * 0.25 + n * 0.02, -0.75 - n * 0.09 * (1.0 + since))),
						0.08 * (1.0 - since / 0.8), Color("e8e2d2"), n)
			var flying := since - 0.82
			if flying > 0.0 and flying < 1.5:
				var push: Vector3 = rig.global_basis * Vector3(1.1, 1.3, 0.35)
				var from: Vector3 = rig.to_global(Vector3(0.22, 1.24, -0.26))
				var fall := minf(flying, 0.68)
				_bit(from + push * fall + Vector3.DOWN * 4.9 * fall * fall, 0.045, Color("d9a944"), fall * 14.0)
		elif kind == "pose_dig":
			var p: float = fmod(t, rig.DIG_TIME) / rig.DIG_TIME
			if p > 0.24 and p < 0.62:
				for n in 4:
					_bit(rig.shovel.to_global(Vector3([-0.04, 0.04, 0.0, 0.01][n], 0.04 + n * 0.012, -0.52 - n * 0.03)), 0.085,
						Color("7a5a3a").lightened(n * 0.04), n)
			var thrown: float = (p - 0.62) * float(rig.DIG_TIME)
			if thrown > 0.0 and thrown < 0.62:
				for n in 6:
					var push: Vector3 = rig.global_basis * Vector3(-1.5 - n * 0.12, 1.5 + (n % 3) * 0.25, -0.5 + n * 0.12)
					var from: Vector3 = rig.to_global(Vector3(-0.62, 1.35, -0.62))
					var at: Vector3 = from + push * thrown + Vector3.DOWN * 4.9 * thrown * thrown
					if at.y > 0.0:
						_bit(at, 0.075, Color("7a5a3a").lightened(n * 0.03), thrown * 6.0 + n)


func _bit(at: Vector3, size: float, color: Color, turn: float, glow := false) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	if glow:
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = look
	node.mesh = mesh
	_bits.add_child(node)
	node.position = at
	node.rotation = Vector3(turn, turn * 0.7, turn * 0.4)


func _save(path: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
