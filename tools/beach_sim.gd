extends SceneTree
## Plays the defence of the beach without a picture and without the player, to balance it.
## Run: godot --headless --path . -s res://tools/beach_sim.gd -- <seed> [forts] [people] [arms] [bunkers] [armour] [nests] [late] [idle] [until600]
## "forts": bags, trenches and wire. "people": two barracks. "arms": an armoury and guns for all. "bunkers": two for riflemen
## and one with a second gun. "armour": a medium tank. "idle": the helpers do nothing useful. "until600": at most so many seconds.

const DT := 1.0 / 30.0

var _sim := load("res://tools/bridge_sim.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	seed(int(args[0]))
	var game: Node = root.get_node("Game")
	game.settings_path = "user://sim_beach_%d.cfg" % OS.get_process_id()
	change_scene_to_file(game.BEACH)
	await process_frame
	await process_frame
	var battle: Control = current_scene
	battle.set_process(false)
	battle.controls.set_process(false)
	battle.field.set_process(false)
	battle.field.terrain.threaded = false
	battle.yard.conjured = true
	var last := 900.0
	for arg in args:
		if arg.begins_with("until"):
			last = float(arg.trim_prefix("until"))
	await prepare(battle, args)
	battle.start_wave()
	if args.has("late"):  # as if it had held so long already
		battle.held = 410.0
	var clock := Time.get_ticks_msec()
	var slowest := 0.0
	var most := 0
	var t := 0.0
	var lines: Array[String] = []
	var landed := [0]
	var lost_way := {}
	while battle.phase == "assault" and t < last:
		var before := Time.get_ticks_usec()
		battle._process(DT)
		battle.field._process(DT)
		slowest = maxf(slowest, (Time.get_ticks_usec() - before) / 1000.0)
		most = maxi(most, battle.field.people.size() + battle._aboard())
		t += DT
		for head: RefCounted in battle.enemies:
			if head.gave_up and not lost_way.has(head):
				lost_way[head] = "%s at %d s" % [head.body.position.round(), t]
		if roundi(t / DT) % 1800 == 0:
			var ours: int = battle.squad.filter(func(m: RefCounted) -> bool: return not m.body.down).size() + battle.helpers.filter(func(m: RefCounted) -> bool: return not m.body.down).size()
			lines.append("%d min: hq %.0f, ours up %d, theirs %d, tanks %d, sunk %d, knocked %d, scrap %d, front %s, guns %s" % [roundi(t / 60.0), battle.hq, ours, battle.enemies.size(),
				battle.enemy_tanks.filter(func(o: Node3D) -> bool: return not o.wrecked).size(), battle.sunk, battle.knocked, battle.yard.stock["scrap"],
				battle.enemies.map(func(h: RefCounted) -> float: return snappedf(h.body.position.z, 1.0)).max(),
				battle.guns.map(func(g: Node3D) -> String: return "%d shots, crew %d" % [g.shots, g.crew.filter(func(m: Node3D) -> bool: return m != null and not m.down).size()])])
		if roundi(t / DT) % 100 == 0:
			await process_frame  # freed nodes go away
	print("seed %s: %s after %s, sunk %d, knocked %d, naps %d; %.2f ms a frame, slowest %.0f, at most %d people" % [" ".join(args), battle.phase, battle.clock_text(int(t)),
		battle.sunk, battle.knocked, battle.naps, (Time.get_ticks_msec() - clock) / (t / DT), slowest, most])
	for line in lines:
		print("  ", line)
	print("  posts ", battle.squad.map(func(m: RefCounted) -> Vector3: return m.post.round()))
	print("  shots ", battle.guns.map(func(g: Node3D) -> int: return g.shots), " lost ", lost_way.values().slice(0, 12), " of ", lost_way.size())
	for one: Node3D in battle.enemy_tanks:
		if not one.wrecked:
			print("  tank at ", one.position.round(), " way ", battle._tank_minds[one]["way"].slice(0, 2))
	quit()


## Builds at once what the words say.
func prepare(battle: Control, words: PackedStringArray) -> void:
	var yard: Node3D = battle.yard
	if words.has("forts"):
		yard.add_line("sandbags", Vector3(-7, 0, -9.5), Vector3(-1.6, 0, -9.5), 1.0)
		yard.add_line("sandbags", Vector3(2.6, 0, -9.5), Vector3(7, 0, -9.5), 1.0)
		yard.add_line("trench", Vector3(-17, 0, -12.5), Vector3(-11, 0, -12.5), 1.0)
		yard.add_line("trench", Vector3(17, 0, -13.0), Vector3(23, 0, -13.0), 1.0)
		yard.add_line("wire", Vector3(-7, 0, -18), Vector3(-2.6, 0, -18), 1.0)
		yard.add_line("wire", Vector3(2.6, 0, -18), Vector3(7, 0, -18), 1.0)
		_sim._finish_plans(battle)
	if words.has("bunkers"):
		for at: Vector3 in [Vector3(-6, 0, -14), Vector3(5.5, 0, -14)]:
			if not yard.fits("bunker", at, PI):
				print("no room for a bunker at ", at)
			_sim._finish_house(battle, "bunker", at, PI)
		_sim._finish_house(battle, "gun_bunker", Vector3(-22, 0, -10.0), PI)
		for man: Node3D in battle.field.people:  # nobody is walled in
			for house: Node3D in yard.houses:
				if battle._flat_far(man.position, house.position) < 4.5:
					man.position = battle._on_ground(Vector3(man.position.x * 0.5 + 3.0, 0, 12.0))
	if words.has("nests"):  # machine guns in the bunkers
		for house: Node3D in yard.houses.filter(func(h: Node3D) -> bool: return h.kind == "bunker"):
			var hall: Dictionary = yard.dugouts.pit_for("nest", house.position)
			var plan: RefCounted = yard.add_plan("nest", hall["at"], hall["yaw"])
			plan.got = 1
			plan.strokes = 10
			yard._show(plan)
	if words.has("people"):
		for at: Vector3 in [Vector3(4, 0, 22), Vector3(19, 0, 18)]:
			for i in 4:
				battle._welcome(at + Vector3(i, 0, 0), battle.field.buildings[1])
	if words.has("arms"):
		_sim._finish_house(battle, "armoury", Vector3(-20, 0, 20), 0.0)
		for kind: String in ["ammo", "smg", "grenades", "launcher"]:
			yard.give(kind, 14)
		for i in battle.helpers.size():
			battle.helpers[i].wish("smg")
			battle.helpers[i].wish("grenades")
			if i % 3 == 0:
				battle.helpers[i].wish("launcher")
	if words.has("armour") or words.has("bunkers"):
		_sim._finish_house(battle, "factory", Vector3(-22, 0, 26), 0.0)
	if words.has("bunkers"):
		await _sim._make(battle, "make_gun")
		var gun: Node3D = battle.guns[-1]
		for i in 400:  # out of the gate
			battle._process(DT)
			if not gun.rolling:
				break
		var hall: Dictionary = yard.dugouts.pit_for("gun", Vector3(-22, 0, -9.5))
		gun.rolling = false
		gun.place(battle._on_ground(hall["at"]), hall["yaw"])
	if words.has("armour"):
		await _sim._make(battle, "medium_tank")
	if words.has("idle"):
		for foreman: RefCounted in battle.foremen():
			foreman.give_order("follow")
