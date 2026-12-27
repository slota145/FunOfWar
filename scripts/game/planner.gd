class_name Planner
extends Node3D
## Drawing of fortifications from above: a finger (or the mouse) goes from one end to the other and leaves a ghost.
## Ghosts can be moved, turned round and taken back; only when accepted do they become plans that people build.

## How near an end jumps to a line that is already there, and a trench to the middle of another one.
const SNAP := 1.3
const SNAP_SIDE := 0.9
const SHORTEST := 1.4
const LONGEST := 24.0
## A gun is drawn from its place towards the enemy.
const GUN_ARM := 3.0
## How far a building looks for a free place on its own.
const SETTLE := 3.5
## Pixels around the middle of a ghost that take hold of it.
const GRIP := 42.0


class Ghost:
	var kind := ""
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	## On which side of the way from a to b the front is: 1 or -1.
	var side := 1.0
	var good := false
	var node := Node3D.new()
	var parts: Array[Node3D] = []
	var label: Label3D
	var ahead: Label3D
	var behind: Label3D

	func middle() -> Vector3:
		return a if Yard.is_spot(kind) else (a + b) * 0.5


signal changed
## A ghost of a gun was accepted: the crew should push it there.
signal gun_wanted(at: Vector3, yaw: float)

var yard: Yard
var kind := ""
## In the order of drawing; the last one touched is chosen.
var ghosts: Array[Ghost] = []
var chosen: Ghost
## Where the planning soldier stands.
var planner_at := Vector3.ZERO
var _drag := ""  # "", "draw" or "move"
## The ghost that the finger draws now; null until it has gone far enough.
var _new: Ghost
var _from := Vector3.ZERO
var _was: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _marks := MultiMeshInstance3D.new()
var _looks := {}


func _init(on: Yard) -> void:
	yard = on
	var mark := CylinderMesh.new()
	mark.top_radius = 0.32
	mark.bottom_radius = 0.32
	mark.height = 0.05
	mark.radial_segments = 20
	mark.material = Yard.ghost_look(Color(1.0, 0.82, 0.35, 0.75), true)
	_marks.multimesh = MultiMesh.new()
	_marks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_marks.multimesh.mesh = mark
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marks)
	yard.changed.connect(_show_marks)


func open(what: String) -> void:
	kind = what
	_show_marks()


## Forgets all ghosts and stops drawing.
func close() -> void:
	for ghost in ghosts:
		ghost.node.queue_free()
	ghosts.clear()
	chosen = null
	kind = ""
	_drag = ""
	_show_marks()


# --- the finger ---

## A point on the ground under the finger; [param grip]: metres that GRIP pixels are there.
func down(at: Vector3, grip: float) -> void:
	if _drag != "":
		up()
	if kind == "" or at == Vector3.INF:
		return
	_from = at
	for i in range(ghosts.size() - 1, -1, -1):
		var ghost := ghosts[i]
		var near := Geometry3D.get_closest_point_to_segment(_flat(at), _flat(ghost.a), _flat(ghost.b))
		# the ends are for joining the next line, the rest is for moving this one
		var to_end := minf(_flat(at).distance_to(_flat(ghost.a)), _flat(at).distance_to(_flat(ghost.b)))
		if _flat(at).distance_to(_flat(ghost.middle())) < grip or near.distance_to(_flat(at)) < grip * 0.7 and to_end > grip:
			_drag = "move"
			_was = [ghost.a, ghost.b]
			_choose(ghost)
			return
	_drag = "draw"
	_new = null
	_from = _flat(snap(at, kind).get("at", at))


func move(at: Vector3) -> void:
	if at == Vector3.INF:
		return
	if _drag == "move":
		_shift(at - _from)
	elif _drag == "draw":
		_stretch(at)


func up() -> void:
	if _drag == "draw" and _new == null and Yard.is_spot(kind):
		# a tap is enough: a gun points away from the one who plans, a building has its door towards him
		var away := _flat(_from - planner_at) * (-1.0 if kind in Yard.HOUSES else 1.0)
		if kind in Yard.SLITS:  # and a bunker shoots to where the enemy comes from
			away = Vector3.FORWARD
		_stretch(_from + (away.normalized() if away.length() > 0.5 else Vector3.FORWARD) * GUN_ARM)
	_drag = ""
	_new = null
	if chosen and chosen.kind in Yard.HOUSES:
		_settle(chosen)
	_show_marks()
	changed.emit()


## A building that does not fit jumps to the nearest free place; if there is none, also with its walls straightened.
func _settle(ghost: Ghost) -> void:
	_check(ghost)
	if ghost.good:
		return
	var at := ghost.a
	var arm := ghost.b - ghost.a
	var back := PI if ghost.kind in Yard.SLITS else 0.0  # its door is behind it
	var yaw := atan2(-arm.x, -arm.z) + back
	var turns := [yaw, snappedf(yaw, PI * 0.5)]
	var far := SETTLE
	if ghost.kind == "factory":  # so large that one has to be less particular
		turns.append_array([turns[1] + PI, turns[1] + PI * 0.5, turns[1] - PI * 0.5])
		far = SETTLE * 2.0
	for turn: float in turns:
		for ring in range(0, roundi(far / 0.5) + 1):
			for i in 16 if ring else 1:
				var place := at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0) * 0.5 * ring
				if yard.fits(ghost.kind, place, turn):
					ghost.a = place
					ghost.b = place + Vector3.FORWARD.rotated(Vector3.UP, turn + back) * GUN_ARM
					_show(ghost)
					return


func _stretch(at: Vector3) -> void:
	var way := _flat(at) - _flat(_from)
	if _new == null:
		if way.length() < 0.6:
			return  # only a tap so far
		if Yard.is_spot(kind):
			while not ghosts.is_empty():  # one after another
				(ghosts.pop_back() as Ghost).node.queue_free()
		var ghost := Ghost.new()
		ghost.kind = kind
		ghost.a = _from
		add_child(ghost.node)
		ghost.label = Yard.make_sign(ghost.node, Vector3.ZERO)
		ghost.ahead = Yard.make_sign(ghost.node, Vector3.ZERO)
		ghost.ahead.text = tr("PLAN_SLIT" if kind in Yard.SLITS else "PLAN_DOOR" if kind in Yard.HOUSES else "PLAN_FRONT")
		ghost.ahead.modulate = Color("ff7a5c") if kind in Yard.SLITS else Color("ffd15a")
		ghost.behind = Yard.make_sign(ghost.node, Vector3.ZERO)
		ghost.behind.text = tr("PLAN_DOOR" if kind in Yard.SLITS else "PLAN_BACK")
		if kind in Yard.SLITS:
			ghost.ahead.font_size = roundi(ghost.ahead.font_size * 1.35)
			ghost.behind.modulate = Color("9be08a")
		ghosts.append(ghost)
		_new = ghost
		_choose(ghost)
	var target := _flat(snap(at, kind, chosen).get("at", at))
	way = _flat(target) - _flat(chosen.a)
	if way.length() < SHORTEST or way.length() > LONGEST:
		target = chosen.a + (way.normalized() if way.length() > 0.01 else Vector3.RIGHT) * clampf(way.length(), SHORTEST, LONGEST)
	if Yard.is_spot(kind):
		target = chosen.a + way.normalized() * GUN_ARM
	chosen.b = target
	_into_pit(chosen)
	chosen.side = _front_side(chosen)
	_show(chosen)


func _shift(by: Vector3) -> void:
	by.y = 0.0
	# the first end that finds a neighbour pulls the whole ghost to it
	for end in _was:
		var found := snap(end + by, chosen.kind, chosen)
		if not found.is_empty():
			by = (found["at"] as Vector3) - end
			break
	chosen.a = _was[0] + by
	chosen.b = _was[1] + by
	_into_pit(chosen)
	_show(chosen)


## A gun near a pit that was dug for it jumps into it and looks the same way.
func _into_pit(ghost: Ghost) -> void:
	var pit := yard.dugouts.pit_for(ghost.kind, ghost.a) if Yard.is_spot(ghost.kind) else {}
	if pit.is_empty():
		return
	ghost.a = _flat(pit["at"])
	ghost.b = ghost.a + Vector3.FORWARD.rotated(Vector3.UP, pit["yaw"]) * GUN_ARM


## The place on another line of the same kind where an end would join: {"at", "line"} or {}.
func snap(at: Vector3, what: String, but: Ghost = null) -> Dictionary:
	if Yard.is_spot(what):
		return {}
	var lines: Array[Dictionary] = []
	lines.assign(yard.lines.filter(func(l: Dictionary) -> bool: return l["kind"] == what))
	for ghost in ghosts:
		if ghost != but and ghost.kind == what:
			lines.append({"a": ghost.a, "b": ghost.b, "front": front(ghost)})
	var best := {}
	var nearest := SNAP
	for line in lines:
		for end: String in ["a", "b"]:
			var far := _flat(at).distance_to(_flat(line[end]))
			if far < nearest:
				nearest = far
				best = {"at": line[end], "line": line}
	if not best.is_empty() or what != "trench":
		return best
	nearest = SNAP_SIDE
	for line in lines:
		var near := Geometry3D.get_closest_point_to_segment(_flat(at), _flat(line["a"]), _flat(line["b"]))
		if near.distance_to(_flat(at)) < nearest:
			nearest = near.distance_to(_flat(at))
			best = {"at": near, "line": line}
	return best


static func _flat(at: Vector3) -> Vector3:
	return Vector3(at.x, 0, at.z)


## The front goes on from the neighbour; without one it looks away from the soldier who plans.
func _front_side(ghost: Ghost) -> float:
	var normal := Yard.front_of(ghost.a, ghost.b, 1.0)
	for end: Vector3 in [ghost.a, ghost.b]:
		var found := snap(end, ghost.kind, ghost)
		if not found.is_empty() and _flat(found["at"]).distance_to(_flat(end)) < 0.1:
			var same := normal.dot(found["line"]["front"])
			if absf(same) > 0.2:
				return signf(same)
	var away := ghost.middle() - planner_at
	return 1.0 if normal.dot(away) >= 0.0 else -1.0


func front(ghost: Ghost) -> Vector3:
	if Yard.is_spot(ghost.kind):
		return _flat(ghost.b - ghost.a).normalized()
	return Yard.front_of(ghost.a, ghost.b, ghost.side)


# --- decisions ---

func _choose(ghost: Ghost) -> void:
	var before := chosen
	chosen = ghost
	for one: Ghost in [before, ghost]:
		if one and one in ghosts and one.a != one.b:
			_show(one)


## Takes back the chosen ghost.
func undo() -> void:
	if chosen == null:
		return
	chosen.node.queue_free()
	ghosts.erase(chosen)
	chosen = null
	if not ghosts.is_empty():
		_choose(ghosts[-1])
	_drag = ""
	_show_marks()
	changed.emit()


func turn_round() -> void:
	if chosen and Yard.is_spot(chosen.kind):  # a quarter of a turn
		chosen.b = chosen.a + (chosen.b - chosen.a).rotated(Vector3.UP, -PI * 0.5)
		_show(chosen)
		changed.emit()
	elif chosen:
		chosen.side = -chosen.side
		_show(chosen)


## Turns the ghosts that fit into plans; returns how many. The red ones stay to be moved.
func accept() -> int:
	var count := 0
	for ghost: Ghost in ghosts.duplicate():
		_check(ghost)
		if ghost.good:
			ghosts.erase(ghost)
			if ghost.kind in Yard.GUNS:
				var ahead := front(ghost)
				gun_wanted.emit(ghost.a, atan2(-ahead.x, -ahead.z))
			else:
				yard.add_line(ghost.kind, ghost.a, ghost.b, ghost.side)
			ghost.node.queue_free()
			count += 1
	chosen = ghosts[-1] if not ghosts.is_empty() else null
	_drag = ""
	for ghost in ghosts:
		_show(ghost)
	_show_marks()
	changed.emit()
	return count


# --- the picture ---

func _check(ghost: Ghost) -> void:
	ghost.good = true
	for piece in Yard.pieces(ghost.kind, ghost.a, ghost.b, ghost.side):
		if not yard.fits(ghost.kind, piece["at"], piece["yaw"], piece["long"]):
			ghost.good = false


func _look(ghost: Ghost) -> StandardMaterial3D:
	var name := "bad" if not ghost.good else ("chosen" if ghost == chosen else "good")
	var inside := ghost.kind in ["gun", "nest"] and not yard.dugouts.hall_at(ghost.kind, ghost.a).is_empty()  # seen through the roof
	var tint := name
	name += "_inside" if inside else ""
	if not _looks.has(name):
		_looks[name] = Yard.ghost_look({"bad": Color(1.0, 0.35, 0.25, 0.45), "chosen": Color(0.65, 1.0, 0.65, 0.5),
			"good": Color(0.75, 0.92, 1.0, 0.36)}[tint], inside)
	return _looks[name]


func _show(ghost: Ghost) -> void:
	_check(ghost)
	var all := Yard.pieces(ghost.kind, ghost.a, ghost.b, ghost.side)
	while ghost.parts.size() > all.size():
		(ghost.parts.pop_back() as Node3D).queue_free()
	while ghost.parts.size() < all.size():
		var part := Yard.make_ghost(ghost.kind)
		ghost.node.add_child(part)
		ghost.parts.append(part)
	var look := _look(ghost)
	for i in all.size():
		var at: Vector3 = all[i]["at"]
		ghost.parts[i].position = Vector3(at.x, yard.field.terrain.height_at(at.x, at.z), at.z)
		ghost.parts[i].rotation.y = all[i]["yaw"]
		Yard.fit_ghost(ghost.parts[i], ghost.kind, all[i]["long"], look)
	var middle := ghost.middle()
	var long := _flat(ghost.a).distance_to(_flat(ghost.b))
	var spot := Yard.is_spot(ghost.kind)
	var words := tr(Yard.PLANS[ghost.kind]["name"]) if spot else tr("PLAN_LONG") % long
	var data: Dictionary = Yard.PLANS[ghost.kind]
	if int(data["need"]) > 0:
		words += "\n%s: %d" % [tr(Yard.NAMES[data["item"]]), all.size() * int(data["need"])]
	ghost.label.text = words
	ghost.label.position = Vector3(middle.x, yard.field.terrain.height_at(middle.x, middle.z) + 1.7, middle.z)
	if ghost.kind in Yard.HOUSES and not ghost.kind in Yard.SLITS:  # above the door
		ghost.label.position += front(ghost) * Vector3(data["half"]).z + Vector3.UP * 1.2
	ghost.label.visible = ghost == chosen
	for sign: Array in [[ghost.ahead, Vector3(data["half"]).z + (5.6 if ghost.kind in Yard.SLITS else 3.5) if spot else 3.1], [ghost.behind, -Vector3(data["half"]).z - 3.3 if ghost.kind in Yard.SLITS else -1.5]]:
		var at := middle + front(ghost) * float(sign[1])
		(sign[0] as Label3D).position = Vector3(at.x, yard.field.terrain.height_at(at.x, at.z) + 0.3, at.z)
		(sign[0] as Label3D).visible = ghost == chosen and (ghost.kind == "trench" or spot and sign[0] == ghost.ahead or ghost.kind in Yard.SLITS)
	_show_marks()


## Golden discs where the next line can join.
func _show_marks() -> void:
	var spots := PackedVector3Array()
	if kind != "" and not Yard.is_spot(kind):
		for line in yard.lines:
			if line["kind"] == kind:
				spots.append_array([line["a"], line["b"]])
		for ghost in ghosts:
			if ghost.kind == kind and not (ghost == chosen and _drag != ""):
				spots.append_array([ghost.a, ghost.b])
	elif kind in ["gun", "nest"]:  # bunkers that wait for one
		for hall in yard.dugouts.halls_for(kind):
			var at: Vector3 = hall["at"]
			if (kind == "gun" or not yard.has_nest(at)) and not (chosen and _flat(chosen.a).distance_to(_flat(at)) < 0.3):
				spots.append(at)
	# joined ends need no invitation
	var free := PackedVector3Array()
	for i in spots.size():
		var alone := true
		for k in spots.size():
			alone = alone and (k == i or _flat(spots[i]).distance_to(_flat(spots[k])) > 1.0)
		if alone:
			free.append(spots[i])
	spots = free
	_marks.multimesh.instance_count = spots.size()
	for i in spots.size():
		var ground := maxf(yard.field.terrain.height_at(spots[i].x, spots[i].z), spots[i].y)
		_marks.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(spots[i].x, ground + 0.08, spots[i].z)))
