extends SceneTree
## Raw pictures for the interface, with nothing behind them: faces of the helpers, and what can be built.
## Run: xvfb-run godot --path . -s res://tools/ui/shoot_models.gd -- <folder> [things, otherwise all], then
## tools/ui/make_ui.py outline <folder>.

const FACES := ["engineer", "carrier", "mechanic", "soldier", "machine_gunner", "officer", "cook", "medic"]
## What is on the cards of the build panel, and how far it is turned (degrees).
const THINGS := {"sandbags": 25.0, "wire": 25.0, "gun": -35.0, "barracks": 150.0, "storehouse": 150.0, "workshop": 155.0,
	"foreman_hut": 150.0, "armoury": 150.0, "nest": 155.0, "make_ammo": 30.0, "make_smg": 90.0, "make_grenades": 25.0,
	"make_launcher": 90.0, "make_mg": 90.0, "fuel": 20.0, "work_truck": 145.0, "bulldozer": 145.0, "crane": 145.0,
	"factory": 150.0, "make_gun": -35.0, "make_heavy_gun": -40.0, "medium_tank": -35.0, "heavy_tank": -35.0,
	"mortar": 145.0, "make_mortar": 145.0, "pit_mg": 145.0, "pit_mortar": 145.0, "pit_gun": 145.0, "pit_tank": 145.0,
	"bunker": 35.0, "gun_bunker": 35.0}
const MADE := {"make_ammo": "ammo_crate", "make_smg": "submachine_gun", "make_grenades": "grenade", "make_launcher": "rocket_launcher",
	"make_mg": "medium_machine_gun", "fuel": "jerrycan"}

var _view := SubViewport.new()
var _camera := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	_view.size = Vector2i(900, 900)
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_8X
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("dfe2ea")
	environment.ambient_light_energy = 0.85
	var world := WorldEnvironment.new()
	world.environment = environment
	_view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_color = Color("fff0d8")
	sun.light_energy = 1.25
	_view.add_child(sun)
	_view.add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var holder := Node3D.new()
	_view.add_child(holder)
	var only := OS.get_cmdline_user_args().slice(1)
	for face: String in FACES if only.is_empty() else []:
		var rig := SoldierRig.new(face)
		holder.add_child(rig)
		rig.pose_stand(0.0)
		rig.rifle.hide()
		_camera.size = 0.62
		_camera.look_at_from_position(Vector3(-1.4, 1.95, -3.6), Vector3(0, 1.56, 0))
		await _save(out.path_join("face_%s.png" % face))
		rig.queue_free()
	for thing: String in THINGS if only.is_empty() else Dictionary(THINGS).keys().filter(func(t: String) -> bool: return t in only):
		var node := _make(thing, holder)
		node.rotation_degrees.y = float(THINGS[thing])
		await process_frame
		var box := _bounds(node)
		_camera.size = box.size.length() * 1.05
		_camera.look_at_from_position(box.get_center() + Vector3(0, 12, 20), box.get_center())
		await _save(out.path_join("card_%s.png" % thing))
		node.queue_free()
	quit()


func _make(thing: String, holder: Node3D) -> Node3D:
	var node := Node3D.new()
	holder.add_child(node)
	match thing:
		"sandbags":
			SoldierRig.load_model("sandbags_straight", node)
		"wire":
			SoldierRig.load_model("barbed_wire", node)
		"gun", "make_gun":
			SoldierRig.load_model("gun_carriage", node)
			SoldierRig.load_model("gun_barrel", node).position.y = 0.88
		"nest":
			SoldierRig.load_model("sandbags_nest", node)
			SoldierRig.load_model("medium_machine_gun_tripod", node).position = Vector3(0, 0.68, -0.28)
			SoldierRig.load_model("medium_machine_gun", node).position = Vector3(0, 1.2, -0.28)
		"mortar", "make_mortar":
			_mortar(node)
		"bunker", "gun_bunker":  # from the side of the slit, which is the back of the building
			node.add_child(VoxelBuilding.create(thing))
			if thing == "gun_bunker":
				var gun := Node3D.new()
				node.add_child(gun)
				_make("gun", gun)
				gun.position = Yard.GUN_HALL
				gun.rotation.y = PI
		"pit_mg", "pit_mortar", "pit_gun", "pit_tank":
			_pit(thing, node)
		"make_ammo", "make_smg", "make_grenades", "make_launcher", "make_mg", "fuel":
			SoldierRig.load_model(MADE[thing], node)
		"medium_tank", "heavy_tank", "make_heavy_gun":
			node.add_child(TankRig.new(thing.trim_prefix("make_")))
		"work_truck", "bulldozer", "crane":
			var rig := MachineRig.new(thing)
			node.add_child(rig)
			rig.mount(1.0)
		_:
			node.add_child(VoxelBuilding.create(thing))
	return node


func _mortar(node: Node3D) -> void:
	SoldierRig.load_model("mortar_stand", node)
	var tube := SoldierRig.load_model("mortar_tube", node)
	tube.position = Mortar.BALL
	tube.rotation.x = 1.0


## A block of ground with the hole in it, and what belongs there.
func _pit(thing: String, node: Node3D) -> void:
	var half: Vector3 = Yard.PLANS[thing]["half"]
	var deep := int(Dugout.PITS[thing]["deep"]) * Terrain.VOXEL
	var s := LowPoly.new()
	var soil := Color("8a5f38")
	var grass := Color("7f9440")
	var wide := 0.9
	s.box(Vector3(0, -deep - 0.15, 0), Vector3(half.x * 2.0 + wide * 2.0, 0.3, half.z * 2.0 + wide), soil.darkened(0.15))
	for x: float in [-1.0, 1.0]:
		s.box(Vector3(x * (half.x + wide * 0.5), -deep * 0.5, 0), Vector3(wide, deep, half.z * 2.0 + wide), soil)
		s.box(Vector3(x * (half.x + wide * 0.5), 0.05, 0), Vector3(wide, 0.1, half.z * 2.0 + wide), grass)
		s.box(Vector3(x * (half.x + 0.04), -deep * 0.5 + 0.05, 0), Vector3(0.1, deep + 0.12, half.z * 2.0), Color("80603c"))
	s.box(Vector3(0, -deep * 0.5, -half.z - wide * 0.25), Vector3(half.x * 2.0, deep, wide * 0.5), soil)
	s.box(Vector3(0, 0.05, -half.z - wide * 0.25), Vector3(half.x * 2.0, 0.1, wide * 0.5), grass)
	s.box(Vector3(0, -deep * 0.5 + 0.05, -half.z - 0.02), Vector3(half.x * 2.0, deep + 0.12, 0.1), Color("7a5636"))
	s.attach(node)
	var inside := Node3D.new()
	node.add_child(inside)
	inside.position.y = -deep
	if thing == "pit_mortar":
		_mortar(inside)
		inside.scale = Vector3.ONE * 2.4
	elif thing == "pit_tank":
		inside.add_child(TankRig.new("medium_tank"))
	else:
		_make("nest" if thing == "pit_mg" else "gun", inside)
		if thing == "pit_gun":
			inside.scale = Vector3.ONE * 1.6


func _bounds(node: Node3D) -> AABB:
	var out := AABB()
	for one: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := one as MeshInstance3D
		if mesh.is_visible_in_tree() and mesh.mesh:
			var box := mesh.global_transform * mesh.get_aabb()
			out = box if out.size == Vector3.ZERO else out.merge(box)
	return out


func _save(file: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_png(file)
	print("saved ", file)
