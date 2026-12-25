extends SceneTree
## Plays the defence of the bridge without a picture and without the player, to balance it.
## Run: godot --headless --path . -s res://tools/bridge_sim.gd -- <seed> [forts] [seconds]
## "forts": with a trench, walls of bags and wire built before the first wave.

const DT := 1.0 / 30.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	seed(int(args[0]))
	var game: Node = root.get_node("Game")
	game.settings_path = "user://sim_settings.cfg"
	change_scene_to_file(game.BRIDGE)
	await process_frame
	await process_frame
	var battle: Control = current_scene
	battle.set_process(false)
	battle.controls.set_process(false)
	battle.field.set_process(false)
	battle.field.terrain.threaded = false
	if args.has("forts"):
		fortify(battle)
	# who is knocked out by what, and where
	var falls := {}
	var watch := func(man: Node3D, by: Node3D) -> void:
		var trench: bool = battle.field.terrain.change_at(man.position.x, man.position.z) < -0.7
		var behind: bool = battle.field.solids.any(func(s: RefCounted) -> bool: return s.strength > 0.0 and s.at.distance_to(man.position) < 1.4)
		var key := "wave %d %s in %s by %s" % [battle.wave + 1, "ours" if man.side > 0 else "theirs", "trench" if trench else ("bags" if behind else "open"),
			"blast" if by == null else "bullet"]
		falls[key] = int(falls.get(key, 0)) + 1
	for man: Node3D in battle.field.people:
		man.fell.connect(watch)
	battle.field.child_entered_tree.connect(func(node: Node) -> void:
		if node.has_signal("fell"):
			node.fell.connect(watch))
	var clock := Time.get_ticks_msec()
	var t := 0.0
	var slowest := 0.0
	var began := 0.0
	var wave := 0
	var most := 0
	while battle.phase in ["quiet", "assault"] and t < 420.0:
		if battle.phase == "quiet" and t > began + 8.0:
			battle.start_wave()
			began = t
		var before := Time.get_ticks_usec()
		battle._process(DT)
		battle.field._process(DT)
		slowest = maxf(slowest, (Time.get_ticks_usec() - before) / 1000.0)
		most = maxi(most, battle.field.people.size())
		t += DT
		if battle.wave != wave:
			wave = battle.wave
			var down: int = battle.squad.filter(func(m: RefCounted) -> bool: return m.body.has_meta("nap")).size()
			print("  wave %d beaten after %.0f s, headquarters %.0f, knocked %d, gun %d shots, ever down %d" % [wave, t - began, battle.hq,
				battle.knocked, battle.gun.shots, down])
			began = t
		if roundi(t / DT) % 200 == 0:
			await process_frame  # freed nodes go away
	print("seed %s %s: %s in wave %d after %.0f s, headquarters %.0f, knocked %d; %.2f ms a frame, slowest %.0f, at most %d people" % [args[0],
		"forts" if args.has("forts") else "bare", battle.phase, mini(battle.wave + 1, 3), t, battle.hq, battle.knocked,
		(Time.get_ticks_msec() - clock) / (t / DT), slowest, most])
	falls.sort()
	for key: String in falls:
		print("  %s: %d" % [key, falls[key]])
	print("  posts: ", battle.squad.map(func(m: RefCounted) -> Vector3: return m.post.round()))
	for head: RefCounted in battle.enemies:
		print("  left: %s way %d stages %s target %s stuck %.1f prey %s bout %d" % [head.body.position, head._way.size(), head.stages, head.target, head._lost, head._sees_prey, head._bout])
	for one: Node3D in battle.enemy_tanks:
		print("  tank at %s wrecked %s health %.1f %s" % [one.position, one.wrecked, one.health, battle._tank_minds[one]])
	quit()


## About what a player builds in five minutes, finished at once.
static func fortify(battle: Control) -> void:
	var yard: Node3D = battle.yard
	yard.add_line("trench", Vector3(-9, 0, 9.5), Vector3(-3, 0, 10.5), -1.0)
	yard.add_line("trench", Vector3(6, 0, 11.5), Vector3(11, 0, 10), -1.0)
	yard.add_line("sandbags", Vector3(-9.6, 0, 7.0), Vector3(-6.8, 0, 7.0), 1.0)
	yard.add_line("wire", Vector3(-3, 0, 3.6), Vector3(3, 0, 3.6), 1.0)
	for plan: RefCounted in yard.plans.duplicate():
		if plan.kind == "trench":
			for p: Vector3 in yard._trench_points(plan):
				while battle.field.terrain.dig(p, 0.42, 4) > 0:
					pass
			for i in 5:
				battle.field.terrain.pile(plan.at + Vector3((i - 2) * 0.5, 0, -1.1).rotated(Vector3.UP, plan.yaw), 0.4, 12)
		plan.got = int(plan.data()["need"])
		plan.strokes = plan.got * int(plan.data()["strokes"])
		yard._show(plan)
