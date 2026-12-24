class_name Yard
extends Node3D
## The rear base: piles of wood and sandbags, places to get more, and plans of fortifications with all the work on them.
## Everybody works through the same offers: what() tells what can be done here, act() does it.

signal changed

const KINDS: Array[String] = ["wood", "bags"]
const NAMES := {"wood": "ITEM_WOOD", "bags": "ITEM_BAGS"}
## Strokes of an axe that fell a tree, logs that it gives, and shovels of sand in one bag.
const CHOPS := 6
const LOGS := 3
const SCOOPS := 3
## What can be planned. "need": pieces of "item"; "strokes": of work for each piece; "half": of its size.
const PLANS := {
	"sandbags": {"name": "PLAN_SANDBAGS", "item": "bags", "need": 4, "strokes": 3, "toil": "pat", "model": "sandbags_straight",
		"solid": "prop", "half": Vector3(1.0, 0.5, 0.23)},
	"wire": {"name": "PLAN_WIRE", "item": "wood", "need": 2, "strokes": 5, "toil": "hammer", "model": "barbed_wire",
		"solid": "wire", "half": Vector3(1.0, 0.5, 0.35)},
	"trench": {"name": "PLAN_TRENCH", "item": "", "need": 0, "strokes": 0, "toil": "dig", "model": "",
		"solid": "", "half": Vector3(1.3, 0.5, 0.6)},
}
const TRENCH_DEPTH := 4  # voxels


## A fortification that somebody wants here.
class Plan:
	var kind := ""
	var at := Vector3.ZERO
	var yaw := 0.0
	var got := 0
	var strokes := 0
	var node: Node3D
	var ghost: Node3D
	var model: Node3D
	var label: Label3D

	func data() -> Dictionary:
		return PLANS[kind]

	func to_own(point: Vector3) -> Vector3:
		return (point - at).rotated(Vector3.UP, -yaw)

	func far(point: Vector3) -> float:
		var p := to_own(point)
		var half: Vector3 = data()["half"]
		return Vector2(maxf(absf(p.x) - half.x, 0.0), maxf(absf(p.z) - half.z, 0.0)).length()

	func lacks() -> int:
		return int(data()["need"]) - got

	## Whether there is work that needs no more material.
	func can_work() -> bool:
		return kind == "trench" or strokes < got * int(data()["strokes"])


var field: Battlefield
var stock := {"wood": 0, "bags": 0}
var plans: Array[Plan] = []
## Things on the ground: {"kind", "node", "at"}.
var loose: Array[Dictionary] = []
var pile_at := {}
var sand_at := Vector3.ZERO
var built := 0
var _piles := {}
var _signs := {}
var _chops := {}


func _init(on: Battlefield) -> void:
	field = on
	field.felled.connect(_on_felled)


## Piles for wood and for bags, and the sand pit.
func place(wood: Vector3, bags: Vector3, sand: Vector3) -> void:
	sand_at = sand
	for kind in KINDS:
		var node := Node3D.new()
		pile_at[kind] = wood if kind == "wood" else bags
		_piles[kind] = field.add_solid("prop", node, pile_at[kind], 0.0, Vector3(1.0, 0.45, 0.6))
		_signs[kind] = _sign(node, Vector3(0, 1.45, 0))
		for i in 15:
			var item := make_item(kind)
			@warning_ignore("integer_division")
			var row := i / 5
			var spot := i % 5
			if kind == "wood":
				item.position = Vector3(0, 0.02 + row * 0.22, -0.48 + spot * 0.24)
			else:  # five in a layer: two and two along, one across the middle
				item.position = Vector3([-0.62, 0.62, -0.62, 0.62, 0.0][spot], 0.02 + row * 0.2, [-0.21, -0.21, 0.21, 0.21, 0.0][spot])
				item.rotation.y = PI / 2 if spot == 4 else 0.0
				item.scale = Vector3.ONE * 0.9
			node.add_child(item)
	_sign(self, sand + Vector3(0, 1.2, 0)).text = tr("SIGN_SAND")
	_refresh()


static func make_item(kind: String) -> Node3D:
	if kind == "wood":
		var holder := Node3D.new()
		SoldierRig.load_model("log", holder).scale = Vector3.ONE * 0.45
		return holder
	var node := MeshInstance3D.new()
	var s := LowPoly.new()
	var cloth := Color("a8946a")
	# a stuffed bag lying along X, its tied end to the right
	var lying := Basis(Vector3.BACK, -PI / 2)
	for part: Array in [[-0.33, 0.11, 0.18, 0.08], [-0.25, 0.18, 0.195, 0.24], [-0.01, 0.195, 0.18, 0.22], [0.21, 0.18, 0.07, 0.09],
			[0.30, 0.05, 0.08, 0.06]]:
		s.prism(Vector3(part[0], 0.105, 0), part[1], part[2], part[3], 8, cloth.darkened(0.12) if part[1] == 0.05 else cloth, lying,
			Vector2(0.58, 1.0))
	node.mesh = s.commit()
	node.material_override = LowPoly.material()
	return node


static func _sign(parent: Node3D, at: Vector3) -> Label3D:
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
		(_signs[kind] as Label3D).text = "%s: %d" % [tr(NAMES[kind]), stock[kind]]
	changed.emit()


func give(kind: String, count: int) -> void:
	stock[kind] = int(stock[kind]) + count
	_refresh()


# --- plans ---

## Whether a fortification fits here.
func fits(kind: String, at: Vector3, yaw: float) -> bool:
	var half: Vector3 = PLANS[kind]["half"]
	var edge := field.terrain.reach() - 3.0
	if absf(at.x) > edge or absf(at.z) > edge or at.distance_to(sand_at) < 3.0:
		return false
	for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			var p := at + Vector3(x * half.x, 0, z * half.z).rotated(Vector3.UP, yaw)
			var ground := field.terrain.height_at(p.x, p.z)
			if field.blocked(p.x, p.z, ground):
				return false
			for solid in field.solids:
				if not solid.fallen and solid.holds(Vector3(p.x, solid.at.y + 0.1, p.z), 0.05):
					return false
			for plan in plans:
				if plan.far(p) < 0.05:
					return false
	return true


func add_plan(kind: String, at: Vector3, yaw: float) -> Plan:
	var plan := Plan.new()
	plan.kind = kind
	plan.at = Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)
	plan.yaw = yaw
	plan.node = Node3D.new()
	add_child(plan.node)
	plan.node.position = plan.at
	plan.node.rotation.y = yaw
	plan.ghost = make_ghost(kind)
	plan.node.add_child(plan.ghost)
	if plan.data()["model"] != "":
		plan.model = SoldierRig.load_model(plan.data()["model"], plan.node)
	plan.label = _sign(plan.node, Vector3(0, 1.5, 0))
	plans.append(plan)
	_show(plan)
	return plan


## Gives up a plan; what was brought stays on the ground.
func remove_plan(plan: Plan) -> void:
	for i in plan.got:
		drop(plan.data()["item"], plan.at + Vector3(0.4 * i - 0.6, 0, 0.3).rotated(Vector3.UP, plan.yaw))
	plans.erase(plan)
	plan.node.queue_free()
	changed.emit()


## The see-through picture of something to be built.
static func make_ghost(kind: String, good := true) -> Node3D:
	var holder := Node3D.new()
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(0.75, 0.92, 1.0, 0.32) if good else Color(1.0, 0.35, 0.25, 0.4)
	if PLANS[kind]["model"] == "":
		var node := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(PLANS[kind]["half"]) * 2.0
		node.mesh = box
		holder.add_child(node)
	else:
		SoldierRig.load_model(PLANS[kind]["model"], holder)
	for mesh: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = look
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder


func share(plan: Plan) -> float:
	if plan.kind != "trench":
		return float(plan.strokes) / (int(plan.data()["need"]) * int(plan.data()["strokes"]))
	var deep := 0.0
	var points := _trench_points(plan)
	for p in points:
		deep += clampf(-field.terrain.change_at(p.x, p.z) / (TRENCH_DEPTH * Terrain.VOXEL), 0.0, 1.0)
	return deep / points.size()


static func _trench_points(plan: Plan) -> PackedVector3Array:
	var out := PackedVector3Array()
	for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for z: float in [-0.3, 0.3]:
			out.append(plan.at + Vector3(x, 0, z).rotated(Vector3.UP, plan.yaw))
	return out


func _show(plan: Plan) -> void:
	var done := share(plan)
	var need: int = plan.data()["need"]
	if need > 0 and plan.lacks() > 0:
		plan.label.text = "%s %d/%d" % [tr(NAMES[plan.data()["item"]]), plan.got, need]
	else:
		plan.label.text = "%d%%" % roundi(done * 100.0)
	if plan.model:
		# it grows out of the ground row by row
		plan.model.visible = plan.strokes > 0
		plan.model.position.y = -(1.0 - done) * float(plan.data()["half"].y) * 2.0
	if done >= 0.999:
		_finish(plan)
	changed.emit()


func _finish(plan: Plan) -> void:
	plans.erase(plan)
	built += 1
	if plan.model:
		var node := plan.model
		plan.node.remove_child(node)
		field.add_solid(plan.data()["solid"], node, plan.at, plan.yaw, plan.data()["half"])
	plan.node.queue_free()
	Sounds.at(field, "crate_drop", plan.at, -4.0)


# --- things on the ground ---

func drop(kind: String, at: Vector3, yaw := 0.0) -> void:
	var node := make_item(kind)
	add_child(node)
	var edge := field.terrain.reach() - 2.5
	at = at.clamp(Vector3(-edge, at.y, -edge), Vector3(edge, at.y, edge))
	node.position = Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)
	node.rotation.y = yaw
	loose.append({"kind": kind, "node": node, "at": node.position})
	changed.emit()


## A felled tree, by an axe or by a tank, turns into logs.
func _on_felled(tree: Battlefield.Solid) -> void:
	_chops.erase(tree)
	# it lies along the turned up axis of its model
	var along := tree.node.basis.y.normalized()
	along.y = 0.0
	field.remove_solid(tree)
	var stump := SoldierRig.load_model("tree_stump", field)
	stump.position = tree.at
	stump.scale = Vector3.ONE * 0.8
	field.effects.burst("dust", tree.at + along * 2.0 + Vector3.UP * 0.4, Vector3.UP, Color("7d9446"))
	for i in LOGS:
		drop("wood", tree.at + along * (1.1 + i * 0.9), atan2(-along.z, along.x) + 0.3 * (i - 1))


# --- work ---

## The best thing that someone with [param cargo] in his arms can do at this place, or {}:
## {"do", "at", "target", "hold": work that takes a while, "text": key of its name}.
func what(at: Vector3, cargo: String) -> Dictionary:
	if cargo != "":
		for plan in plans:
			if plan.data()["item"] == cargo and plan.lacks() > 0 and plan.far(at) < 1.7:
				return offer("deliver", plan)
		if _pile_far(cargo, at) < 1.5:
			return offer("store", cargo)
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
		if plan.can_work() and plan.far(at) < nearest:
			nearest = plan.far(at)
			best = offer("build", plan)
	if not best.is_empty():
		return best
	nearest = 1.9
	for solid in field.solids:
		if solid.kind == "tree" and not solid.fallen:
			var far := Vector2(at.x - solid.at.x, at.z - solid.at.z).length()
			if far < nearest:
				nearest = far
				best = offer("chop", solid)
	if not best.is_empty():
		return best
	if Vector2(at.x - sand_at.x, at.z - sand_at.z).length() < 2.6:
		return offer("fill", null)
	for kind in KINDS:
		if int(stock[kind]) > 0 and _pile_far(kind, at) < 1.3:
			return offer("take", kind)
	return {}


func offer(do: String, target: Variant) -> Dictionary:
	var at := sand_at
	match do:
		"deliver", "build":
			at = target.at
		"store", "take":
			at = pile_at[target]
		"pick":
			at = target["at"]
		"chop":
			at = target.at
	return {"do": do, "target": target, "at": at, "hold": do in ["build", "chop", "fill"], "text": "USE_" + do.to_upper()}


func _pile_far(kind: String, at: Vector3) -> float:
	var p := (_piles[kind] as Battlefield.Solid).to_own(at)
	return Vector2(maxf(absf(p.x) - 1.0, 0.0), maxf(absf(p.z) - 0.6, 0.0)).length()


## Whether the thing still makes sense: others may have been quicker.
func valid(job: Dictionary, cargo: String) -> bool:
	match job["do"]:
		"deliver":
			return job["target"] in plans and job["target"].lacks() > 0 and cargo == job["target"].data()["item"]
		"build":
			return cargo == "" and job["target"] in plans and job["target"].can_work()
		"store":
			return cargo == job["target"]
		"take":
			return cargo == "" and int(stock[job["target"]]) > 0
		"pick":
			return cargo == "" and job["target"] in loose
		"chop":
			return cargo == "" and job["target"] in field.solids and not job["target"].fallen
	return cargo == "" if job["do"] == "fill" else cargo != ""


## One frame of a job by a man who stands at it. True once it is done (or there is nothing left to do).
func act(man: PlayerSoldier, job: Dictionary, delta: float) -> bool:
	if not valid(job, man.cargo):
		return true
	var target: Variant = job["target"]
	match job["do"]:
		"deliver":
			man.put_down()
			target.got += 1
			Sounds.at(field, "sandbag" if target.data()["item"] == "bags" else "crate_drop", target.at, -5.0)
			_show(target)
		"store":
			give(man.put_down(), 1)
			Sounds.at(field, "sandbag" if target == "bags" else "crate_drop", job["at"], -7.0)
		"drop":
			drop(man.put_down(), man.to_global(Vector3(0, 0, -0.6)), man.rotation.y)
			Sounds.at(field, "sandbag", man.position, -9.0)
		"take":
			give(target, -1)
			man.pick_up(target)
			Sounds.at(field, "sandbag", job["at"], -11.0)
		"pick":
			loose.erase(target)
			(target["node"] as Node3D).queue_free()
			man.pick_up(target["kind"])
			Sounds.at(field, "sandbag", job["at"], -11.0)
		"fill":
			if man.toil(delta, "fill", sand_at):
				Sounds.at(field, ["dig_a", "dig_b"][randi() % 2], man.position, -7.0)
				field.effects.burst("dirt", man.to_global(Vector3(0, 0.3, -0.9)), Vector3.UP, Color("cbb27a"))
				man.set_meta("scoops", int(man.get_meta("scoops", 0)) + 1)
				if int(man.get_meta("scoops")) >= SCOOPS:
					man.set_meta("scoops", 0)
					man.pick_up("bags")
					return true
			return false
		"chop":
			if man.toil(delta, "chop", target.at):
				_chops[target] = int(_chops.get(target, 0)) + 1
				Sounds.at(field, "hammer", target.at, -4.0)
				field.effects.burst("dust", man.to_global(Vector3(0, 0.9, -0.9)), man.basis.z, Color("d9b380"))
				if int(_chops[target]) >= CHOPS:
					field.knock_down(target, man.position)
					return true
			return false
		"build":
			return _build(man, target, delta)
	return true


func _build(man: PlayerSoldier, plan: Plan, delta: float) -> bool:
	var toil: String = plan.data()["toil"]
	if plan.kind != "trench":
		var side := plan.to_own(man.position)
		var spot := plan.at + Vector3(clampf(side.x, -0.8, 0.8), 0, 0).rotated(Vector3.UP, plan.yaw)
		if man.toil(delta, toil, spot):
			plan.strokes += 1
			Sounds.at(field, "hammer" if toil == "hammer" else "sandbag", spot, -7.0)
			_show(plan)
		return not valid(offer("build", plan), "")
	# the shallowest place first
	var at := Vector3.ZERO
	var least := 100.0
	for p in _trench_points(plan):
		var deep := -field.terrain.change_at(p.x, p.z) + p.distance_to(man.position) * 0.01
		if deep < least:
			least = deep
			at = p
	if man.toil(delta, toil, at):
		var dug := field.terrain.dig(at, 0.42, TRENCH_DEPTH)
		Sounds.at(field, ["dig_a", "dig_b"][randi() % 2], at, -5.0)
		var front := Vector3(0, 0, -1).rotated(Vector3.UP, plan.yaw)
		field.effects.burst("dirt", man.position + Vector3.UP, front + Vector3.UP)
		var rim := plan.at + Vector3(plan.to_own(at).x, 0, -1.1).rotated(Vector3.UP, plan.yaw)
		@warning_ignore("integer_division")
		field.terrain.pile(rim, 0.4, dug / 2)
		_show(plan)
	return not plan in plans
