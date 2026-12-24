extends SceneTree
## Measures the voxel buildings: triangles, draw calls, memory, and the time of loading and of hits.
## Run: godot --headless --path . -s res://tools/buildings_bench.gd (or with a window and software Vulkan)

const KINDS: Array[String] = ["house", "barn", "windmill", "shed", "chicken_coop", "well", "outhouse"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for kind in KINDS:
		var start := Time.get_ticks_usec()
		VoxelBuilding.warm_up([kind])
		var loaded := Time.get_ticks_usec()
		var first := VoxelBuilding.create(kind)
		root.add_child(first)
		var added := Time.get_ticks_usec()
		root.add_child(VoxelBuilding.create(kind))
		var again := Time.get_ticks_usec()
		var grid := first.grid
		var bytes := grid.cells.size() + (grid.bits_x.size() + grid.bits_z.size()) * 8
		print("%-13s %6d triangles %3d chunks | load+mesh %.1f ms, first node %.1f ms, next node %.1f ms | grid %d KB, texture %d KB" % [
			kind, first.triangle_count(), first.chunk_count(), (loaded - start) / 1000.0, (added - loaded) / 1000.0,
			(again - added) / 1000.0, bytes / 1024.0, grid.cells.size() / 1024.0])
	for shot: Array in [["bullet", VoxelBuilding.BULLET], ["grenade", VoxelBuilding.GRENADE], ["shell", VoxelBuilding.SHELL],
			["heavy shell", VoxelBuilding.HEAVY_SHELL], ["bomb", VoxelBuilding.BOMB]]:
		await _hits(shot[0], shot[1])
	quit()


func _hits(title: String, what: Vector2) -> void:
	var house := VoxelBuilding.create("house")
	root.add_child(house)
	house.explode(Vector3(3.9, 1.0, 0.6), VoxelBuilding.BULLET)
	while house.busy():
		await process_frame
	var worst_worker := [0, 0]
	var worst_apply := [0]
	house.changed.connect(func() -> void:
		worst_worker[0] = maxi(worst_worker[0], house.last_worker_usec)
		worst_apply[0] = maxi(worst_apply[0], house.last_apply_usec))
	var worst_frame := 0
	var until_seen := 0
	for point: Vector3 in [Vector3(-0.95, 2.0, -2.7), Vector3(2.5, 4.8, -1.0), Vector3(-3.6, 1.7, -2.7), Vector3(1.0, 1.5, 2.7)]:
		var start := Time.get_ticks_usec()
		var seen := [0]
		house.changed.connect(func() -> void: seen[0] = Time.get_ticks_usec() if seen[0] == 0 else seen[0])
		house.explode(point, what)
		while house.busy():
			var before := Time.get_ticks_usec()
			house.call("_process", 0.016)
			worst_frame = maxi(worst_frame, Time.get_ticks_usec() - before)
			await process_frame
		if seen[0]:
			until_seen = maxi(until_seen, seen[0] - start)
	print("%-12s main thread at most %.2f ms in a frame (applying %.2f), worker at most %.1f ms, hole visible after %.1f ms, house now %d triangles" % [
		title, worst_frame / 1000.0, worst_apply[0] / 1000.0, worst_worker[0] / 1000.0, until_seen / 1000.0, house.triangle_count()])
	house.free()
