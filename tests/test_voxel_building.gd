extends "res://tests/test_base.gd"
## Voxel buildings: loading, rooms inside, what bullets and shells do, falling parts, local updates.

const KINDS: Array[String] = ["house", "barn", "windmill", "shed", "chicken_coop", "well", "outhouse",
	"barracks", "storehouse", "workshop", "foreman_hut", "armoury",
	"church", "town_house", "plaster_house", "cottage", "ruin", "farmhouse"]
const FRONT := -2.7  # outside of the front wall of the house


func run() -> void:
	_check_kinds()
	_check_inside()
	_check_bullet()
	_check_shell()
	_check_falling()
	_check_doors()
	await _check_thread()
	VoxelBuilding.forget_kinds()


func _house(threaded := false) -> VoxelBuilding:
	var house := VoxelBuilding.create("house")
	house.threaded = threaded
	root.add_child(house)
	return house


func _count(house: VoxelBuilding, low: Vector3, high: Vector3, solid := true) -> int:
	var count := 0
	var from := Vector3i((low / VoxelModel.VOXEL + house.model.origin).floor())
	var to := Vector3i((high / VoxelModel.VOXEL + house.model.origin).floor())
	for y in range(from.y, to.y):
		for z in range(from.z, to.z):
			for x in range(from.x, to.x):
				if (house.grid.value(x, y, z) & 63 != 0) == solid:
					count += 1
	return count


func _check_kinds() -> void:
	for kind in KINDS:
		var building := VoxelBuilding.create(kind)
		building.threaded = false
		root.add_child(building)
		var triangles := building.triangle_count()
		check(triangles > 100 and triangles < 25000, "%s has %d triangles" % [kind, triangles])
		var loose := building.grid.unsupported(building.model.reach)
		check(loose.is_empty(), "%s: nothing hangs in the air" % kind)
		check(building.grid.size.y <= 256, "%s fits the layers of a texture on every phone" % kind)
		building.free()
	# the rows of bits say the same as the bytes
	var grid := (load("res://assets/buildings/shed.tres") as VoxelModel).grid()
	var other := VoxelGrid.new()
	other.setup_empty(grid.size)
	for y in grid.size.y:
		for z in grid.size.z:
			for x in grid.size.x:
				if grid.value(x, y, z):
					other.put(x, y, z, grid.value(x, y, z))
	check(other.bits_z == grid.bits_z and other.bits_x == grid.bits_x, "saved rows of bits match the voxels")


func _check_inside() -> void:
	var house := _house()
	# a soldier of 1.75 m walks in: door, hall and kitchen are free
	check(_count(house, Vector3(-0.4, 0.6, -2.7), Vector3(0.5, 2.5, -2.4)) == 0, "the front doorway is at least 0.9 x 1.9 m")
	check(_count(house, Vector3(-0.4, 0.6, -2.3), Vector3(0.5, 2.5, -1.4)) == 0, "the hall behind it is hollow")
	check(_count(house, Vector3(-2.6, 0.6, -0.3), Vector3(-1.8, 2.5, 1.2)) == 0, "the kitchen is hollow")
	var hit := house.raycast(Vector3(3.4, 2.7, -8), Vector3(3.4, 2.7, 8))
	check(not hit.is_empty() and absf(hit["position"].z - FRONT) < 0.02 and hit["normal"].is_equal_approx(Vector3.FORWARD),
		"a ray meets the front wall")
	check(house.raycast(Vector3(-20, 9, -8), Vector3(20, 9, 8)).is_empty(), "a ray above the roof is free")
	var before := house.triangle_count()
	house.roof_visible = false
	check(house.triangle_count() < before, "the roof can be hidden")
	house.free()


func _check_bullet() -> void:
	var house := _house()
	var marks := [0]
	house.hit.connect(func(_point: Vector3, material: int, _voxels: int) -> void:
		marks[0] += 1 if material == VoxelModel.PLASTER else 0)
	var hits := 0
	for i in 12:
		var hit := house.raycast(Vector3(-0.95, 2.05, -8), Vector3(-0.95, 2.05, 0))
		if hit.is_empty():
			break
		hits += 1
		house.explode(hit["position"], VoxelBuilding.BULLET)
	check(hits == 12, "twelve bullets in one spot do not open the wall")
	check(marks[0] == 1, "only plaster is chipped, bricks hold")
	check(house.integrity() > 0.9999, "the house stands")
	house.free()


func _check_shell() -> void:
	var house := _house()
	var point := Vector3(-0.95, 2.0, FRONT)
	var nodes: Array = house.get("_nodes")
	var before := nodes.map(func(node: MeshInstance3D) -> Mesh: return node.mesh)
	house.explode(point, VoxelBuilding.SHELL)
	house.flush()
	check(house.raycast(point + Vector3.FORWARD * 5, point + Vector3.BACK * 1.0).is_empty(), "a shell opens the wall")
	var open := _count(house, Vector3(-2.2, 0.8, -2.55), Vector3(0.0, 3.0, -2.45), false)
	check(open > 45 and open < 260, "the hole is about a metre wide (%d voxels)" % open)
	var changed := 0
	for i in nodes.size():
		changed += 1 if nodes[i].mesh != before[i] else 0
	check(changed > 0 and changed <= 4, "only the chunks near the hole are meshed again (%d of %d)" % [changed, nodes.size()])
	check(house.integrity() > 0.95, "one shell does not bring the house down")
	var other := _house()
	check(other.integrity() == 1.0 and not other.raycast(point + Vector3.FORWARD * 5, point + Vector3.BACK).is_empty(),
		"other houses of the same kind stay whole")
	other.free()
	house.free()


func _check_falling() -> void:
	var house := _house()
	var fell := [0, 0]
	house.part_fell.connect(func(_point: Vector3, voxels: int) -> void: fell[0] += voxels)
	house.part_landed.connect(func(_point: Vector3, voxels: int) -> void: fell[1] += voxels)
	# cut the chimney just above the roof
	var chimney := Vector3(-1.25, 6.35, 0.95)
	check(_count(house, chimney + Vector3(-0.4, 0.3, -0.4), chimney + Vector3(0.4, 0.5, 0.4)) > 0, "the chimney is there")
	for i in 2:
		house.damage(chimney - Vector3(0, 0.4, 0), 0.75, 60.0)
	house.flush()
	check(fell[0] > 20 and fell[0] == fell[1], "the top of the chimney falls and lands (%d voxels)" % fell[0])
	check(_count(house, chimney + Vector3(-0.4, 0.4, -0.4), chimney + Vector3(0.4, 0.6, 0.4)) == 0, "nothing floats where it was")
	check(house.grid.unsupported(house.model.reach).is_empty(), "what is left stands on the ground")
	# a big bomb takes a corner and leaves the rest
	house.explode(Vector3(3.6, 1.8, -2.4), VoxelBuilding.BOMB)
	house.flush()
	check(house.integrity() < 0.95 and house.integrity() > 0.5, "a bomb takes a corner (%.0f%% stands)" % (house.integrity() * 100.0))
	check(house.grid.unsupported(house.model.reach).is_empty(), "nothing hangs in the air after the bomb")
	house.free()


func _check_doors() -> void:
	var house := _house()
	var broken := [0]
	house.door_broken.connect(func(_point: Vector3) -> void: broken[0] += 1)
	check(house.door_count() == 2, "the house has two doors")
	house.set_door_open(0, true, 0.0)
	house.explode(Vector3(0, 1.6, FRONT), VoxelBuilding.SHELL)
	house.flush()
	check(broken[0] == 1, "a shell in the doorway breaks the door")
	house.set_door_open(0, false)  # a broken door is simply gone
	house.free()


func _check_thread() -> void:
	var house := _house(true)
	house.explode(Vector3(-0.95, 2.0, FRONT), VoxelBuilding.SHELL)
	house.explode(Vector3(3.0, 1.0, FRONT), VoxelBuilding.GRENADE)
	check(house.busy(), "damage is computed in the background")
	for i in 600:
		if not house.busy():
			break
		await process_frame
	check(not house.busy() and house.integrity() < 1.0, "and shows up by itself")
	house.explode(Vector3(1.5, 5, -1), VoxelBuilding.BOMB)
	await wait_frames(1)
	house.free()
	check(true, "a building may go away while it is being computed")
