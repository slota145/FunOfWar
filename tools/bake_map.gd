extends SceneTree
## Works out the ground of the bridge map and saves it; run it after every change of BridgeMap (tests/test_fuel.gd checks).
## Run: godot --headless --path . -s res://tools/bake_map.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# not a type here: scripts run with -s are read before the game is there
	var map: RefCounted = load("res://scripts/game/bridge_map.gd").new(load("res://scripts/game/play_screen.gd").make_noise())
	var out: Resource = map.bake()
	DirAccess.make_dir_recursive_absolute("res://assets/maps")
	var failed := ResourceSaver.save(out, map.BAKED, ResourceSaver.FLAG_COMPRESS)
	print("saved %s: %s" % [map.BAKED, error_string(failed)])
	quit(failed)
