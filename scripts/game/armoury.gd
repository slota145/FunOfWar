class_name Armoury
extends Node3D
## Guns and ammunition: the rack and the crates in front of the armoury, the work at its two benches (as plans of the
## yard, so people treat it like any other building work), and the open crates on the line from which pouches are filled.

## What the rack keeps, and what can be made.
const WARES: Array[String] = ["ammo", "smg", "grenades", "launcher", "mg", "mortar"]
## What a man can wear.
const GEAR: Array[String] = ["smg", "launcher", "grenades"]
const USES := {"smg": "USE_ARM_SMG", "launcher": "USE_ARM_LAUNCHER", "grenades": "USE_ARM_GRENADES"}
const MAKES: Array[String] = ["make_ammo", "make_smg", "make_grenades", "make_launcher", "make_mg", "make_mortar"]
const MODELS := {"ammo": "ammo_crate", "smg": "submachine_gun", "grenades": "grenade", "launcher": "rocket_launcher", "mg": "medium_machine_gun", "mortar": "mortar_tube"}
const ROOM := 12
const QUEUE := 8
## Crates that come out of one order.
const CRATES := 2
## In the armoury's own space; its door faces -Z.
const BENCHES: Array[Vector3] = [Vector3(-1.75, 0, -2.75), Vector3(1.75, 0, -2.75)]
const RACK := Vector3(-2.95, 0, 0.3)
const PILE := Vector3(3.1, 0, 0.3)
const BENCH_TOP := 0.95
## Pouches in one crate, how far one reaches to it, and when somebody bothers to.
const CRATE := 8.0
const REACH := 6.5
const LOW := 0.55
## Whoever has no crate this near wants one.
const NEAR := 6.0
const BOXES := 10
## What a full load of the big guns takes out of a crate.
const GUN_LOAD := 3.0

var yard: Yard
var field: Battlefield
var house: VoxelBuilding
## Open crates on the field: {"at", "node", "left": pouches}.
var boxes: Array[Dictionary] = []
## Places where a crate is missing, the neediest first.
var wanted: Array[Vector3] = []
## Things on the rack that somebody is on his way to fetch: kind -> how many.
var kept := {}
var _look := 0.0
var _shown := {}
var _signs := {}
## For each bench: kind -> the thing that is being made.
var _on_bench: Array[Dictionary] = []


func _init(on: Yard) -> void:
	yard = on
	field = on.field


static func made_of(kind: String) -> String:
	return kind.trim_prefix("make_")


func is_open() -> bool:
	return house != null and house.integrity() > Yard.RUIN


## The house stands: its rack and crates are in front of it.
func open(at: VoxelBuilding) -> void:
	house = at
	position = at.position
	rotation.y = at.rotation.y
	var rack := _make_rack()
	field.add_solid("prop", rack, _ground(RACK), rotation.y + PI / 2, Vector3(0.95, 0.5, 0.22))
	_signs["rack"] = Yard.make_sign(rack, Vector3(0, 1.75, 0))
	var pile := Node3D.new()
	field.add_solid("prop", pile, _ground(PILE), rotation.y, Vector3(0.45, 0.4, 0.75))
	_signs["ammo"] = Yard.make_sign(pile, Vector3(0, 1.35, 0))
	for i in 8:
		var crate := SoldierRig.load_model("ammo_crate", pile)
		@warning_ignore("integer_division")
		crate.position = Vector3(0, 0.33 * (i / 3 if i < 6 else 2), -0.48 + 0.48 * (i % 3) if i < 6 else -0.25 + 0.5 * (i - 6))
		crate.rotation.y = 0.06 * ((i * 5) % 3 - 1)
		_shown.get_or_add("ammo", []).append(crate)
	for place in BENCHES:
		var things := {}
		for kind in WARES:
			var thing := SoldierRig.load_model(MODELS[kind], self)
			thing.position = Vector3(place.x, BENCH_TOP + 0.06 + (0.12 if kind == "mg" else 0.05 if kind == "mortar" else 0.0), place.z)
			if kind != "ammo":
				thing.rotation = Vector3(0, PI / 2, 0 if kind in ["mg", "mortar", "grenades"] else PI / 2)
			thing.hide()
			things[kind] = thing
		_on_bench.append(things)
	for kind in WARES:
		yard.pile_at[kind] = _ground(PILE if kind == "ammo" else RACK)
	refresh()


func _ground(own: Vector3) -> Vector3:
	var at := house.to_global(own)
	return Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)


## A stand of planks with places for everything that is not a crate.
func _make_rack() -> Node3D:
	var holder := Node3D.new()
	var s := LowPoly.new()
	var wood := Color("8d6b45")
	for x: float in [-0.92, 0.92]:
		s.box(Vector3(x, 0.62, 0.05), Vector3(0.08, 1.24, 0.08), wood.darkened(0.2))
		s.box(Vector3(x, 0.04, 0), Vector3(0.10, 0.08, 0.5), wood.darkened(0.25))
	for y: float in [0.22, 0.86, 1.2]:
		s.box(Vector3(0, y, 0.05), Vector3(1.9, 0.07, 0.10), wood)
	s.box(Vector3(0, 0.16, -0.10), Vector3(1.84, 0.05, 0.34), wood.lightened(0.08))
	s.attach(holder)
	# standing on their stocks, leaning on the upper board
	for i in 4:
		_hang(holder, "smg", "submachine_gun", Vector3(-0.78 + i * 0.15, 0.55, -0.08), Vector3(PI / 2 - 0.14, 0, 0))
	for i in 2:
		_hang(holder, "launcher", "rocket_launcher", Vector3(-0.05 + i * 0.22, 0.84, -0.06), Vector3(PI / 2 - 0.10, 0, 0))
	for i in 2:
		_hang(holder, "mg", "medium_machine_gun", Vector3(0.45, 1.05 - i * 0.42, -0.10), Vector3(0, PI / 2, 0))
	for i in 2:
		_hang(holder, "mortar", "mortar_tube", Vector3(0.94 + i * 0.16, 0.06, -0.12), Vector3(PI / 2 - 0.12, 0, 0))
	for i in 5:
		_hang(holder, "grenades", "grenade", Vector3(0.22 + i * 0.13, 0.25, -0.16), Vector3(0, i * 0.7, 0))
	return holder


func _hang(on: Node3D, kind: String, model: String, at: Vector3, turned: Vector3) -> void:
	var node := SoldierRig.load_model(model, on)
	node.position = at
	node.rotation = turned
	_shown.get_or_add(kind, []).append(node)


func refresh() -> void:
	for kind: String in _shown:
		for i in (_shown[kind] as Array).size():
			(_shown[kind][i] as Node3D).visible = i < int(yard.stock[kind])
	if _signs.has("rack"):
		(_signs["rack"] as Label3D).text = tr("SIGN_ARMOURY")
		(_signs["ammo"] as Label3D).text = "%s: %d/%d" % [tr("ITEM_AMMO"), yard.stock["ammo"], ROOM]


# --- orders ---

func orders() -> Array[Yard.Plan]:
	return yard.plans.filter(func(p: Yard.Plan) -> bool: return p.kind in MAKES)


func count_of(kind: String) -> int:
	return orders().filter(func(p: Yard.Plan) -> bool: return p.kind == kind).size()


func may(kind: String) -> bool:
	return is_open() and orders().size() < QUEUE and int(yard.stock[made_of(kind)]) + count_of(kind) < ROOM


## One more of it, at the bench with less to do.
func order(kind: String) -> bool:
	if not is_open():
		return false
	var busy := [0, 0]
	for plan in orders():
		busy[_bench_of(plan)] += 1
	var bench := 0 if busy[0] <= busy[1] else 1
	yard.add_plan(kind, _ground(BENCHES[bench]), rotation.y)
	yard.changed.emit()
	return true


func _bench_of(plan: Yard.Plan) -> int:
	return 0 if plan.at.distance_to(_ground(BENCHES[0])) < plan.at.distance_to(_ground(BENCHES[1])) else 1


## Whether it lies on the bench now; the rest waits for its turn.
func is_next(plan: Yard.Plan) -> bool:
	for one in orders():
		if one == plan:
			return true
		if _bench_of(one) == _bench_of(plan):
			return false
	return false


func _show_benches() -> void:
	for things in _on_bench:
		for kind: String in things:
			(things[kind] as Node3D).hide()
	for plan in orders():
		if plan.got > 0 and is_next(plan) and is_open():
			(_on_bench[_bench_of(plan)][made_of(plan.kind)] as Node3D).show()


func finish(plan: Yard.Plan) -> void:
	var kind := made_of(plan.kind)
	yard.give(kind, CRATES if kind == "ammo" else 1)


## A nest needs a machine gun, and the place for a mortar a mortar: it is ordered along with it.
func order_for_nests() -> void:
	for kind in Yard.CARRIED:
		var item: String = Yard.PLANS[kind]["item"]
		var needed := yard.plans.filter(func(p: Yard.Plan) -> bool: return p.kind == kind and p.lacks() > 0).size()
		if needed > int(yard.stock[item]) + count_of("make_" + item):
			order("make_" + item)


# --- the rack ---

func spare(kind: String) -> int:
	return int(yard.stock[kind]) - int(kept.get(kind, 0))


func keep(kind: String, count: int) -> void:
	kept[kind] = maxi(0, int(kept.get(kind, 0)) + count)


## What somebody who stands at the rack can take for himself, or "".
func gift_for(man: PlayerSoldier) -> String:
	for kind in GEAR:
		if not man.has(kind) and spare(kind) > 0:
			return kind
	return ""


# --- crates on the line ---

func open_box(at: Vector3) -> void:
	at = field.push_out(at, 0.4)
	at.y = field.floor_at(at.x, at.z, at.y + 0.6)
	var node := SoldierRig.load_model("ammo_crate", field)
	node.position = at
	node.rotation.y = randf() * TAU
	boxes.append({"at": at, "node": node, "left": CRATE})
	while boxes.size() > BOXES + 4:
		_take_away(boxes[0])
	Sounds.at(field, "crate_drop", at, -5.0)
	_look = 0.0


func _take_away(box: Dictionary) -> void:
	(box["node"] as Node3D).queue_free()
	boxes.erase(box)


func _box_near(at: Vector3, far: float) -> Dictionary:
	var best := {}
	for box in boxes:
		var there := Vector2(at.x - box["at"].x, at.z - box["at"].z).length()
		if there < far:
			far = there
			best = box
	return best


func _use(box: Dictionary, pouches: float) -> void:
	box["left"] = float(box["left"]) - pouches
	Sounds.at(field, "cannon_load", box["at"], -14.0)
	if float(box["left"]) <= 0.0:
		field.effects.burst("dust", box["at"], Vector3.UP, Color("9a7a50"))
		_take_away(box)


## [param men]: ours with the places they hold; [param guns]: the big ones, which come first.
func step(delta: float, men: Array[PlayerSoldier], posts: Array[Vector3], guns: Array[FieldGun]) -> void:
	_look -= delta
	if _look > 0.0:
		return
	_look = 0.6
	_show_benches()
	for gun in guns:
		if gun.ammo >= 0 and gun.ammo < gun.full_load() * LOW:
			var box := _box_near(gun.position, REACH)
			if not box.is_empty():
				_use(box, GUN_LOAD * (1.0 - float(gun.ammo) / gun.full_load()))
				gun.ammo = gun.full_load()
	for man in men:
		if not man.down and man.supply() < LOW:
			var box := _box_near(man.position, REACH)
			if not box.is_empty():
				_use(box, man.fill_up())
	wanted.clear()
	if not is_open():
		return
	var places: Array[Vector3] = []
	for gun in guns:
		if gun.has_crew() and not gun.rolling:
			places.append(gun.position + Vector3(1.9, 0, 2.2).rotated(Vector3.UP, gun.home_yaw()))
	places.append_array(posts)
	for at in places:
		if boxes.size() + wanted.size() >= BOXES:
			break
		if _box_near(at, NEAR).is_empty() and wanted.all(func(w: Vector3) -> bool: return w.distance_to(at) > NEAR):
			wanted.append(at)
