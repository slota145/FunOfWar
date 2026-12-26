class_name Lookout
extends RefCounted
## Knows what belongs on the maps: who and what is ours, which enemies somebody sees, and the player's little flag.

const SEES := 45.0
## An enemy stays on the map this long after he was last seen, seconds.
const KEPT := 4.0
const EVERY := 0.1
## So near to his flag the player has arrived.
const THERE := 3.0
const HOUSE_ICONS := {"barracks": "people", "storehouse": "crate", "workshop": "gear", "foreman_hut": "whistle", "armoury": "smg", "factory": "tank", "bunker": "shield", "gun_bunker": "gun"}
const FORT_COLORS := {"trench": Color("6b4428"), "sandbags": Color("a8864a"), "wire": Color("5b5a58")}
const OURS := Color("3f8f3a")
const THEIRS := Color("cf2f22")

## Things on the map, see MapView.signs.
var signs: Array[Dictionary] = []
## Where the player put his flag, or INF.
var flag := Vector3.INF
var _place: PlayScreen
## Enemy (by his id) -> when he was last seen.
var _seen := {}
var _turn := 0
## Buildings (by their ids) that are ruins; counting their voxels takes time, so one is looked at now and then.
var _ruins := {}
var _house_turn := 0
var _in := 0.0


func _init(place: PlayScreen) -> void:
	_place = place


func step(delta: float) -> void:
	_watch()
	if flag != Vector3.INF and _flat(flag).distance_to(_flat(_place.whereabouts())) < THERE:
		flag = Vector3.INF
		Sounds.flat(_place, "ui_click", -4.0)
	_in -= delta
	if _in <= 0.0:
		_in = EVERY
		_collect()


func is_seen(foe: Node3D) -> bool:
	return _place.field.now - float(_seen.get(foe.get_instance_id(), -100.0)) < KEPT


## Puts the flag there, or takes it away if it stands there.
func put_flag(at: Vector2, near: float) -> void:
	if flag != Vector3.INF and _flat(flag).distance_to(at) < near:
		flag = Vector3.INF
	else:
		var end := _place.field.terrain.reach() - 1.0
		at = at.clamp(Vector2(-end, -end), Vector2(end, end))
		flag = Vector3(at.x, _place.field.terrain.height_at(at.x, at.y), at.y)
	_in = 0.0


## One enemy a frame: does one of the two of ours who are nearest see him?
func _watch() -> void:
	var foes := _place.foes()
	if foes.is_empty():
		_seen.clear()
		return
	_turn = (_turn + 1) % foes.size()
	var foe := foes[_turn]
	var first: PlayerSoldier = null
	var second: PlayerSoldier = null
	var near := SEES * SEES
	var far := near
	var ours: Array[PlayerSoldier] = _place.field.people.duplicate()
	if not _place.soldier in ours:  # in a cab
		ours.append(_place.soldier)
	for one in ours:
		if one.side < 0 or one.down:
			continue
		var off := one.position.distance_squared_to(foe.position)
		if off < near:
			second = first
			far = near
			first = one
			near = off
		elif off < far:
			second = one
			far = off
	for one: PlayerSoldier in [first, second]:
		if one == null:
			continue
		var to := foe.position + Vector3(0, 1.5, 0)
		var hit := _place.field.cast(one.position + Vector3(0, 1.6, 0), to)
		if hit.is_empty() or hit.get("node") == foe or (hit["position"] as Vector3).distance_to(to) < 0.6:
			_seen[foe.get_instance_id()] = _place.field.now
			return


# --- the signs ---

func _collect() -> void:
	signs.clear()
	var yard := _place.yard
	for line in yard.lines:
		var planned := yard.plans.any(func(p: Yard.Plan) -> bool: return is_same(p.line, line))
		signs.append({"kind": "line", "at": _flat(line["a"]), "to": _flat(line["b"]), "wide": 1.8 if line["kind"] == "trench" else 0.9,
			"dashed": line["kind"] == "wire", "color": Color(FORT_COLORS.get(line["kind"], Color.BLACK), 0.4 if planned else 1.0)})
	for pit in yard.dugouts.pits:
		var arm := Vector3(0, 0, float(pit["half"].z) - 0.6).rotated(Vector3.UP, pit["yaw"])
		signs.append({"kind": "line", "at": _flat(pit["at"] + arm), "to": _flat(pit["at"] - arm), "wide": float(pit["half"].x) * 1.8,
			"dashed": false, "color": FORT_COLORS["trench"]})
	var houses := _place.field.buildings
	if not houses.is_empty():
		_house_turn = (_house_turn + 1) % houses.size()
		_ruins[houses[_house_turn].get_instance_id()] = houses[_house_turn].integrity() < 0.6
	for house in houses:
		if house.kind == "bridge":  # it is on the paper
			continue
		var size := Vector2(house.grid.size.x, house.grid.size.z) * VoxelModel.VOXEL
		var middle := (Vector3(house.grid.size.x, 0, house.grid.size.z) * 0.5 - house.model.origin) * VoxelModel.VOXEL
		var own := house.kind in Yard.HOUSES
		signs.append({"kind": "house", "at": _flat(house.to_global(Vector3(middle.x, 0, middle.z))), "half": size * 0.5 - Vector2(0.3, 0.3), "yaw": house.rotation.y,
			"color": Color("7d8558") if own else Color("b0674a"), "ruin": _ruins.get(house.get_instance_id(), false)})
		if own:
			_icon(house.position, HOUSE_ICONS[house.kind], "PLAN_" + house.kind.to_upper(), 1.0, false)
	for spot in _place.landmarks():
		_icon(spot["at"], spot["icon"], spot["name"], 1.0, true)
	for one in _place.guns:
		_icon(one.position, "mg" if one is GunNest else "mortar" if one is Mortar else "gun", "", 0.9, false)
	for one in _place.tanks:
		if not one.wrecked:
			_icon(one.position, "tank", "", 1.0, false)
	if yard.big:
		for one in yard.big.machines:
			_icon(one.position, "truck" if one.kind == "work_truck" else "gear", "", 0.8, false)
	var bosses := {}
	for helper in _place.helpers:
		bosses[helper.body] = helper.color()
	for one: PlayerSoldier in bosses:
		if not one.down and one.visible:
			signs.append({"kind": "man", "at": _flat(one.position), "color": bosses[one]})
	for one in _place.field.people:
		if one.side >= 0 and not one.down and one != _place.soldier and not bosses.has(one):
			signs.append({"kind": "man", "at": _flat(one.position), "color": OURS})
	for foe in _place.foes():
		if is_seen(foe):
			signs.append({"kind": "foe_tank" if foe is Tank else "foe", "at": _flat(foe.position), "color": THEIRS})
	if flag != Vector3.INF:
		signs.append({"kind": "flag", "at": _flat(flag), "edge": true})
	var ahead := _place.heading()
	signs.append({"kind": "me", "at": _flat(_place.whereabouts()), "yaw": atan2(ahead.x, -ahead.z)})


func _icon(at: Vector3, icon: String, named: String, size: float, edge: bool) -> void:
	signs.append({"kind": "icon", "at": _flat(at), "icon": icon, "name": named, "size": size, "edge": edge and icon == "tent"})


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
