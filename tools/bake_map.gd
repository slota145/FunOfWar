extends SceneTree
## Works out the ground of the large maps and saves it; run it after every change of BridgeMap or BeachMap
## (tests/test_fuel.gd and tests/test_beach.gd check).
## Run: godot --headless --path . -s res://tools/bake_map.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failed := OK
	for file: String in ["bridge_map", "beach_map"]:
		# not a type here: scripts run with -s are read before the game is there
		var map: RefCounted = load("res://scripts/game/%s.gd" % file).new(load("res://scripts/game/play_screen.gd").make_noise())
		var out: Resource = map.bake()
		DirAccess.make_dir_recursive_absolute("res://assets/maps")
		failed = maxi(failed, ResourceSaver.save(out, map.baked_file(), ResourceSaver.FLAG_COMPRESS))
		print("saved %s: %s" % [map.baked_file(), error_string(failed)])
	quit(failed)
