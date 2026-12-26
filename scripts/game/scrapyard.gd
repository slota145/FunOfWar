class_name Scrapyard
extends Node3D
## The great scrapyard on the hillside and the machines that work there: the bulldozer pushes scrap down to the dump,
## the crane loads it (or fills the container meanwhile), and the truck brings it to the pile of the base.
## Each of them is of use alone, too: without a crane the driver loads by hand, without a truck the bulldozer pushes
## its scrap all the way to the base.

## A machine changed hands or was finished.
signal changed
## The tank of a machine has just run empty.
signal ran_dry

const KINDS: Array[String] = ["work_truck", "bulldozer", "crane"]
const DUMP_ROOM := 24
const BOX_ROOM := 24
## Pieces that the grab takes from the heap, from the dump and from the container.
const GRAB := {"heap": 4, "dump": 5, "box": 8}
## Half of the heap's size.
const HEAP := Vector3(5.0, 3.0, 4.5)
## Pulls for a piece thrown onto the truck by hand: from the dump and out of the heap.
const PULLS := {"dump": 2, "heap": 4}
const UNLOAD := 0.3
const UNLOAD_DRUM := 1.1
## How long a seat stays free after the player has left it.
const FREE_SEAT := 5.0

var field: Battlefield
var yard: Yard
## Where everything is: "heap", "dump", "box" and "crane" (points), "bed" of a truck that is being loaded,
## "bay_in", "bay_out", "base_in", "base_out" (ways of the truck's axle; out: backwards), "push" (from, to),
## "haul" and "home" (ways of the bulldozer to the base and back).
var places := {}
var machines: Array[Machine] = []
var dump := 0
var box := 0
var _ways: PathMap
var _narrow: PathMap
var _minds := {}
var _dump_node: Node3D
var _box_node: Node3D
var _dump_sign: Label3D
var _box_sign: Label3D
var _crane_sign: Label3D
var _look_in := 0.0


func _init(on: Yard, where: Dictionary) -> void:
	yard = on
	field = on.field
	places = where
	places["bed"] = places["bay"] + Vector3(0, 0, 1.2)
	yard.big = self


func _ready() -> void:
	_ways = PathMap.new(field)
	_ways.room = 1.5
	_ways.for_machines = true
	_narrow = PathMap.new(field)
	_narrow.for_machines = true
	var hill := Machine.heap(HEAP, 230, 31, 0.35)
	field.add_solid("prop", hill, places["heap"], 0.0, Vector3(HEAP.x * 0.82, 1.1, HEAP.z * 0.80))
	Yard.make_sign(self, places["heap"] + Vector3(0, 4.0, 0)).text = tr("SIGN_BIG_JUNK")
	var spill := Machine.heap(Vector3(1.1, 0.12, 1.0), 9, 4)  # there is always something lying about
	add_child(spill)
	spill.position = places["dump"]
	_dump_node = Machine.heap(Vector3(1.35, 1.15, 1.2), 40, 6)
	add_child(_dump_node)
	_dump_node.position = places["dump"]
	_dump_sign = Yard.make_sign(self, places["dump"] + Vector3(0, 1.9, 0))
	var container := SoldierRig.load_model("scrap_container", field)
	field.add_solid("prop", container, places["box"], 0.0, Vector3(0.95, 0.72, 1.75))
	_box_node = Machine.heap(Vector3(0.80, 1.35, 1.55), 40, 7, 0.6)
	add_child(_box_node)
	_box_node.position = places["box"] + Vector3(0, 0.28, 0)
	_box_sign = Yard.make_sign(self, places["box"] + Vector3(0, 2.3, 0))
	_crane_sign = Yard.make_sign(self, places["crane"] + Vector3(0, 1.0, 0))
	_crane_sign.text = tr("SIGN_CRANE")
	_crane_sign.hide()
	_show()


func _show() -> void:
	_dump_node.visible = dump > 0
	_dump_node.scale = Vector3.ONE * lerpf(0.45, 1.0, float(dump) / DUMP_ROOM)
	_dump_sign.text = "%d/%d" % [dump, DUMP_ROOM]
	_dump_sign.visible = dump > 0
	_box_node.visible = box > 0
	_box_node.scale = Vector3(1, lerpf(0.15, 1.0, float(box) / BOX_ROOM), 1)
	_box_sign.text = "%d/%d" % [box, BOX_ROOM]
	_box_sign.visible = box > 0


func has(kind: String) -> bool:
	return find(kind) != null


func find(kind: String) -> Machine:
	for one in machines:
		if one.kind == kind:
			return one
	return null


## A machine rolls out of the workshop.
func add(kind: String, at: Vector3, yaw: float) -> Machine:
	var one := Crane.new(field) if kind == "crane" else Machine.new(field, kind)
	one.place(at, yaw)
	machines.append(one)
	_minds[one] = {"state": ""}
	if one is Crane:
		(one as Crane).grabs.connect(_on_grab.bind(one))
		(one as Crane).opens.connect(_on_open.bind(one))
	changed.emit()
	return one


## Metres to the edge of the heap.
func heap_far(at: Vector3) -> float:
	var own: Vector3 = at - places["heap"]
	return maxf(0.0, (Vector2(own.x / HEAP.x, own.z / HEAP.z).length() - 1.0) * HEAP.z)


## Whether a machine that stands here can get out to the road.
func can_leave(at: Vector3) -> bool:
	var gate: Vector3 = places["bay_in"][0]
	var way := _ways.find(at, gate)
	return not way.is_empty() and Machine.flat_far(way[-1], gate) < 2.0 and Machine.flat_far(way[0], at) < 2.5


# --- every frame ---

func step(delta: float, helpers: Array[Helper], player: Machine) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.8
		_find_drivers(helpers, player)
	var crane := find("crane")
	_crane_sign.visible = crane != null and crane == player and not is_in_place(crane)
	for one in machines:
		var had := one.fuel
		one.step(delta)
		if had > 0.0 and one.fuel <= 0.0:
			ran_dry.emit()
		if one == player:
			_minds[one] = {"state": ""}
			_help_player(delta, one)
		elif one.driver and one.driver.in_charge:
			match one.kind:
				"work_truck":
					_truck(delta, one, _minds[one])
				"bulldozer":
					_bulldozer(delta, one, _minds[one])
				"crane":
					_crane(delta, one as Crane, _minds[one])
		elif one.driver == null:
			_minds[one] = {"state": ""}


## Free seats go to the nearest people who came with the barracks; the foremen have enough to do.
func _find_drivers(helpers: Array[Helper], player: Machine) -> void:
	for one in machines:
		if one == player or one.driver or one.left_alone < FREE_SEAT:
			continue
		var best: Helper = null
		for helper in helpers:
			if helper.boss == null or helper.boss.order == "follow" or helper.machine or helper.body.down:
				continue
			if best == null or helper.body.position.distance_to(one.position) < best.body.position.distance_to(one.position):
				best = helper
		if best:
			best.take_machine(one)
			changed.emit()


## A machine beside this point whose tank has room for a drum, or null.
func to_refuel(at: Vector3) -> Machine:
	for one in machines:
		if one.wants_fuel() and one.far(at) < 1.5:
			return one
	return null


## Where somebody with a drum meets a machine: the truck on its rounds comes to the base by itself.
func meeting(one: Machine) -> Vector3:
	if one.kind == "work_truck" and one.driver and one.driver.in_charge and Machine.flat_far(one.position, places["base"]) > 2.0:
		return places["base"] + Vector3(2.2, 0, 0)
	return one.position


func has_free_seat() -> bool:
	return machines.any(func(m: Machine) -> bool: return m.crew == null and m.driver == null and m.left_alone > FREE_SEAT + 1.0)


## To the first point of a way through the open country, then along it.
func _set_off(one: Machine, way: PackedVector3Array) -> void:
	var out := PackedVector3Array()
	if Machine.flat_far(one.position, way[0]) > 5.0:
		out = _ways.find(one.position, way[0])
		if out.is_empty() or Machine.flat_far(out[-1], way[0]) > 2.0:
			out = _narrow.find(one.position, way[0])
	out.append_array(way)
	one.go(out)


## A piece flies over in a bow.
func _throw(from: Vector3, to: Vector3, done := Callable(), what := "scrap") -> void:
	var item := Yard.make_item(what)
	field.add_child(item)
	item.position = from
	var tween := item.create_tween()
	tween.tween_method(func(k: float) -> void:
		item.position = from.lerp(to, k) + Vector3.UP * sin(k * PI) * 1.0
		item.rotation = Vector3(k * 4.0, k * 3.0, 0), 0.0, 1.0, 0.5)
	tween.tween_callback(func() -> void:
		item.queue_free()
		Sounds.at(field, "crate_drop", to, -12.0)
		if done.is_valid():
			done.call())


# --- the truck ---

func _truck(delta: float, truck: Machine, mind: Dictionary) -> void:
	truck.mood = "MOOD_DRIVE"
	match mind["state"]:
		"":
			if Machine.flat_far(truck.bed(), places["bed"]) < 1.5 and not truck.carries("fuel"):
				mind["state"] = "load"
			elif truck.carries("fuel") or truck.cargo * 2 >= truck.room():
				mind["state"] = "to_base"
				_set_off(truck, places["base_in"])
			else:
				mind["state"] = "to_bay"
				_set_off(truck, places["bay_in"])
		"to_bay":
			if truck.travel(delta) and truck.align(delta, places["bay"], 0.0):
				mind["state"] = "load"
		"load":
			if truck.cargo == 0 and drums_to_fetch() > 0:
				# the bay is where it turns round: from here it comes past the pump on its way home
				mind["drums"] = drums_to_fetch()
				if truck.driver.on_foot():
					truck.driver.climb_in()
				else:
					mind["state"] = "leave_bay_for_fuel"
					truck.go(places["bay_out"], true)
			elif truck.cargo >= truck.room():
				if truck.driver.on_foot():
					truck.driver.climb_in()
				else:
					mind["state"] = "leave_bay"
					truck.go(places["bay_out"], true)
			elif crane_works():
				truck.mood = "MOOD_LOADED"
				if truck.driver.on_foot():
					truck.driver.climb_in()
			else:
				truck.mood = "MOOD_LOAD"
				truck.driver.load_by_hand(delta, places["hands"])
		"leave_bay":
			if truck.travel(delta):
				mind["state"] = "to_base"
				truck.go(places["base_in"])
		"leave_bay_for_fuel":
			truck.mood = "MOOD_FOR_FUEL"
			if truck.travel(delta):
				mind["state"] = "to_pump"
				truck.go(places["pump_in"])
		"to_pump":
			truck.mood = "MOOD_FOR_FUEL"
			if truck.travel(delta) and truck.align(delta, places["pump_stop"], PI / 2):
				mind["state"] = "pump"
		"pump":
			truck.mood = "MOOD_DRUMS"
			if truck.cargo < int(mind["drums"]) and truck.takes("fuel") or truck.driver.on_foot() and truck.driver.body.cargo == "fuel":
				truck.driver.fill_drums(delta)
			elif truck.driver.on_foot():
				truck.driver.climb_in()
			else:
				mind["state"] = "to_base"
				truck.go(places["base_in"])
		"to_base":
			if truck.travel(delta) and truck.align(delta, places["base"], 0.0):
				mind["state"] = "unload"
		"unload":
			truck.mood = "MOOD_UNLOAD" if not yard.is_full(truck.freight) else "MOOD_FULL"
			if truck.cargo == 0:
				mind["state"] = "leave_base"
				truck.go(places["base_out"], true)
			else:
				_unload(delta, truck)
		"leave_base":
			if truck.travel(delta):
				mind["state"] = "to_bay"
				truck.go(places["bay_in"])


## Drums that the truck should bring on its next round: only a load that is worth the way.
func drums_to_fetch() -> int:
	if not places.has("pump_stop"):
		return 0
	var lacks := yard.fuel_wanted() - int(yard.stock["fuel"])
	return clampi(lacks + 2, 0, mini(Machine.DRUMS, yard.room() - int(yard.stock["fuel"]))) if lacks > 3 else 0


## Whether the truck with its driver sees to the fuel, so that nobody has to roll drums all the way.
func brings_fuel() -> bool:
	var truck := find("work_truck")
	return truck != null and truck.driver != null and truck.driver.in_charge and places.has("pump_stop")


## The truck at which somebody with a drum can lift it onto the bed, or null.
func to_stow(at: Vector3) -> Machine:
	var truck := find("work_truck")
	return truck if truck and absf(truck.speed) < 0.1 and truck.takes("fuel") and truck.far(at) < 1.5 else null


func stow(man: PlayerSoldier, truck: Machine) -> void:
	man.put_down()
	truck.put("fuel")
	_throw(man.position + Vector3.UP * 0.8, truck.bed() + Vector3.UP * 1.3, Callable(), "fuel")


## A drum jumps down from the truck and rolls to its pile, around the scrap.
func _roll_off(truck: Machine, done: Callable) -> void:
	var drum := FuelDepot.make_drum()
	field.add_child(drum)
	var from := truck.bed() + Vector3(0, 1.3, 0)
	var to: Vector3 = yard.pile_at["fuel"]
	var beside := truck.bed() + (to - truck.bed()).normalized() * 2.0 + Vector3(0, 0, 1.2)
	var way := PackedVector3Array([beside, beside.lerp(to, 0.5) + Vector3(0, 0, 1.6), to])
	var rumble := Sounds.at(drum, "drum_roll", Vector3.ZERO, -15.0, true)
	var move := func(k: float) -> void:
		var at := from.lerp(beside, minf(k * 4.0, 1.0))
		if k > 0.25:
			var p := (k - 0.25) / 0.75
			at = way[0].lerp(way[1], p).lerp(way[1].lerp(way[2], p), p)
		var ground := field.terrain.height_at(at.x, at.z) + FuelDepot.DRUM
		at.y = lerpf(from.y, ground, minf(k * 4.0, 1.0) ** 2) if k < 0.25 else ground
		var ahead := way[2] - way[0]
		drum.transform = Transform3D(Basis(Vector3.UP, atan2(-ahead.x, -ahead.z)) * Basis(Vector3.RIGHT, -k * 18.0) * Basis(Vector3.BACK, PI / 2), at)
		drum.translate_object_local(Vector3(0, -FuelDepot.DRUM_TALL * 0.5, 0))
	move.call(0.0)
	var tween := drum.create_tween()
	tween.tween_method(move, 0.0, 1.0, 2.2)
	tween.tween_callback(func() -> void:
		if is_instance_valid(rumble):
			rumble.stop()
		drum.queue_free()
		Sounds.at(field, "crate_drop", to, -10.0)
		done.call())


func _unload(delta: float, truck: Machine) -> void:
	var what := truck.freight
	var wait := float(truck.get_meta("unload", 0.0)) - delta
	if wait <= 0.0 and truck.cargo > 0 and int(yard.stock[what]) + int(truck.get_meta("flying", 0)) < yard.room():
		wait = UNLOAD if what == "scrap" else UNLOAD_DRUM
		truck.cargo -= 1
		truck.set_meta("flying", int(truck.get_meta("flying", 0)) + 1)
		var there := func() -> void:
			truck.set_meta("flying", int(truck.get_meta("flying", 0)) - 1)
			yard.give(what, 1)
		if what == "fuel":
			_roll_off(truck, there)
		else:
			_throw(truck.bed() + Vector3(0, 2.2, randf_range(-0.8, 0.8)), yard.pile_at["scrap"] + Vector3.UP * 0.5, there)
	truck.set_meta("unload", wait)


# --- the bulldozer ---

func _bulldozer(delta: float, dozer: Machine, mind: Dictionary) -> void:
	var from: Vector3 = places["push"][0]
	var to: Vector3 = places["push"][1]
	dozer.mood = "MOOD_PUSH"
	match mind["state"]:
		"":
			mind["state"] = "to_start"
			_set_off(dozer, PackedVector3Array([from]))
		"to_start":
			if dozer.travel(delta) and dozer.align(delta, from, PI):
				if dump + dozer.room() > DUMP_ROOM and has("work_truck"):
					dozer.mood = "MOOD_FULL"
				else:
					mind["state"] = "push"
					dozer.go(PackedVector3Array([to]))
		"push":
			scrape(delta, dozer)
			if dozer.travel(delta, 0.7):
				if has("work_truck"):
					_drop_at(dozer)
					mind["state"] = "back"
					dozer.go(PackedVector3Array([from]), true)
				else:
					mind["state"] = "haul"
					dozer.go(places["haul"])
		"back":
			if dozer.travel(delta, 2.0):
				mind["state"] = "to_start"
		"haul":
			if dozer.travel(delta, 0.9):
				if yard.is_full("scrap"):
					dozer.mood = "MOOD_FULL"
				else:
					_drop_at(dozer)
					if dozer.cargo == 0:
						mind["state"] = "turn"
						dozer.go(PackedVector3Array([dozer.position - dozer.ahead() * 0.9]), true)
		"turn":
			if dozer.travel(delta):
				mind["state"] = "home"
				dozer.go(places["home"])
		"home":
			dozer.mood = "MOOD_DRIVE"
			if dozer.travel(delta):
				mind["state"] = ""


## The blade takes along what it meets: scrap of the heap and pieces that lie about.
func scrape(delta: float, dozer: Machine) -> void:
	if dozer.speed < 0.2 or dozer.cargo >= dozer.room():
		return
	var tip := dozer.tip()
	for item: Dictionary in yard.loose.duplicate():
		if item["kind"] == "scrap" and Machine.flat_far(item["at"], tip) < 1.3 and dozer.cargo < dozer.room():
			yard.loose.erase(item)
			(item["node"] as Node3D).queue_free()
			dozer.cargo += 1
	if heap_far(tip) > 0.7:
		return
	var way := float(dozer.get_meta("scraped", 0.0)) + dozer.speed * delta
	if way > 0.5:
		way = 0.0
		dozer.cargo += 1
		field.effects.burst("dust", tip + Vector3.UP * 0.4, Vector3.UP, Yard.RUST)
		Sounds.at(field, "crate_drop", tip, -13.0)
	dozer.set_meta("scraped", way)


## The load stays where the blade leaves it: on the dump, on the pile of the base, or simply on the ground.
func _drop_at(dozer: Machine) -> void:
	var tip := dozer.tip() + dozer.ahead() * 0.3
	var pile: Vector3 = yard.pile_at["scrap"]
	if Machine.flat_far(tip, places["dump"]) < 2.6:
		var fits := mini(dozer.cargo, DUMP_ROOM - dump)
		dump += fits
		dozer.cargo -= fits
	elif Machine.flat_far(tip, pile) < 3.0:
		var fits := clampi(yard.room() - int(yard.stock["scrap"]), 0, dozer.cargo)
		dozer.cargo -= fits
		if fits > 0:
			yard.give("scrap", fits)
			Sounds.at(field, "crate_drop", pile, -3.0)
	else:
		for i in dozer.cargo:
			yard.drop("scrap", tip + Vector3((i % 3 - 1) * 0.7, 0, (i / 3) * 0.6).rotated(Vector3.UP, dozer.yaw), i * 1.3)
		dozer.cargo = 0
	_show()


# --- the crane ---

func crane_works() -> bool:
	var crane := find("crane") as Crane
	return crane != null and crane.crew != null and is_in_place(crane)


func _crane(delta: float, crane: Crane, mind: Dictionary) -> void:
	crane.mood = "MOOD_CRANE"
	match mind["state"]:
		"":
			if crane.held > 0 or Machine.flat_far(crane.position, places["crane"]) < 0.5:
				mind["state"] = "work"
			else:
				mind["state"] = "to_place"
				_set_off(crane, PackedVector3Array([places["crane"]]))
		"to_place":
			crane.mood = "MOOD_DRIVE"
			if crane.travel(delta) and crane.align(delta, places["crane"], 0.0):
				mind["state"] = "work"
		"work":
			if not crane.is_busy():
				_plan_grab(crane)
			crane.work(delta)


func is_in_place(crane: Machine) -> bool:
	return crane.there() and Machine.flat_far(crane.position, places["crane"]) < 0.5


## The player has driven the crane nearly to its place: it stops there.
func put_in_place(crane: Machine) -> void:
	if Machine.flat_far(crane.position, places["crane"]) < 1.2:
		crane.speed = 0.0
		crane.place_again(places["crane"], crane.yaw)


## A truck that stands within reach and has room, or null.
func _truck_to_load(crane: Crane) -> Machine:
	var truck := find("work_truck")
	if truck and absf(truck.speed) < 0.05 and truck.there() and truck.takes("scrap") and crane.reaches(truck.bed()):
		return truck
	return null


func _plan_grab(crane: Crane) -> void:
	var truck := _truck_to_load(crane)
	var into := Vector3.INF
	if truck:
		into = truck.bed() + Vector3(0, 2.0, 0)
	elif box < BOX_ROOM:
		into = places["box"] + Vector3(0, 1.4, 0)
	elif crane.held > 0:
		into = places["dump"]
	if into == Vector3.INF:
		return
	var from := edge_of_heap(crane.position)
	if truck and box > 0 and (box >= GRAB["dump"] or dump == 0):
		from = places["box"] + Vector3(0, 0.4 + 0.9 * box / BOX_ROOM, 0)
	elif dump > 0:
		from = places["dump"] + Vector3(0, 0.3 + 0.8 * dump / DUMP_ROOM, 0)
	crane.fetch(from, into)


## Where the grab bites into the heap: a little inside its edge on this side.
func edge_of_heap(from: Vector3) -> Vector3:
	var own: Vector3 = from - places["heap"]
	var k := Vector2(own.x / HEAP.x, own.z / HEAP.z).length()
	return places["heap"] + Vector3(own.x, 0, own.z) / k * 0.80 + Vector3(0, 0.9, 0)


## What is under a point: "box", "truck", "dump", "heap" or "".
func under(at: Vector3) -> String:
	var truck := find("work_truck")
	if truck and Machine.flat_far(truck.bed(), at) < 1.7:
		return "truck"
	if Machine.flat_far(places["box"], at) < 1.9:
		return "box"
	if Machine.flat_far(places["dump"], at) < 1.9:
		return "dump"
	return "heap" if heap_far(at) < 0.4 else ""


func _on_grab(at: Vector3, crane: Crane) -> void:
	var what := under(at)
	match what:
		"heap":
			crane.held = GRAB["heap"]
		"dump":
			crane.held = mini(dump, GRAB["dump"])
			dump -= crane.held
		"box":
			crane.held = mini(box, GRAB["box"])
			box -= crane.held
		"truck":
			var truck := find("work_truck")
			crane.held = mini(truck.cargo, GRAB["box"]) if truck.carries("scrap") else 0  # no juggling with drums
			truck.cargo -= crane.held
	_show()


func _on_open(at: Vector3, crane: Crane) -> void:
	var rest := crane.held
	crane.held = 0
	match under(at):
		"truck":
			var truck := find("work_truck")
			var fits := mini(rest, truck.room() - truck.cargo) if truck.takes("scrap") else 0
			if fits > 0:
				truck.put("scrap", fits)
			rest -= fits
		"box":
			var fits := mini(rest, BOX_ROOM - box)
			box += fits
			rest -= fits
		"dump":
			var fits := mini(rest, DUMP_ROOM - dump)
			dump += fits
			rest -= fits
		"heap":
			rest = 0
	# what did not fit falls beside it
	var spare := mini(rest, DUMP_ROOM - dump) if crane.reaches(places["dump"]) and Machine.flat_far(at, places["dump"]) < 6.5 else 0
	dump += spare
	for i in rest - spare:
		yard.drop("scrap", at + Vector3(0.6 * i - 0.8, 0, 1.2), i * 1.3)
	_show()


# --- the player ---

## What happens by itself around a machine that the player drives.
func _help_player(delta: float, one: Machine) -> void:
	match one.kind:
		"work_truck":
			if absf(one.speed) < 0.3 and Machine.flat_far(one.bed(), yard.pile_at[one.freight]) < (5.0 if one.freight == "scrap" else 8.0):
				_unload(delta, one)
		"bulldozer":
			scrape(delta, one)
			if one.speed < -0.2 and one.cargo > 0:
				_drop_at(one)


## One frame of the crane in the player's hands.
func operate(delta: float, crane: Crane, by: Vector2, trigger: bool) -> void:
	if crane.is_busy():
		crane.work(delta, false)
		return
	crane.steer(delta, by)
	if trigger:
		var at := crane.under()
		at.y = field.terrain.height_at(at.x, at.z)
		var what := under(at)
		if crane.held == 0:
			at.y += {"heap": 0.9, "dump": 0.3 + 0.8 * dump / DUMP_ROOM, "box": 0.4 + 0.9 * box / BOX_ROOM, "truck": 1.3}.get(what, 0.05)
		else:
			at.y += {"heap": 1.2, "dump": 0.8, "box": 1.4, "truck": 2.0}.get(what, 0.1)
		crane.dip(at)


## What somebody with empty hands can do here, or {}.
func what(at: Vector3) -> Dictionary:
	var truck := find("work_truck")
	var near := Machine.flat_far(at, places["dump"]) < 2.4
	if near and truck and absf(truck.speed) < 0.1 and truck.takes("scrap") and Machine.flat_far(truck.bed(), places["dump"]) < 5.5:
		return _offer("load", places["dump"])
	if near and dump > 0:
		return _offer("scoop", places["dump"])
	if heap_far(at) < 1.6:
		return _offer("rummage", edge_of_heap(at))
	return {}


func _offer(do: String, at: Vector3) -> Dictionary:
	return {"do": do, "target": null, "at": at, "hold": do != "scoop", "text": "USE_" + do.to_upper()}


func valid(job: Dictionary) -> bool:
	if job["do"] == "scoop":
		return dump > 0
	var truck := find("work_truck")
	return truck != null and truck.takes("scrap") and Machine.flat_far(truck.bed(), places["dump"]) < 5.5


## Loads the truck by hand, piece after piece, or takes one from the dump.
func act(man: PlayerSoldier, job: Dictionary, delta: float) -> bool:
	if job["do"] == "scoop":
		dump -= 1
		man.pick_up("scrap")
		_show()
		return true
	if man.toil(delta, "rummage", places["dump"]):
		Sounds.at(field, "crate_drop", man.position, -13.0)
		man.set_meta("pulls", int(man.get_meta("pulls", 0)) + 1)
		if int(man.get_meta("pulls")) >= PULLS["dump" if dump > 0 else "heap"]:
			man.set_meta("pulls", 0)
			dump = maxi(0, dump - 1)
			_show()
			var truck := find("work_truck")
			truck.put("scrap")
			_throw(man.position + Vector3.UP * 1.3, truck.bed() + Vector3.UP * 1.8)
	return not valid(job)
