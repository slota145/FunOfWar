extends SceneTree
## Writes down what lies on a playable place, for the paper map: tools/maps/draw_map.py draws it.
## Run both with tools/maps/make_maps.sh <a folder for the notes>.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	for named: String in ["bridge", "beach", "training_range"]:
		change_scene_to_file("res://scenes/%s.tscn" % named)
		await process_frame
		await process_frame
		var place: Control = current_scene
		var terrain: Node3D = place.field.terrain
		var map: RefCounted = place.get("map")
		var count: int = roundi(terrain.reach() * 8.0)  # columns of 25 cm along one side
		var heights := PackedFloat32Array()
		var marks := PackedByteArray()
		for row in count:
			for column in count:
				var x: float = (column + 0.5) * 0.25 - terrain.reach()
				var z: float = (row + 0.5) * 0.25 - terrain.reach()
				heights.append(terrain.height_at(x, z) - terrain.change_at(x, z))
				# 1 water, 2 road, 3 bare soil, then the fields of BridgeMap
				var mark := 0
				if map:
					mark = 10 + map.field_at(x, z)
					if mark == 10:
						mark = 0
					if terrain.kind_at(x, z) == 1 and mark == 0:
						mark = 3
					if map.road_far(x, z) < 0.0:
						mark = 2
					elif heights[-1] < map.water() or map.brook_far(x, z) < 0.8:
						mark = 1
				else:
					mark = {1: 3, 2: 2}.get(terrain.kind_at(x, z), 0)
				marks.append(mark)
		FileAccess.open(folder.path_join(named + ".heights"), FileAccess.WRITE).store_buffer(heights.to_byte_array())
		FileAccess.open(folder.path_join(named + ".marks"), FileAccess.WRITE).store_buffer(marks)
		var things: Array = []
		for solid: RefCounted in place.field.woods.all() + place.field.solids:
			var kind: String = solid.kind
			if place.field.woods.has(solid):
				kind = place.field.woods.model_of(solid)
			things.append([kind, solid.at.x, solid.at.z, solid.half.x, solid.half.y, solid.half.z, solid.yaw])
		FileAccess.open(folder.path_join(named + ".json"), FileAccess.WRITE).store_string(JSON.stringify({"count": count, "things": things}))
		var kinds := {}
		for thing: Array in things:
			kinds[thing[0]] = int(kinds.get(thing[0], 0)) + 1
		print(named, " ", count, " ", kinds)
	quit()
