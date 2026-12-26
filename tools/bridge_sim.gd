extends SceneTree
## Plays the defence of the bridge without a picture and without the player, to balance it.
## Run: godot --headless --path . -s res://tools/bridge_sim.gd -- <seed> [forts] [base] [mend] [machines]
## "forts": with a trench, walls of bags and wire built before the first wave. "base": with two barracks and their people.
## "mend": broken bags and wire are whole again after every wave (as with a foreman's hut and time to work).
## "arms": with an armoury, ammunition and guns for the helpers. "nests": with two machine gun nests, too.
## "mortars": with two of them in pits.
## "armour": with a factory that made a medium tank and a heavy gun, and a heavy tank after the fourth wave; they are mended.
## "to8": only the first eight waves.
## "from12": the first wave is the twelfth one.
## "machines": with the truck, the bulldozer and the crane at work.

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
	if args.has("base"):
		for at: Vector3 in [Vector3(4, 0, 22), Vector3(19, 0, 18)]:
			battle._welcome(at, battle.field.buildings[1])
			for i in 3:
				battle._welcome(at + Vector3(i + 1, 0, 0), battle.field.buildings[1])
	if args.has("arms"):
		_finish_house(battle, "armoury", Vector3(-20, 0, 20), 0.0)
		for kind: String in ["ammo", "smg", "grenades", "launcher"]:
			battle.yard.give(kind, 12)
		for i in battle.helpers.size():
			battle.helpers[i].wish("smg")
			battle.helpers[i].wish("grenades")
			if i % 3 == 0:
				battle.helpers[i].wish("launcher")
	if args.has("nests"):
		for at: Vector3 in [Vector3(-5.5, 0, 13.5), Vector3(5, 0, 14)]:
			_finish_house(battle, "nest", at, 0.0)
	if args.has("mortars"):
		for at: Vector3 in [Vector3(12, 0, 22), Vector3(-7, 0, 22)]:
			_finish_house(battle, "pit_mortar", at, 0.0)
			_finish_house(battle, "mortar", at, 0.0)
	if args.has("armour"):
		_finish_house(battle, "factory", Vector3(-22, 0, 24), 0.0)
		for kind: String in ["medium_tank", "make_heavy_gun"]:
			await _make(battle, kind)
		var gun: Node3D = battle.guns[-1]
		for i in 1500:
			battle._process(DT)
			if not gun.rolling and not gun.placed:
				gun.roll_to(battle._on_ground(Vector3(9, 0, 17)), 0.0, battle._ways)
	if args.has("machines"):
		var spot := 0
		for kind: String in ["work_truck", "bulldozer", "crane"]:
			battle.yard.big.add(kind, battle._on_ground(Vector3(8 + spot * 6, 0, 35.5)), -PI / 2)
			spot += 1
	# who is knocked out by what, and where
	var falls := {}
	var watch := func(man: Node3D, by: Node3D) -> void:
		var trench: bool = battle.field.terrain.change_at(man.position.x, man.position.z) < -0.4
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
	var last := 1000
	for arg in args:
		if arg.begins_with("to"):
			last = int(arg.trim_prefix("to"))
		if arg.begins_with("from"):
			battle.wave = int(arg.trim_prefix("from")) - 1
			wave = battle.wave
	while battle.phase in ["quiet", "assault"] and t < 900.0 and battle.wave < last:
		if battle.phase == "quiet" and t > began + 8.0:
			if args.has("mend"):
				battle.yard.mend()
				_finish_plans(battle)
			if args.has("armour"):
				for one: Node3D in battle.tanks:
					one.health = one.strength
					one.fuel = 1.0
				if battle.wave >= 4 and battle.tanks.all(func(one: Node3D) -> bool: return one.kind != "heavy_tank"):
					await _make(battle, "heavy_tank")
			battle.start_wave()
			began = t
		var before := Time.get_ticks_usec()
		battle._process(DT)
		battle.field._process(DT)
		slowest = maxf(slowest, (Time.get_ticks_usec() - before) / 1000.0)
		for head: RefCounted in battle.enemies:
			if head.gave_up:
				print("  lost his way: %s in wave %d, ground %.1f" % [head.body.position.round(), battle.wave + 1, battle.field.terrain.change_at(head.body.position.x, head.body.position.z)])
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
		" ".join(args.slice(1)) if args.size() > 1 else "bare", battle.phase, battle.wave + 1, t, battle.hq, battle.knocked,
		(Time.get_ticks_msec() - clock) / (t / DT), slowest, most])
	falls.sort()
	for key: String in falls:
		print("  %s: %d" % [key, falls[key]])
	print("  scrap: ", battle.yard.stock["scrap"], "  machines: ", battle.yard.big.machines.map(func(m: Node3D) -> String: return "%s %s %s" % [m.kind, m.mood, m.position.round()]))
	print("  arms: ", battle.yard.stock, " boxes ", battle.yard.arms.boxes.size(), " short ", battle.squad.filter(func(m: RefCounted) -> bool: return m.body.is_short()).size(),
			" shots ", battle.guns.map(func(g: Node3D) -> int: return g.shots))
	print("  tanks: ", battle.tanks.map(func(t: Node3D) -> String: return "%s %.1f/%.1f %s" % [t.kind, t.health, t.strength, t.position.round()]))
	print("  posts: ", battle.squad.map(func(m: RefCounted) -> Vector3: return m.post.round()))
	for head: RefCounted in battle.enemies:
		print("  left: %s way %d stages %s target %s stuck %.1f prey %s bout %d" % [head.body.position, head._way.size(), head.stages, head.target, head._lost, head._sees_prey, head._bout])
	for one: Node3D in battle.enemy_tanks:
		print("  tank at %s wrecked %s health %.1f %s" % [one.position, one.wrecked, one.health, battle._tank_minds[one]])
	quit()


static func _make(battle: Control, kind: String) -> void:
	battle.yard.plant.queue.append(kind)
	for i in 400:
		battle._process(DT)
		_finish_plans(battle)
	await battle.get_tree().process_frame


## About what a player builds in five minutes, finished at once.
static func fortify(battle: Control) -> void:
	var yard: Node3D = battle.yard
	yard.add_line("trench", Vector3(-9, 0, 9.5), Vector3(-3, 0, 10.5), 1.0)
	yard.add_line("trench", Vector3(6, 0, 11.5), Vector3(11, 0, 10), 1.0)
	yard.add_line("sandbags", Vector3(-9.6, 0, 7.0), Vector3(-6.8, 0, 7.0), 1.0)
	yard.add_line("wire", Vector3(-3, 0, 3.6), Vector3(3, 0, 3.6), 1.0)
	_finish_plans(battle)


static func _finish_house(battle: Control, kind: String, at: Vector3, yaw: float) -> void:
	battle.yard.add_plan(kind, battle._on_ground(at), yaw)
	_finish_plans(battle)


static func _finish_plans(battle: Control) -> void:
	var yard: Node3D = battle.yard
	for plan: RefCounted in yard.plans.duplicate():
		if Yard.is_dug(plan.kind):
			yard._tidy(plan)
			plan.strokes = yard.BOARDS
			yard._show(plan)
			continue
		plan.got = int(plan.data()["need"])
		plan.strokes = plan.got * int(plan.data()["strokes"])
		yard._show(plan)
