class_name Yard
extends Node3D
## The rear base: piles of scrap and drums of fuel, places to get more, and plans of fortifications with all the work on them.
## Everybody works through the same offers: what() tells what can be done here, act() does it.

signal changed
## A building is finished.
signal raised(house: VoxelBuilding)
## A machine is put together.
signal assembled(machine: Machine)
## A machine gun stands behind its bags, or a mortar on its plate.
signal armed(gun: FieldGun)
## A gun or a tank leaves the factory.
signal made(thing: Node3D)

const KINDS: Array[String] = ["scrap", "fuel"]
const NAMES := {"scrap": "ITEM_SCRAP", "fuel": "ITEM_FUEL", "ammo": "ITEM_AMMO", "mg": "ITEM_MG", "mortar": "ITEM_MORTAR"}
## Pulls that free one piece of scrap from the heap (which never ends), strokes of the pump that
## fill a drum, and glugs that empty it into a machine.
const PULLS := 5
const PUMPS := 5
const GLUGS := 3
## Blows of the hammer that put one piece of scrap on a damaged tank.
const BLOWS := 5
## What can be planned. "need": pieces of "item"; "strokes": of work for each piece; "half": of its usual size.
## Long lines are made of such pieces, each a little stretched or shortened.
const PLANS := {
	"sandbags": {"name": "PLAN_SANDBAGS", "item": "scrap", "need": 2, "strokes": 6, "toil": "pat", "model": "sandbags_straight",
		"solid": "prop", "half": Vector3(1.0, 0.5, 0.23)},
	"wire": {"name": "PLAN_WIRE", "item": "scrap", "need": 2, "strokes": 5, "toil": "hammer", "model": "barbed_wire",
		"solid": "wire", "half": Vector3(1.0, 0.5, 0.35)},
	"trench": {"name": "PLAN_TRENCH", "item": "", "need": 0, "strokes": 0, "toil": "dig", "model": "",
		"solid": "", "half": Vector3(1.3, 0.5, 0.85)},
	# pits for big things, see Dugout
	"pit_mg": {"name": "PLAN_PIT_MG", "item": "", "need": 0, "strokes": 0, "toil": "dig", "model": "", "solid": "", "half": Vector3(1.6, 0.5, 1.6)},
	"pit_mortar": {"name": "PLAN_PIT_MORTAR", "item": "", "need": 0, "strokes": 0, "toil": "dig", "model": "", "solid": "", "half": Vector3(1.4, 0.5, 1.6)},
	"pit_gun": {"name": "PLAN_PIT_GUN", "item": "", "need": 0, "strokes": 0, "toil": "dig", "model": "", "solid": "", "half": Vector3(2.3, 0.5, 2.5)},
	"pit_tank": {"name": "PLAN_PIT_TANK", "item": "", "need": 0, "strokes": 0, "toil": "dig", "model": "", "solid": "", "half": Vector3(2.1, 0.5, 3.7)},
	# not built but pushed there by its crew
	"gun": {"name": "PLAN_GUN", "item": "", "need": 0, "strokes": 0, "toil": "", "model": "gun_carriage", "solid": "", "half": Vector3(1.0, 0.6, 1.5)},
	# "most": how many of them there may be
	"barracks": {"name": "PLAN_BARRACKS", "item": "scrap", "need": 12, "strokes": 3, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(2.0, 1.9, 3.1), "most": 6},
	"storehouse": {"name": "PLAN_STOREHOUSE", "item": "scrap", "need": 8, "strokes": 3, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(2.2, 1.9, 2.7), "most": 3},
	"workshop": {"name": "PLAN_WORKSHOP", "item": "scrap", "need": 14, "strokes": 3, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(3.4, 1.9, 2.6), "most": 1},
	"armoury": {"name": "PLAN_ARMOURY", "item": "scrap", "need": 16, "strokes": 3, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(3.5, 1.9, 3.3), "most": 1},
	"foreman_hut": {"name": "PLAN_FOREMAN_HUT", "item": "scrap", "need": 10, "strokes": 3, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(2.2, 1.9, 2.7), "most": 4},
	"factory": {"name": "PLAN_FACTORY", "item": "scrap", "need": 24, "strokes": 3, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(3.8, 2.4, 4.5), "most": 1},
	# of concrete: they stand also in front, on the cliffs or on flat ground
	"bunker": {"name": "PLAN_BUNKER", "item": "scrap", "need": 12, "strokes": 4, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(2.1, 1.25, 2.1), "most": 6},
	"gun_bunker": {"name": "PLAN_GUN_BUNKER", "item": "scrap", "need": 20, "strokes": 4, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(3.1, 1.45, 3.2), "most": 4},
	# a heavy gun looks for its place, once and for all
	"heavy_gun": {"name": "PLAN_HEAVY_GUN", "item": "", "need": 0, "strokes": 0, "toil": "", "model": "heavy_gun", "solid": "", "half": Vector3(2.1, 0.8, 2.1)},
	# made in the factory one after another, see Factory
	"make_gun": {"name": "PLAN_MAKE_GUN", "item": "scrap", "need": 12, "strokes": 4, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(1.0, 0.8, 1.6)},
	"make_heavy_gun": {"name": "PLAN_MAKE_HEAVY_GUN", "item": "scrap", "need": 20, "strokes": 4, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(1.4, 1.2, 1.8)},
	"medium_tank": {"name": "PLAN_MEDIUM_TANK", "item": "scrap", "need": 20, "strokes": 4, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(1.5, 1.35, 2.6)},
	"heavy_tank": {"name": "PLAN_HEAVY_TANK", "item": "scrap", "need": 36, "strokes": 4, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(1.75, 1.35, 3.0)},
	# put together in front of the workshop, see order()
	"work_truck": {"name": "PLAN_WORK_TRUCK", "item": "scrap", "need": 12, "strokes": 4, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(1.2, 1.1, 2.7)},
	"bulldozer": {"name": "PLAN_BULLDOZER", "item": "scrap", "need": 16, "strokes": 4, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(1.4, 1.1, 2.4)},
	"crane": {"name": "PLAN_CRANE", "item": "scrap", "need": 20, "strokes": 4, "toil": "hammer", "model": "", "solid": "",
		"half": Vector3(1.4, 1.3, 2.4)},
	# a machine gun behind bags: somebody carries the gun there from the armoury
	"nest": {"name": "PLAN_NEST", "item": "mg", "need": 1, "strokes": 10, "toil": "pat", "model": "sandbags_nest", "solid": "",
		"half": Vector3(1.3, 0.5, 1.2), "most": 6},
	# carried there from the armoury, too
	"mortar": {"name": "PLAN_MORTAR", "item": "mortar", "need": 1, "strokes": 6, "toil": "hammer", "model": "mortar_stand", "solid": "",
		"half": Vector3(0.75, 0.4, 0.8), "most": 3},
	# made at the benches of the armoury, see Armoury.order()
	"make_ammo": {"name": "PLAN_MAKE_AMMO", "item": "scrap", "need": 2, "strokes": 3, "toil": "hammer", "model": "", "solid": "", "half": BENCH},
	"make_smg": {"name": "PLAN_MAKE_SMG", "item": "scrap", "need": 4, "strokes": 3, "toil": "hammer", "model": "", "solid": "", "half": BENCH},
	"make_grenades": {"name": "PLAN_MAKE_GRENADES", "item": "scrap", "need": 2, "strokes": 3, "toil": "hammer", "model": "", "solid": "", "half": BENCH},
	"make_launcher": {"name": "PLAN_MAKE_LAUNCHER", "item": "scrap", "need": 6, "strokes": 3, "toil": "hammer", "model": "", "solid": "", "half": BENCH},
	"make_mg": {"name": "PLAN_MAKE_MG", "item": "scrap", "need": 8, "strokes": 3, "toil": "hammer", "model": "", "solid": "", "half": BENCH},
	"make_mortar": {"name": "PLAN_MAKE_MORTAR", "item": "scrap", "need": 8, "strokes": 3, "toil": "hammer", "model": "", "solid": "", "half": BENCH},
}
const BENCH := Vector3(0.6, 0.5, 0.35)
const MACHINES: Array[String] = ["work_truck", "bulldozer", "crane"]
const HOUSES: Array[String] = ["barracks", "storehouse", "workshop", "foreman_hut", "armoury", "factory", "bunker", "gun_bunker"]
## Where people stand behind the slits of the bunkers, in the space of the building (the slit is at +Z).
const SLITS := {"bunker": [Vector3(0, 0, 0.95), Vector3(-1.15, 0, 0.95), Vector3(1.15, 0, 0.95)], "gun_bunker": [Vector3(-1.85, 0, 1.75), Vector3(1.85, 0, 1.75)]}
## The place of the gun in the large one.
const GUN_HALL := Vector3(0, 0, 0.8)
## And a machine gun in a small one: it takes the place of the rifleman in the middle.
const NEST_HALL := Vector3(0, 0, 0.95)
## Guns that are pushed to their places.
const GUNS: Array[String] = ["gun", "heavy_gun"]
## Guns that somebody carries to their places.
const CARRIED: Array[String] = ["nest", "mortar"]
## How much of each kind there is room for, and how much more with every storehouse.
const ROOM := 20
const STOREHOUSE_ROOM := 20
## How much quicker everybody works with the tools of the workshop.
const WORKSHOP_PACE := 1.35
## How uneven the ground under a building may be; it is made level.
const HOUSE_SLOPE := 1.3
## The same for a machine on the assembly place.
const MACHINE_SLOPE := 0.9
## Less than this share of a building is only a ruin.
const RUIN := 0.55
## How uneven the ground under a gun may be.
const GUN_SLOPE := 0.55
## Blasts, measured by their craters, that a piece of a wall of bags can take.
const BAGS_STRENGTH := 2.2
## A trench: its floor, and towards the enemy a step to shoot from, over a bank that is low enough for it. Voxels, metres.
const TRENCH_DEPTH := 4
const STEP_DEPTH := 2
const BANK := 1
const BITE := 0.42
const FLOOR_ROWS: Array[float] = [0.05, 0.3]
const STEP_ROW := -0.6
const BANK_AT := -1.4
const BACK_AT := 1.1
## Blows of the hammer that board a piece of a trench once it is deep enough, and their share of the whole work.
const BOARDS := 3
const BOARDING := 0.2
const RUST := Color("8a5233")
const IRON := Color("7d858c")


## A fortification that somebody wants here.
class Plan:
	var kind := ""
	var at := Vector3.ZERO
	var yaw := 0.0
	var half := Vector3.ONE
	## The entry of Yard.lines that it is a part of, or {}.
	var line := {}
	var got := 0
	var strokes := 0
	var node: Node3D
	var ghost: Node3D
	var model: Node3D
	var label: Label3D
	## A building that grows.
	var site: BuildingSite
	## A machine that is being put together, and the place it takes up.
	var frame: Node3D
	var solid: Battlefield.Solid

	func data() -> Dictionary:
		return PLANS[kind]

	## Something people walk around instead of standing in it.
	func is_large() -> bool:
		return site != null or frame != null

	func to_own(point: Vector3) -> Vector3:
		return (point - at).rotated(Vector3.UP, -yaw)

	func far(point: Vector3) -> float:
		var p := to_own(point)
		return Vector2(maxf(absf(p.x) - half.x, 0.0), maxf(absf(p.z) - half.z, 0.0)).length()

	func lacks() -> int:
		return int(data()["need"]) - got

	## Whether there is work that needs no more material.
	func can_work() -> bool:
		return Yard.is_dug(kind) or strokes < got * int(data()["strokes"])


var field: Battlefield
var stock := {"scrap": 0, "fuel": 0, "ammo": 0, "smg": 0, "grenades": 0, "launcher": 0, "mg": 0, "mortar": 0}
var plans: Array[Plan] = []
## Fortifications as they were drawn, planned or finished: {"kind", "a", "b", "front": direction}.
var lines: Array[Dictionary] = []
## Things on the ground: {"kind", "node", "at"}.
var loose: Array[Dictionary] = []
var pile_at := {}
## Where one stands to pump.
var pump_at := Vector3.ZERO
## The depot around the pump: nothing is built there.
var depot_at := Vector3.ZERO
var depot: FuelDepot
## The guns: they are not in the way of their own ghosts.
var guns: Array[FieldGun] = []
## Our tanks.
var tanks: Array[Tank] = []
## The scrapyard.
var junk_at := Vector3.ZERO
var built := 0
## Something here was built with conjure().
var conjured := false
## Finished buildings of the base.
var houses: Array[VoxelBuilding] = []
## (point) -> whether no building may stand there: roads, and what has to stay in sight.
var keep_clear: Callable
## (point) -> whether no bunker may stand there, because it would close a road.
var closes_way: Callable
## (point) -> whether nothing at all may be built there: the ways of the machines.
var no_building: Callable
## The great scrapyard with its machines, or null.
var big: Scrapyard
## Guns and ammunition, or null where there is no fighting.
var arms: Armoury
## The factory, or null where there is none to be built.
var plant: Factory
## How people walk here.
var ways: PathMap
## Nobody attacks: there is time to mend tanks.
var calm := true
## Finished bags and wire: {"kind", "at", "yaw", "long", "solid"}. The foremen have them mended.
var works: Array[Dictionary] = []
## The look of what is only planned.
var _planned: StandardMaterial3D
## Boards in the trenches.
var lining: TrenchLining
## Pits and what they are for.
var dugouts: Dugout
var _piles := {}
var _signs := {}


func _init(on: Battlefield) -> void:
	field = on
	lining = TrenchLining.new(on)
	add_child(lining)
	dugouts = Dugout.new(on)
	add_child(dugouts)


## Piles for scrap and for fuel, the pump of the depot and the scrapyard.
func place(scrap: Vector3, fuel: Vector3, pump: Vector3, junk: Vector3) -> void:
	depot_at = pump
	pump_at = pump + FuelDepot.HANDLE
	junk_at = junk
	for kind in KINDS:
		var node := Node3D.new()
		pile_at[kind] = scrap if kind == "scrap" else fuel
		_piles[kind] = field.add_solid("prop", node, pile_at[kind], 0.0, Vector3(1.0, 0.45, 0.6))
		_signs[kind] = make_sign(node, Vector3(0, 1.45, 0))
		for i in 15:
			var item := make_item(kind)
			@warning_ignore("integer_division")
			var row := i / 5
			var spot := i % 5
			if kind == "scrap":
				item.position = Vector3(0.12 * (row % 2) - 0.06, 0.02 + row * 0.21, -0.48 + spot * 0.24)
				item.rotation.y = 0.13 * ((i * 7) % 5 - 2)
			else:  # upright: eight below in two rows, seven on top of them
				var place_ := i if i < 8 else i - 8
				item.position = Vector3(-0.72 + (place_ % 4) * 0.48 + (0.0 if i < 8 else 0.1), 0.0 if i < 8 else 0.66, -0.26 if place_ < 4 else 0.26)
				item.rotation.y = i * 1.9
			node.add_child(item)
	depot = FuelDepot.new(field, pump)
	add_child(depot)
	make_sign(self, junk + Vector3(0, 2.6, 0)).text = tr("SIGN_JUNK")
	field.add_solid("prop", _make_heap(), junk, 0.2, Vector3(1.9, 0.75, 1.35))
	_refresh()


static func make_item(kind: String) -> Node3D:
	if kind == "scrap":
		return _make_scrap()
	if kind == "mortar":
		var tube := Node3D.new()
		SoldierRig.load_model("mortar_tube", tube).transform = Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0.42, 0.1, 0))
		return tube
	if kind in ["ammo", "mg"]:
		var holder := Node3D.new()
		var model := SoldierRig.load_model("ammo_crate" if kind == "ammo" else "medium_machine_gun", holder)
		if kind == "mg":
			model.rotation.y = PI / 2
			model.position.y = 0.12
		return holder
	return FuelDepot.make_drum()


## A handful of it: a rusty girder, a bent sheet and a cog that surely belonged to something.
static func _make_scrap() -> Node3D:
	var s := LowPoly.new()
	for y: float in [0.03, 0.17]:
		s.box(Vector3(0, y, 0), Vector3(0.84, 0.03, 0.12), RUST)
	s.box(Vector3(0, 0.10, 0), Vector3(0.84, 0.12, 0.03), RUST.darkened(0.2))
	s.box(Vector3(-0.12, 0.13, 0.10), Vector3(0.42, 0.20, 0.02), IRON, Basis(Vector3.RIGHT, 0.25))
	s.prism(Vector3(0.22, 0.10, 0.07), 0.085, 0.085, 0.035, 8, Color("9c8a5a"), Basis(Vector3.RIGHT, PI / 2))
	var holder := Node3D.new()
	s.attach(holder)
	return holder


## The scrapyard: a hill of girders, sheets, drums and wheels with an old bicycle on top.
static func _make_heap() -> Node3D:
	var holder := Node3D.new()
	var s := LowPoly.new()
	s.prism(Vector3.ZERO, 1.75, 0.75, 0.95, 9, Color("4a4038"), Basis.IDENTITY, Vector2(1.0, 0.72))
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in 90:
		var angle := rng.randf() * TAU
		var far := sqrt(rng.randf())
		var at := Vector3(cos(angle) * far * 1.75, lerpf(1.02, 0.10, far * far), sin(angle) * far * 1.25)
		var turned := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, rng.randf_range(-0.7, 0.7))
		var color: Color = [RUST, IRON, RUST.darkened(0.25), Color("59646c"), Color("6b7143"), Color("8d7b52")][rng.randi() % 6]
		match i % 4:
			0:
				s.box(at, Vector3(rng.randf_range(0.8, 1.5), 0.10, 0.12), color, turned)
			1:
				s.box(at, Vector3(rng.randf_range(0.5, 0.9), 0.03, rng.randf_range(0.4, 0.7)), color, turned)
			2:
				s.prism(at, 0.20, 0.20, 0.10, 9, color, turned * Basis(Vector3.RIGHT, rng.randf_range(0.6, 1.6)))
			3:
				s.prism(at, 0.05, 0.05, rng.randf_range(0.6, 1.1), 6, color, turned * Basis(Vector3.RIGHT, rng.randf_range(0.5, 1.5)))
	s.attach(holder)
	for extra: Array in [["bicycle", Vector3(0.25, 0.95, 0.1), Vector3(0.9, 0.6, 0.25)], ["barrel", Vector3(-1.45, 0.25, 0.75), Vector3(1.4, 0.5, 0)],
			["jerrycan", Vector3(1.55, 0.05, 0.85), Vector3(0, 0.7, 0)]]:
		var node := SoldierRig.load_model(extra[0], holder)
		node.position = extra[1]
		node.rotation = extra[2]
	return holder


static func make_sign(parent: Node3D, at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 48
	label.outline_size = 14
	label.pixel_size = 0.0055
	label.modulate = Color("f7f0d6")
	label.position = at
	parent.add_child(label)
	return label


func _refresh() -> void:
	for kind in KINDS:
		var items := (_piles[kind] as Battlefield.Solid).node.get_children().filter(func(n: Node) -> bool: return not n is Label3D)
		for i in items.size():
			(items[i] as Node3D).visible = i < int(stock[kind])
		(_signs[kind] as Label3D).text = "%s: %d" % [tr(NAMES[kind]), stock[kind]] + ("/%d" % room())
	changed.emit()


func give(kind: String, count: int) -> void:
	stock[kind] = int(stock[kind]) + count
	_refresh()
	if arms:
		arms.refresh()


## How much of one kind the piles can hold.
func room() -> int:
	return ROOM + STOREHOUSE_ROOM * count_of("storehouse")


func is_full(kind: String) -> bool:
	return int(stock[kind]) >= (room() if kind in KINDS else Armoury.ROOM)


## Everything with a tank that a drum can fill.
func engines() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if big:
		out.append_array(big.machines)
	for one in tanks:
		if one.enlisted and not one.wrecked and one.leaving <= 0.0:
			out.append(one)
	return out


## Something beside this point whose tank has room for a drum, or null.
func to_refuel(at: Vector3) -> Node3D:
	for one in engines():
		if one.call("wants_fuel") and float(one.call("far", at)) < 1.5:
			return one
	return null


## Tanks that need new plates, while there is time for it.
func broken() -> Array[Tank]:
	return tanks.filter(func(t: Tank) -> bool: return calm and t.is_damaged() and t.leaving <= 0.0)


## Drums that should lie ready: a few for later, more with every machine.
func fuel_wanted() -> int:
	return mini(room(), 2 + 4 * (big.machines.size() if big else 0) + 2 * tanks.filter(func(t: Tank) -> bool: return t.enlisted).size())


## Buildings of a kind that are more than a ruin.
func count_of(kind: String) -> int:
	return houses.filter(func(h: VoxelBuilding) -> bool: return h.kind == kind and h.integrity() > RUIN).size()


## Whether one more of this kind may be planned.
func may(kind: String) -> bool:
	if kind in CARRIED:
		return guns.filter(func(g: FieldGun) -> bool: return g is GunNest if kind == "nest" else g is Mortar).size() \
				+ plans.filter(func(p: Plan) -> bool: return p.kind == kind).size() < int(PLANS[kind]["most"])
	return not PLANS[kind].has("most") or houses.filter(func(h: VoxelBuilding) -> bool:
				return h.kind == kind and (not kind in SLITS or h.integrity() > RUIN)).size() \
			+ plans.filter(func(p: Plan) -> bool: return p.kind == kind).size() < int(PLANS[kind]["most"])


## Things that stand in one place instead of making a line: the gun and buildings.
static func is_spot(kind: String) -> bool:
	return kind in GUNS or kind in CARRIED or kind in HOUSES or Dugout.is_pit(kind)


## Holes in the ground, which cost only sweat.
static func is_dug(kind: String) -> bool:
	return kind == "trench" or Dugout.is_pit(kind)


## Plans again what the enemy has torn down, as far as it still fits; returns how many pieces.
func mend() -> int:
	var count := 0
	for work: Dictionary in works.duplicate():
		var solid: Battlefield.Solid = work["solid"]
		if solid in field.solids and not solid.fallen:
			continue
		works.erase(work)
		if solid in field.solids:
			field.remove_solid(solid)
		if fits(work["kind"], work["at"], work["yaw"], work["long"]):
			add_plan(work["kind"], work["at"], work["yaw"], work["long"])
			count += 1
	lining.mend()
	dugouts.mend()
	return count


## Machines that can be ordered now: there is a workshop, and each of them exists only once. The crane loads the truck,
## so it comes after it.
func on_offer() -> Array[String]:
	var out: Array[String] = []
	if big and count_of("workshop") > 0:
		for kind in MACHINES:
			if not big.has(kind) and not plans.any(func(p: Plan) -> bool: return p.kind == kind) and (kind != "crane" or big.has("work_truck")):
				out.append(kind)
	return out


## Plans a machine on a free place by the workshop, best in front of it; null if there is none.
func order(kind: String) -> Plan:
	if not kind in on_offer():
		return null
	var shop: VoxelBuilding = houses.filter(func(h: VoxelBuilding) -> bool: return h.kind == "workshop")[0]
	var best := {}
	for far: float in [6.0, 7.0, 8.5, 10.0, 12.0]:
		for i in 16:
			var side := ((i + 1) / 2) * (1 if i % 2 else -1) * TAU / 16.0
			var at := shop.position + Vector3(0, 0, -far).rotated(Vector3.UP, shop.rotation.y + side)
			for turned: float in [PI / 2, 0.0]:
				var yaw := shop.rotation.y + side + turned
				if fits(kind, at, yaw):
					if big.can_leave(at):
						return add_plan(kind, at, yaw)
					if best.is_empty():
						best = {"at": at, "yaw": yaw}
	return null if best.is_empty() else add_plan(kind, best["at"], best["yaw"])


# --- plans ---

## Whether a fortification fits here.
func fits(kind: String, at: Vector3, yaw: float, long := 0.0) -> bool:
	var half: Vector3 = PLANS[kind]["half"]
	if long > 0.0:
		half.x = long * 0.5
	# ends may touch a neighbour, and trenches may even cross
	var reach := half.x - (0.0 if kind == "trench" else 0.35)
	var edge := field.terrain.reach() - 3.0
	if absf(at.x) > edge or absf(at.z) > edge or at.distance_to(depot_at) < FuelDepot.ROOM or at.distance_to(junk_at) < 3.8:
		return false
	var house := kind in HOUSES or kind in MACHINES
	if (kind in HOUSES or kind in CARRIED) and not may(kind) or guns.any(func(g: FieldGun) -> bool: return house and g.position.distance_to(at) < 5.0):
		return false
	if kind == "factory" and (plant == null or not plant.has_way_out(at, yaw)):
		return false
	if not dugouts.hall_at(kind, at).is_empty() and kind == "nest":
		return not has_nest(at)
	var middle := field.terrain.height_at(at.x, at.z)
	var slope := MACHINE_SLOPE if kind in MACHINES else HOUSE_SLOPE if house else GUN_SLOPE
	var wide := Vector2(half.x, half.z).length()
	var things := field.solids.duplicate()
	field.woods.near(at, wide + 1.0, things)
	var near := things.filter(func(s: Battlefield.Solid) -> bool:
		return Vector2(s.at.x - at.x, s.at.z - at.z).length() < wide + Vector2(s.half.x, s.half.z).length() + 0.2)
	for x: float in [-1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0] if house else [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for z: float in [-1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0] if house else [-1.0, 0.0, 1.0]:
			var p := at + Vector3(x * reach, 0, z * half.z).rotated(Vector3.UP, yaw)
			var ground := field.terrain.height_at(p.x, p.z)
			if dugouts.in_the_way(kind, p) or Dugout.is_pit(kind) and field.terrain.change_at(p.x, p.z) < -0.6:
				return false
			if field.blocked(p.x, p.z, ground) or field.is_deep(p.x, p.z):
				return false
			if plant and plant.in_the_way(p):
				return false
			if no_building.is_valid() and no_building.call(p):
				return false
			if (house or is_spot(kind)) and absf(ground - middle) > slope:
				return false
			var rule := closes_way if kind in SLITS else keep_clear
			if house and rule.is_valid() and rule.call(p):
				return false
			for solid: Battlefield.Solid in near:
				if kind in GUNS and guns.any(func(g: FieldGun) -> bool: return g.owns(solid)):
					continue
				if not solid.fallen and solid.holds(Vector3(p.x, solid.at.y + 0.1, p.z), 0.05):
					return false
			for plan in plans:
				if not (kind == "trench" and plan.kind == kind) and plan.far(p) < 0.05:
					return false
	return true


## Whether a machine gun stands or is planned in the bunker with this place.
func has_nest(at: Vector3) -> bool:
	return guns.any(func(g: FieldGun) -> bool: return g is GunNest and Machine.flat_far(g.position, at) < 0.3) \
			or plans.any(func(p: Plan) -> bool: return p.kind == "nest" and Machine.flat_far(p.at, at) < 0.3)


## A direction across the way from [param a] to [param b].
static func front_of(a: Vector3, b: Vector3, side: float) -> Vector3:
	var way := b - a
	return Vector3(way.z, 0, -way.x).normalized() * side


## Divides a line into pieces that people build one by one: {"at", "yaw" (the front is at -Z), "long"}.
static func pieces(kind: String, a: Vector3, b: Vector3, side: float) -> Array[Dictionary]:
	var way := Vector3(b.x - a.x, 0, b.z - a.z)
	var usual: float = Vector3(PLANS[kind]["half"]).x * 2.0
	if is_spot(kind):  # it stands at a and its front points to b
		if kind in SLITS:  # the door of a bunker is behind it
			way = -way
		return [{"at": a, "yaw": atan2(-way.x, -way.z), "long": usual}]
	var count := maxi(1, ceili(way.length() / usual - 0.25))
	var ahead := front_of(a, b, side)
	var out: Array[Dictionary] = []
	for i in count:
		out.append({"at": a + way * ((i + 0.5) / count), "yaw": atan2(-ahead.x, -ahead.z), "long": way.length() / count})
	return out


## Plans a whole line, piece after piece.
func add_line(kind: String, a: Vector3, b: Vector3, side: float) -> Dictionary:
	var line := {"kind": kind, "a": a, "b": b, "front": front_of(a, b, side)}
	lines.append(line)
	for piece in pieces(kind, a, b, side):
		add_plan(kind, piece["at"], piece["yaw"], piece["long"]).line = line
	changed.emit()
	return line


## Gives up what is not finished yet of a line.
func remove_line(plan: Plan) -> void:
	var line := plan.line
	var whole := lines.size() > 0 and not line.is_empty()
	for one: Plan in plans.duplicate():
		if one == plan or whole and is_same(one.line, line):
			remove_plan(one)
	if whole and not line.get("built", false):
		for i in lines.size():
			if is_same(lines[i], line):
				lines.remove_at(i)
				break
	changed.emit()


func add_plan(kind: String, at: Vector3, yaw: float, long := 0.0) -> Plan:
	var plan := Plan.new()
	plan.kind = kind
	plan.half = PLANS[kind]["half"]
	if long > 0.0:
		plan.half.x = long * 0.5
	plan.at = Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)
	var hall := dugouts.hall_at(kind, at) if kind == "nest" else {}
	if not hall.is_empty():
		plan.at.y = (hall["at"] as Vector3).y
	plan.yaw = yaw
	plan.node = Node3D.new()
	add_child(plan.node)
	plan.node.position = plan.at
	plan.node.rotation.y = yaw
	if _planned == null:
		_planned = ghost_look(Color(0.75, 0.92, 1.0, 0.32))
	if not kind in Armoury.MAKES:
		plan.ghost = make_ghost(kind)
		plan.node.add_child(plan.ghost)
		fit_ghost(plan.ghost, kind, plan.half.x * 2.0, _planned)
	if kind in HOUSES:
		plan.site = BuildingSite.new(kind)
		plan.node.add_child(plan.site)
	if kind in MACHINES:
		plan.frame = MachineRig.new(kind)
	elif kind in Factory.MAKES:
		plan.frame = Factory.frame(kind)
	if plan.frame:
		plan.node.add_child(plan.frame)
		plan.frame.call("mount", 0.0)
	if plan.data()["model"] != "":
		if hall.is_empty():
			plan.model = SoldierRig.load_model(plan.data()["model"], plan.node)
		else:
			plan.model = GunNest.block()
			plan.node.add_child(plan.model)
		plan.model.scale.x = plan.half.x / Vector3(plan.data()["half"]).x
	plan.label = make_sign(plan.node, Vector3(0, 3.4 if plan.is_large() else 1.5, 0))
	plans.append(plan)
	_show(plan)
	if kind in CARRIED and arms:
		arms.order_for_nests()
	return plan


## Takes a bunker down again. What it cost lies there for the next one, as far as it still stood.
func demolish(house: VoxelBuilding) -> void:
	for one: FieldGun in guns:
		if one is GunNest and (one as GunNest).house == house:
			field.remove_solid(one.solid)  # then it falls apart by itself
			drop("mg", house.to_global(Vector3(0, 0, 0.4)))
	for plan: Plan in plans.duplicate():
		if plan.kind == "nest" and Machine.flat_far(plan.at, house.position) < 1.5:
			remove_plan(plan)
	dugouts.halls = dugouts.halls.filter(func(hall: Dictionary) -> bool: return hall["house"] != house)
	houses.erase(house)
	field.buildings.erase(house)
	var count := roundi(int(PLANS[house.kind]["need"]) * house.integrity())
	for i in count:
		drop("scrap", house.position + Vector3(0.7 + 0.6 * (i % 3), 0, 0).rotated(Vector3.UP, TAU * i / count), i * 1.3)
	field.effects.burst("smoke", house.position + Vector3.UP, Vector3.UP, Color(0.75, 0.70, 0.62, 0.8))
	Sounds.at(field, "wall_collapse", house.position, -6.0)
	house.hide()
	house.queue_free()
	built += 1
	changed.emit()


## Gives up a plan; what was brought stays on the ground.
func remove_plan(plan: Plan) -> void:
	for i in plan.got:
		drop(plan.data()["item"], plan.at + Vector3(0.4 * i - 0.6, 0, 0.3).rotated(Vector3.UP, plan.yaw))
	plans.erase(plan)
	_clear_site(plan)
	plan.node.queue_free()
	if plan.kind in Armoury.MAKES:
		for other in arms.orders():
			_show(other)
	changed.emit()


func _clear_site(plan: Plan) -> void:
	if plan.site and plan.site.solid:
		field.solids.erase(plan.site.solid)
	if plan.solid:
		field.solids.erase(plan.solid)


static func ghost_look(color: Color, on_top := false) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.no_depth_test = on_top
	look.albedo_color = color
	return look


## The see-through picture of one piece of something to be built. A trench also shows its bank of soil in front
## and an arrow towards the enemy.
static func make_ghost(kind: String) -> Node3D:
	var holder := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	holder.add_child(body)
	if kind in HOUSES:
		body.add_child(VoxelBuilding.picture(kind))
		if kind in SLITS:
			_ghost_fire(holder, Vector3(PLANS[kind]["half"]).z)
		else:
			_ghost_arrow(holder, Vector3(PLANS[kind]["half"]).z + 1.2)
	elif kind in MACHINES:
		body.add_child(MachineRig.new(kind))
	elif kind in Factory.MAKES:
		body.add_child(Factory.frame(kind))
	elif PLANS[kind]["model"] != "":
		SoldierRig.load_model(PLANS[kind]["model"], body)
		if kind == "gun":
			SoldierRig.load_model("gun_barrel", body).position.y = 0.88
			_ghost_arrow(holder, 2.6)
		elif kind == "heavy_gun":
			_ghost_arrow(holder, 4.2)
		elif kind == "mortar":
			SoldierRig.load_model("mortar_tube", body).transform = Transform3D(Basis(Vector3.RIGHT, 1.0), Mortar.BALL)
			_ghost_arrow(holder, 1.6)
	elif Dugout.is_pit(kind):
		_ghost_pit(holder, body, kind)
	else:
		var half: Vector3 = PLANS[kind]["half"]
		_ghost_box(body, Vector3(half.x * 2.0, 0.24, 1.05), Vector3(0, 0.08, 0.18))
		_ghost_box(body, Vector3(half.x * 2.0, 0.40, 0.65), Vector3(0, 0.16, -0.68))  # the step
		var bank := _ghost_box(holder, Vector3(half.x * 2.0, 0.3, 0.6), Vector3(0, 0.2, BANK_AT))
		bank.name = "Bank"
		bank.material_override = ghost_look(Color(0.62, 0.42, 0.22, 0.7))
		_ghost_arrow(holder, 1.2)
	for mesh: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder


## The floor of a pit with the soil around it; it is open at the back.
static func _ghost_pit(holder: Node3D, body: Node3D, kind: String) -> void:
	var half: Vector3 = PLANS[kind]["half"]
	_ghost_box(body, Vector3(half.x * 2.0, 0.2, half.z * 2.0), Vector3(0, 0.1, 0))
	var soil := ghost_look(Color(0.62, 0.42, 0.22, 0.7))
	for x: float in [-1.0, 1.0]:
		_ghost_box(holder, Vector3(0.6, 0.4, half.z * 2.0), Vector3(x * (half.x + 0.4), 0.2, 0)).material_override = soil
	if int(Dugout.PITS[kind]["front"]) > 0:
		_ghost_box(holder, Vector3(half.x * 2.0 + 1.4, 0.3, 0.6), Vector3(0, 0.15, -half.z - 0.4)).material_override = soil
	_ghost_arrow(holder, half.z + 1.0)


## The field of fire before the slit of a bunker, in red, with a large arrow, and a green path at its door.
static func _ghost_fire(holder: Node3D, half_z: float) -> void:
	var fan := PackedVector3Array()
	for i in 8:
		for k in [i, i + 1]:
			fan.append(Vector3(0, 0.12, half_z) + Vector3(0, 0, 5.0).rotated(Vector3.UP, lerpf(-0.75, 0.75, k / 8.0)))
		fan.append(Vector3(0, 0.12, half_z))
	var arrow := PackedVector3Array()
	for p: Vector2 in [Vector2(0, 5.0), Vector2(1.1, 3.4), Vector2(-1.1, 3.4), Vector2(-0.4, 3.4), Vector2(0.4, 3.4), Vector2(0.4, 0.5),
			Vector2(-0.4, 3.4), Vector2(0.4, 0.5), Vector2(-0.4, 0.5)]:
		arrow.append(Vector3(p.x, 0.5, half_z + p.y))
	var path := PackedVector3Array()
	for p: Vector2 in [Vector2(0, 0.2), Vector2(0.7, 1.1), Vector2(-0.7, 1.1), Vector2(-0.3, 1.1), Vector2(0.3, 1.1), Vector2(0.3, 2.0),
			Vector2(-0.3, 1.1), Vector2(0.3, 2.0), Vector2(-0.3, 2.0)]:
		path.append(Vector3(p.x, 0.5, -half_z - p.y))
	for one: Array in [["Fan", fan, Color(1.0, 0.30, 0.16, 0.30)], ["Arrow", arrow, Color(1.0, 0.36, 0.18, 0.95)], ["Door", path, Color(0.55, 0.95, 0.45, 0.95)]]:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = one[1]
		var node := MeshInstance3D.new()
		node.name = one[0]
		node.mesh = ArrayMesh.new()
		(node.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		node.material_override = ghost_look(one[2], true)
		holder.add_child(node)


## A golden arrow towards the enemy that begins so many metres from the middle.
static func _ghost_arrow(holder: Node3D, from: float) -> void:
	var arrow := MeshInstance3D.new()
	arrow.name = "Arrow"
	var points := PackedVector3Array()
	for p: Vector2 in [Vector2(0, -2.6), Vector2(0.42, -1.95), Vector2(-0.42, -1.95), Vector2(-0.14, -1.95), Vector2(0.14, -1.95),
			Vector2(0.14, -0.9), Vector2(-0.14, -1.95), Vector2(0.14, -0.9), Vector2(-0.14, -0.9)]:
		points.append(Vector3(p.x, 0.5, p.y + 0.9 - from))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	arrow.mesh = mesh
	arrow.material_override = ghost_look(Color(1.0, 0.82, 0.35, 0.95), true)
	holder.add_child(arrow)


static func _ghost_box(parent: Node3D, size: Vector3, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.position = at
	parent.add_child(node)
	return node


## Stretches the picture of a piece to its length and colours it.
static func fit_ghost(ghost: Node3D, kind: String, long: float, look: StandardMaterial3D) -> void:
	var body: Node3D = ghost.get_node("Body")
	body.scale.x = long / (Vector3(PLANS[kind]["half"]).x * 2.0)
	if ghost.has_node("Bank"):
		(ghost.get_node("Bank") as Node3D).scale.x = body.scale.x
	if kind in HOUSES or kind in MACHINES or kind in Factory.MAKES:  # large ones need light and shade to have a shape
		if not look.has_meta("lit"):
			var lit: StandardMaterial3D = look.duplicate()
			lit.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			lit.cull_mode = BaseMaterial3D.CULL_BACK
			lit.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
			lit.albedo_color.a = minf(1.0, look.albedo_color.a * 1.5)
			look.set_meta("lit", lit)
		look = look.get_meta("lit")
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = look


func share(plan: Plan) -> float:
	if not is_dug(plan.kind):
		return float(plan.strokes) / (int(plan.data()["need"]) * int(plan.data()["strokes"]))
	return _dug(plan) * (1.0 - BOARDING) + BOARDING * plan.strokes / BOARDS


## How much of a trench or a pit is dug.
func _dug(plan: Plan) -> float:
	var deep := 0.0
	var all := 0.0
	for spot in _spots(plan):
		deep += clampf(-field.terrain.change_at(spot.x, spot.z), 0.0, spot.w * Terrain.VOXEL)
		all += spot.w * Terrain.VOXEL
	return deep / all


## Where to dig, and how deep (w, in voxels).
static func _trench_spots(plan: Plan) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var steps := maxi(1, ceili(plan.half.x * 2.0 / 0.45))
	for i in steps + 1:
		for z: float in FLOOR_ROWS + [STEP_ROW]:
			var at := plan.at + Vector3(lerpf(-plan.half.x, plan.half.x, float(i) / steps), 0, z).rotated(Vector3.UP, plan.yaw)
			out.append(Vector4(at.x, at.y, at.z, STEP_DEPTH if z == STEP_ROW else TRENCH_DEPTH))
	return out


static func _spots(plan: Plan) -> Array[Vector4]:
	return Dugout.spots(plan.kind, plan.at, plan.yaw, plan.half) if Dugout.is_pit(plan.kind) else _trench_spots(plan)


static func _bite(plan: Plan) -> float:
	return Dugout.BITE if Dugout.is_pit(plan.kind) else BITE


## The place that somebody who stands here should dig next: not far from him, and not yet deep. INF if it is done.
func next_spot(plan: Plan, from: Vector3) -> Vector4:
	var best := Vector4.INF
	var least := 1000.0
	for spot in _spots(plan):
		var deep := -field.terrain.change_at(spot.x, spot.z) / (spot.w * Terrain.VOXEL)
		if deep >= 0.999:
			continue
		deep += Machine.flat_far(_at(spot), from) * (0.4 if Dugout.is_pit(plan.kind) else 0.01)
		if deep < least:
			least = deep
			best = spot
	return best


static func _at(spot: Vector4) -> Vector3:
	return Vector3(spot.x, spot.y, spot.z)


## The soil lands in front as a low bank; what is too much for it goes behind.
func _throw_out(plan: Plan, spot: Vector4, dug: int) -> void:
	if Dugout.is_pit(plan.kind):
		for rim in Dugout.rims(plan.kind, plan.at, plan.yaw, plan.half, _at(spot)):
			if _free_of_trenches(rim["at"], plan.line):
				@warning_ignore("integer_division")
				field.terrain.pile(rim["at"], 0.6, maxi(1, dug / 3), rim["most"])
		return
	for z: float in [BANK_AT, BACK_AT]:
		var rim := plan.at + Vector3(plan.to_own(_at(spot)).x, 0, z).rotated(Vector3.UP, plan.yaw)
		if _free_of_trenches(rim, plan.line):
			@warning_ignore("integer_division")
			field.terrain.pile(rim, 0.4, dug / 2 if z == BANK_AT else dug / 4, BANK)


func _show(plan: Plan) -> void:
	var done := share(plan)
	var need: int = plan.data()["need"]
	if need > 0 and plan.lacks() > 0:
		plan.label.text = "%s %d/%d" % [tr(NAMES[plan.data()["item"]]), plan.got, need]
	else:
		plan.label.text = "%d%%" % roundi(done * 100.0)
	if plan.kind in Armoury.MAKES:
		plan.label.text = tr(plan.data()["name"]) + "\n" + plan.label.text
		plan.label.visible = arms.is_next(plan)
	if plan.site:
		plan.label.text = tr(plan.data()["name"]) + "\n" + plan.label.text
		_grow(plan, done)
	if plan.frame:
		plan.label.text = tr(plan.data()["name"]) + "\n" + plan.label.text
		if plan.strokes > 0 and plan.solid == null:
			plan.ghost.hide()
			plan.solid = field.add_solid("site", Node3D.new(), plan.at, plan.yaw, plan.half - Vector3(0.1, 0, 0.1))
		plan.frame.call("mount", done)
	if Dugout.is_pit(plan.kind) and done > 0.02:
		plan.ghost.hide()  # the hole speaks for itself
	if plan.model:
		# it grows out of the ground row by row
		plan.model.visible = plan.strokes > 0
		plan.model.position.y = -(1.0 - done) * plan.half.y * 2.0
	if done >= 0.999:
		_finish(plan)
	changed.emit()


## The first hammer blow levels the ground and closes the site for passers-by.
func _grow(plan: Plan, done: float) -> void:
	if plan.strokes == 0:
		return
	if plan.site.solid == null:
		var room := plan.half + Vector3(0.6, 0, 0.6)
		plan.at.y = roundf(plan.at.y / Terrain.VOXEL) * Terrain.VOXEL
		field.terrain.level(plan.at, room, plan.yaw, plan.at.y)
		plan.node.position = plan.at
		plan.ghost.hide()
		plan.site.solid = field.add_solid("site", plan.site, plan.at, plan.yaw, Vector3(plan.half.x, 1.0, plan.half.z))
		plan.site.transform = Transform3D.IDENTITY
	plan.site.grow(done)


## For testing (the switch in the pause): the oldest plan is there at once, without material or work.
## [param people]: everybody who may stand in the way.
func conjure(people: Array[PlayerSoldier]) -> void:
	if plans.is_empty():
		return
	conjured = true
	var plan := plans[0]
	if is_dug(plan.kind):
		for spot in _spots(plan):
			_throw_out(plan, spot, field.terrain.dig(_at(spot), _bite(plan), int(spot.w)))
		_finish(plan)
		changed.emit()
		return
	plan.got = plan.data()["need"]
	if plan.is_large():
		# the first blow closes the site, so that nobody is walled in
		plan.strokes = 1
		_show(plan)
		for man in people:
			if plan.far(man.position) < 0.5:
				man.position = field.push_out(man.position, 0.6)
				man.position.y = field.terrain.height_at(man.position.x, man.position.z)
	plan.strokes = plan.got * int(plan.data()["strokes"])
	_show(plan)


func _finish(plan: Plan) -> void:
	plans.erase(plan)
	built += 1
	if not plan.line.is_empty():
		plan.line["built"] = true
	if plan.kind == "trench":
		_tidy(plan)
		lining.board(plan.at, plan.yaw, plan.half.x)
	if Dugout.is_pit(plan.kind):
		_tidy(plan)
		dugouts.square(plan.kind, plan.at, plan.yaw, plan.half)
		dugouts.add(plan.kind, plan.at, plan.yaw, plan.half)
	if plan.kind == "nest":
		_place_nest(plan)
	elif plan.kind == "mortar":
		var mortar := Mortar.new(field)
		mortar.place(plan.at, plan.yaw)
		guns.append(mortar)
		armed.emit(mortar)
	elif plan.model:
		var node := plan.model
		plan.node.remove_child(node)
		var solid := field.add_solid(plan.data()["solid"], node, plan.at, plan.yaw, plan.half)
		if plan.kind == "sandbags":
			solid.strength = BAGS_STRENGTH
		works.append({"kind": plan.kind, "at": plan.at, "yaw": plan.yaw, "long": plan.half.x * 2.0, "solid": solid})
	if plan.kind in Armoury.MAKES:
		arms.finish(plan)
		for other in arms.orders():
			_show(other)
	if plan.site:
		_clear_site(plan)
		var house := field.add_building(plan.kind, plan.at, plan.yaw)
		houses.append(house)
		field.effects.burst("smoke", plan.at + Vector3.UP, Vector3.UP, Color(0.75, 0.70, 0.62, 0.7))
		_refresh()
		if plan.kind == "gun_bunker":
			dugouts.halls.append({"kind": "gun_bunker", "at": house.to_global(GUN_HALL), "yaw": wrapf(plan.yaw + PI, -PI, PI), "house": house, "takes": "gun"})
		elif plan.kind == "bunker":
			dugouts.halls.append({"kind": "bunker", "at": house.to_global(NEST_HALL), "yaw": wrapf(plan.yaw + PI, -PI, PI), "house": house, "takes": "nest"})
		if plan.kind == "armoury" and arms:
			arms.open(house)
		if plan.kind == "factory" and plant:
			plant.open(house)
		raised.emit(house)
	if plan.frame:
		field.remove_solid(plan.solid)
		plan.solid = null
		field.effects.burst("smoke", plan.at + Vector3.UP, Vector3.UP, Color(0.45, 0.43, 0.40, 0.7))
		if plan.kind in Factory.MAKES:
			plant.finish(plan)
		else:
			assembled.emit(big.add(plan.kind, plan.at, plan.yaw))
	plan.node.queue_free()
	Sounds.at(field, "crate_drop", plan.at, -4.0)


## The odd columns left between the bites of the shovel.
func _tidy(plan: Plan) -> void:
	for spot in _spots(plan):
		for i in Terrain.DEEPEST + Terrain.HIGHEST:
			var dug := field.terrain.dig(_at(spot), _bite(plan), int(spot.w))
			if dug == 0:
				break
			_throw_out(plan, spot, dug)


func _place_nest(plan: Plan) -> void:
	var nest := GunNest.new(field)
	var hall := dugouts.hall_at("nest", plan.at)
	if not hall.is_empty():
		nest.house = hall["house"]
	nest.place(plan.at, plan.yaw)
	guns.append(nest)
	if nest.house == null:
		works.append({"kind": plan.kind, "at": plan.at, "yaw": plan.yaw, "long": 0.0, "solid": nest.solid})
	nest.lost.connect(func(one: GunNest) -> void: guns.erase(one))
	armed.emit(nest)


## A thing for the armoury waits until its bench is free.
func is_next(plan: Plan) -> bool:
	return not plan.kind in Armoury.MAKES or arms.is_next(plan)


# --- things on the ground ---

func drop(kind: String, at: Vector3, yaw := 0.0) -> void:
	if kind == "ammo" and arms:
		arms.open_box(at)
		return
	var node := make_item(kind)
	add_child(node)
	var edge := field.terrain.reach() - 2.5
	at = at.clamp(Vector3(-edge, at.y, -edge), Vector3(edge, at.y, edge))
	node.position = Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)
	node.rotation.y = yaw
	loose.append({"kind": kind, "node": node, "at": node.position})
	changed.emit()


# --- work ---

## The best thing that someone with [param cargo] in his arms can do at this place, or {}:
## {"do", "at", "target", "hold": work that takes a while, "text": key of its name}.
func what(at: Vector3, cargo: String, man: PlayerSoldier = null) -> Dictionary:
	if cargo != "":
		for plan in plans:
			if plan.data()["item"] == cargo and plan.lacks() > 0 and plan.far(at) < 1.7:
				return offer("deliver", plan)
		if cargo == "scrap":
			for one in broken():
				if one.far(at) < 1.5:
					return offer("repair", one)
		if cargo == "fuel" and big:
			var dry := to_refuel(at)
			if dry:
				dry.set("waits", 0.5)
				return offer("refuel", dry)
		if _pile_far(cargo, at) < 1.5 and not is_full(cargo):
			return offer("store", cargo)
		if cargo == "fuel" and big and big.to_stow(at):
			return offer("stow", big.to_stow(at))
		return offer("drop", null)
	var best := {}
	var nearest := 1.5
	for item in loose:
		var far := at.distance_to(item["at"])
		if far < nearest:
			nearest = far
			best = offer("pick", item)
	if not best.is_empty():
		return best
	nearest = 1.5
	for plan in plans:
		if plan.can_work() and plan.far(at) < nearest and is_next(plan):
			nearest = plan.far(at)
			best = offer("build", plan)
	if not best.is_empty():
		return best
	if big and not big.what(at).is_empty():
		return big.what(at)
	if arms and man and arms.is_open():
		if _pile_far("smg", at) < 0.9 and arms.gift_for(man) != "":
			return offer("arm", arms.gift_for(man))
		for kind: String in ["ammo", "mg", "mortar"]:
			if arms.spare(kind) > 0 and _pile_far(kind, at) < 0.9:
				return offer("take", kind)
	if junk_far(at) < 1.3:
		return offer("rummage", null)
	if Vector2(at.x - pump_at.x, at.z - pump_at.z).length() < 1.7:
		return offer("pump", null)
	for kind in KINDS:
		if int(stock[kind]) > 0 and _pile_far(kind, at) < 1.3:
			return offer("take", kind)
	return {}


func offer(do: String, target: Variant) -> Dictionary:
	var at := pump_at
	match do:
		"deliver", "build":
			at = target.at
		"store", "take", "arm", "disarm":
			at = pile_at[target]
		"supply":
			at = target
		"pick":
			at = target["at"]
		"refuel":
			at = big.meeting(target) if target is Machine else target.position
		"repair":
			at = target.position
		"stow":
			at = target.position
		"rummage":
			at = junk_at
	return {"do": do, "target": target, "at": at, "hold": do in ["build", "rummage", "pump", "refuel", "repair"], "text": Armoury.USES[target] if do == "arm" else "USE_TAKE_AMMO" if do == "take" and str(target) == "ammo" else "USE_" + do.to_upper()}


func _pile_far(kind: String, at: Vector3) -> float:
	if not kind in KINDS:
		return maxf(0.0, Vector2(at.x - pile_at[kind].x, at.z - pile_at[kind].z).length() - 0.9) if pile_at.has(kind) else 1000.0
	var p := (_piles[kind] as Battlefield.Solid).to_own(at)
	return Vector2(maxf(absf(p.x) - 1.0, 0.0), maxf(absf(p.z) - 0.6, 0.0)).length()


## Metres to the edge of the heap of scrap.
func junk_far(at: Vector3) -> float:
	return maxf(0.0, Vector2((at.x - junk_at.x) / 1.35, at.z - junk_at.z).length() - 1.45)


## Whether the thing still makes sense: others may have been quicker.
func valid(job: Dictionary, cargo: String) -> bool:
	match job["do"]:
		"load", "scoop":
			return cargo == "" and big.valid(job)
		"deliver":
			return job["target"] in plans and job["target"].lacks() > 0 and cargo == job["target"].data()["item"]
		"build":
			return cargo == "" and job["target"] in plans and job["target"].can_work()
		"store":
			return cargo == job["target"] and not is_full(cargo)
		"take":
			return cargo == "" and int(stock[job["target"]]) > 0
		"pick":
			return cargo == "" and job["target"] in loose
		"arm":
			return cargo == "" and int(stock[job["target"]]) > 0
		"disarm":
			return cargo == ""
		"supply":
			return cargo == "ammo"
		"refuel":
			return cargo == "fuel" and is_instance_valid(job["target"]) and bool(job["target"].wants_fuel())
		"repair":
			return cargo == "scrap" and calm and is_instance_valid(job["target"]) and (job["target"] as Tank).is_damaged()
		"stow":
			return cargo == "fuel" and (job["target"] as Machine).takes("fuel")
	return cargo == "" if job["do"] in ["pump", "rummage"] else cargo != ""


## One frame of a job by a man who stands at it. True once it is done (or there is nothing left to do).
func act(man: PlayerSoldier, job: Dictionary, delta: float) -> bool:
	if not valid(job, man.cargo):
		return true
	var target: Variant = job["target"]
	delta *= WORKSHOP_PACE if count_of("workshop") > 0 else 1.0
	match job["do"]:
		"load", "scoop":
			return big.act(man, job, delta)
		"deliver":
			man.put_down()
			target.got += 1
			Sounds.at(field, "crate_drop", target.at, -5.0)
			_show(target)
		"refuel":
			var one: Node3D = target
			one.set("waits", 0.5)
			if man.toil(delta, "refuel", one.position):
				Sounds.at(field, "pump", man.position, -10.0)
				man.set_meta("glugs", int(man.get_meta("glugs", 0)) + 1)
				if int(man.get_meta("glugs")) >= GLUGS:
					man.set_meta("glugs", 0)
					man.put_down()
					one.call("refuel")
					changed.emit()
					return true
			return false
		"repair":
			var hurt: Tank = target
			hurt.waits = 0.5
			if man.toil(delta, "hammer", hurt.position):
				Sounds.at(field, "hammer", man.position, -6.0)
				field.effects.burst("dust", man.to_global(Vector3(0, 1.1, -0.8)), Vector3.UP, Color("ffd27a"))
				man.set_meta("blows", int(man.get_meta("blows", 0)) + 1)
				if int(man.get_meta("blows")) >= BLOWS:
					man.set_meta("blows", 0)
					man.put_down()
					hurt.patch()
					changed.emit()
					return true
			return false
		"stow":
			big.stow(man, target)
		"store":
			give(man.put_down(), 1)
			Sounds.at(field, "crate_drop", job["at"], -7.0)
		"drop":
			drop(man.put_down(), man.to_global(Vector3(0, 0, -0.6)), man.rotation.y)
			Sounds.at(field, "sandbag", man.position, -9.0)
		"arm":
			give(target, -1)
			man.equip(target)
			Sounds.at(field, "rifle_bolt", man.position, -4.0)
		"disarm":
			man.unequip(target)
			give(target, 1)
			Sounds.at(field, "rifle_bolt", man.position, -8.0)
		"supply":
			man.put_down()
			arms.open_box(man.to_global(Vector3(0, 0, -0.5)))
		"take":
			give(target, -1)
			man.pick_up(target)
			Sounds.at(field, "sandbag", job["at"], -11.0)
		"pick":
			loose.erase(target)
			(target["node"] as Node3D).queue_free()
			man.pick_up(target["kind"])
			Sounds.at(field, "sandbag", job["at"], -11.0)
		"pump":
			var full := man.toil(delta, "pump", depot_at)
			depot.press(man.pressed())
			if full:
				Sounds.at(field, "pump", man.position, -7.0)
				man.set_meta("pumps", int(man.get_meta("pumps", 0)) + 1)
				if int(man.get_meta("pumps")) >= PUMPS:
					man.set_meta("pumps", 0)
					man.pick_up("fuel")
					return true
			return false
		"rummage":
			if man.toil(delta, "rummage", job["at"]):
				Sounds.at(field, "crate_drop", man.position, -13.0)
				field.effects.burst("dust", man.to_global(Vector3(0, 0.8, -0.8)), Vector3.UP, RUST)
				man.set_meta("pulls", int(man.get_meta("pulls", 0)) + 1)
				if int(man.get_meta("pulls")) >= PULLS:
					man.set_meta("pulls", 0)
					man.pick_up("scrap")
					return true
			return false
		"build":
			return _build(man, target, delta)
	return true


func _build(man: PlayerSoldier, plan: Plan, delta: float) -> bool:
	var toil: String = plan.data()["toil"]
	if not is_dug(plan.kind):
		var side := plan.to_own(man.position)
		var deep := plan.half.z - 0.2 if plan.is_large() else 0.0
		var spot := plan.at + Vector3(clampf(side.x, 0.2 - plan.half.x, plan.half.x - 0.2), 0, clampf(side.z, -deep, deep)).rotated(Vector3.UP, plan.yaw)
		if man.toil(delta, toil, spot):
			plan.strokes += 1
			Sounds.at(field, "hammer" if toil == "hammer" else "sandbag", spot, -7.0)
			_show(plan)
		return not valid(offer("build", plan), "")
	if _dug(plan) >= 0.999:  # deep enough: now the boards
		var wall := plan.at + Vector3(lerpf(-plan.half.x, plan.half.x, (plan.strokes + 0.5) / BOARDS), 0,
				0.8 if plan.strokes % 2 else -1.1).rotated(Vector3.UP, plan.yaw)
		if Dugout.is_pit(plan.kind):  # they stand in it: the nearest wall
			var own := plan.to_own(man.position)
			wall = plan.at + Vector3(plan.half.x * (1.0 if own.x > 0.0 else -1.0), 0, clampf(own.z, -plan.half.z, plan.half.z)).rotated(Vector3.UP, plan.yaw)
		if man.toil(delta, "hammer", wall):
			if plan.strokes == 0:
				_tidy(plan)
			plan.strokes += 1
			if plan.kind == "trench":
				lining.board(plan.at, plan.yaw, plan.half.x, minf(0.999, float(plan.strokes) / BOARDS))
			Sounds.at(field, "hammer", wall, -7.0)
			_show(plan)
		return not plan in plans
	# the shallowest place first
	var here := next_spot(plan, man.position)
	var at := _at(here)
	if man.toil(delta, toil, at):
		_throw_out(plan, here, field.terrain.dig(at, _bite(plan), int(here.w)))
		Sounds.at(field, ["dig_a", "dig_b"][randi() % 2], at, -5.0)
		var front := Vector3(0, 0, -1).rotated(Vector3.UP, plan.yaw)
		field.effects.burst("dirt", man.position + Vector3.UP, front + Vector3.UP)
		_show(plan)
	return not plan in plans


## Whether soil may land here without filling another trench.
func _free_of_trenches(at: Vector3, own: Dictionary) -> bool:
	at.y = 0.0
	if dugouts.pits.any(func(pit: Dictionary) -> bool: return Dugout.far(pit, at) < 0.3) \
			or plans.any(func(p: Plan) -> bool: return Dugout.is_pit(p.kind) and p.far(at) < 0.3):
		return false
	for line in lines:
		if line["kind"] == "trench" and not is_same(line, own) \
				and Geometry3D.get_closest_point_to_segment(at, line["a"], line["b"]).distance_to(at) < 1.3:
			return false
	return true
