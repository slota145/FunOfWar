class_name Battlefield
extends Node3D
## The place of a fight: ground, buildings and things that stand on it, and all that flies and explodes.
## Walking and driving ask the voxels themselves (no physics bodies), so rubble can be climbed and a hole
## in a wall can be walked through as soon as it appears.

## Something exploded near: how strongly the picture should shake.
signal shaken(at: Vector3, strength: float)
## A bullet or a blast of [param side] hit something that can take only so much ("hq").
signal struck(solid: Solid, damage: float, side: int)

const STEP := 0.45
const BODY := 1.6
const SHELL_SPEED := 85.0
const FOAM := Color("dfeef2")


## A box standing on the ground: a prop, a tree, a target or a vehicle.
class Solid:
	var kind := ""
	var node: Node3D
	## Bottom centre, half of the size and the turn around Y.
	var at := Vector3.ZERO
	var half := Vector3.ONE
	var yaw := 0.0
	var fallen := false
	## Blasts that it can take before it is gone; -1: any number.
	var strength := -1.0

	func to_own(point: Vector3) -> Vector3:
		return (point - at).rotated(Vector3.UP, -yaw)

	func holds(point: Vector3, margin := 0.0) -> bool:
		var p := to_own(point)
		return absf(p.x) < half.x + margin and absf(p.z) < half.z + margin and p.y > -0.3 and p.y < half.y * 2.0


var terrain := Terrain.new()
## Seconds of the game where somebody counts them (PlayScreen): simulations run faster than the real clock.
var now := 0.0
var effects: Effects
var buildings: Array[VoxelBuilding] = []
var solids: Array[Solid] = []
## Trees, fences and rocks: too many to ask each of them every time.
var woods := Woods.new()
## Everybody who can be hit.
var people: Array[PlayerSoldier] = []
## (x, z) -> whether the water is too deep to walk there. Unset: no water.
var deep: Callable
## Height of the water, where there is any: bullets and blasts splash there.
var water := -INF
## Flying shells: {"node", "way", "left", "power", "crater", "from"}.
var _grenades: Array[Dictionary] = []
var _shells: Array[Dictionary] = []


func setup(chunks: int, height: Callable, kind: Callable, baked: BakedGround = null) -> void:
	add_child(terrain)
	terrain.setup(chunks, height, kind, baked)
	effects = Effects.new(terrain.height_at)
	add_child(effects)
	add_child(woods)


## Sky, haze and the sun, which is returned.
func add_light() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	var sky := PanoramaSkyMaterial.new()
	sky.panorama = preload("res://assets/sky/day.webp")
	var environment := Environment.new()
	environment.sky = Sky.new()
	environment.sky.sky_material = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b9c4d6")
	environment.ambient_light_energy = 0.48
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color("d5cfb4")
	environment.fog_density = 0.0019
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun.light_color = Color("ffe6b8")
	sun.light_energy = 1.12
	sun.rotation_degrees = Vector3(-44, -38, 0)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	return sun


func add_building(kind: String, at: Vector3, yaw: float) -> VoxelBuilding:
	var building := VoxelBuilding.create(kind)
	building.solid = false  # nobody uses the physics engine here
	building.rotation.y = yaw
	add_child(building)
	building.position = at
	building.wide = Vector2(maxf(building.model.origin.x, building.model.size.x - building.model.origin.x),
		maxf(building.model.origin.z, building.model.size.z - building.model.origin.z)).length() * VoxelModel.VOXEL + 0.2
	building.part_landed.connect(_on_part_landed)
	buildings.append(building)
	return building


## [param half]: half of its size; [param node] is moved there and turned.
func add_solid(kind: String, node: Node3D, at: Vector3, yaw: float, half: Vector3) -> Solid:
	var solid := Solid.new()
	solid.kind = kind
	solid.node = node
	solid.at = at
	solid.yaw = yaw
	solid.half = half
	node.position = at
	node.rotation.y = yaw
	if node.get_parent() == null:
		add_child(node)
	solids.append(solid)
	return solid


func remove_solid(solid: Solid) -> void:
	solids.erase(solid)
	solid.node.queue_free()


## Everything solid whose middle is within [param radius] metres, and all trees around there.
func solids_near(at: Vector3, radius: float) -> Array[Solid]:
	var out: Array[Solid] = []
	for solid in solids:
		if absf(solid.at.x - at.x) < radius and absf(solid.at.z - at.z) < radius:
			out.append(solid)
	woods.near(at, minf(radius, 4.0), out)
	return out


func is_deep(x: float, z: float) -> bool:
	return deep.is_valid() and deep.call(x, z)


func _is_wet(at: Vector3) -> bool:
	return at.y < water if water > -INF else is_deep(at.x, at.z)


## What happens under the water is seen on its surface.
func _on_top(at: Vector3) -> Vector3:
	return Vector3(at.x, maxf(at.y, water), at.z)


# --- where one can stand ---

## The cell of a building at a point, or x = -1 outside of its grid.
func _cell(building: VoxelBuilding, point: Vector3) -> Vector3i:
	var off := point - building.position
	if absf(off.x) > building.wide or absf(off.z) > building.wide:
		return Vector3i(-1, 0, 0)
	var cell := Vector3i((building.to_local(point) / VoxelModel.VOXEL + building.model.origin).floor())
	var size := building.grid.size
	if cell.x < 0 or cell.z < 0 or cell.x >= size.x or cell.z >= size.z:
		return Vector3i(-1, 0, 0)
	return cell


## The highest place to stand on at (x, z) for someone whose feet are at [param feet] and who can step that high.
func floor_at(x: float, z: float, feet: float, step := STEP) -> float:
	var out := terrain.height_at(x, z)
	for building in buildings:
		var cell := _cell(building, Vector3(x, feet + step, z))
		if cell.x < 0:
			continue
		for y in range(mini(cell.y, building.grid.size.y - 1), -1, -1):
			if building.grid.value(cell.x, y, cell.z):
				out = maxf(out, building.position.y + (y + 1) * VoxelModel.VOXEL)
				break
	return out


## The building whose voxel is at this point, or null.
func wall_at(point: Vector3) -> VoxelBuilding:
	for building in buildings:
		var cell := _cell(building, point)
		if cell.x >= 0 and cell.y >= 0 and cell.y < building.grid.size.y and building.grid.value(cell.x, cell.y, cell.z):
			return building
	return null


## Whether walls leave no room for a body here.
func blocked(x: float, z: float, feet: float) -> bool:
	for building in buildings:
		var cell := _cell(building, Vector3(x, feet + STEP + 0.05, z))
		if cell.x < 0:
			continue
		for y in range(maxi(cell.y, 0), mini(cell.y + int((BODY - STEP) / VoxelModel.VOXEL), building.grid.size.y)):
			if building.grid.value(cell.x, y, cell.z):
				return true
	return false


## Whether somebody can stand here.
func has_room(at: Vector3) -> bool:
	return not blocked(at.x, at.z, at.y) and not is_deep(at.x, at.z) and push_out(at, PlayerSoldier.RADIUS).distance_to(at) < 0.02


## The nearest place with room for somebody who has got into a wall or over an edge; INF if there is none near.
func nearest_room(at: Vector3) -> Vector3:
	for ring in range(1, 13):
		for i in 12:
			var place := at + Vector3(ring * 0.2, 0, 0).rotated(Vector3.UP, TAU * i / 12.0)
			place.y = floor_at(place.x, place.z, at.y)
			if absf(place.y - at.y) < 1.0 and has_room(place):
				return place
	return Vector3.INF


## The building above the head of someone standing here, or null.
func roof_over(at: Vector3) -> VoxelBuilding:
	for building in buildings:
		var cell := _cell(building, at + Vector3(0, 1.8, 0))
		if cell.x < 0:
			continue
		for y in range(maxi(cell.y, 0), building.grid.size.y):
			if building.grid.value(cell.x, y, cell.z):
				return building
	return null


## Moves a circle out of all solids it overlaps.
func push_out(at: Vector3, radius: float, ignore: Solid = null) -> Vector3:
	for solid in solids_near(at, 8.0):
		if solid == ignore or solid.fallen:
			continue
		var p := solid.to_own(at)
		if p.y > solid.half.y * 2.0 or p.y < -BODY:
			continue
		var near := Vector3(clampf(p.x, -solid.half.x, solid.half.x), p.y, clampf(p.z, -solid.half.z, solid.half.z))
		var away := p - near
		if away.length() >= radius:
			continue
		if away.length() > 0.001:
			p = near + away.normalized() * radius
		elif solid.half.x - absf(p.x) < solid.half.z - absf(p.z):
			p.x = (1.0 if p.x >= 0.0 else -1.0) * (solid.half.x + radius)
		else:
			p.z = (1.0 if p.z >= 0.0 else -1.0) * (solid.half.z + radius)
		at = solid.at + p.rotated(Vector3.UP, solid.yaw)
	return at


# --- shooting ---

## What a straight line meets first: {"position", "kind": "ground", "wall" or the kind of a solid, "node", "material"}
## or {}. [param skip_roofs]: rays from above ignore roofs that are hidden.
## [param over]: walls of bags near this point do not count: a gun fires over those in front of it.
func cast(from: Vector3, to: Vector3, ignore: Node3D = null, skip_roofs := false, over := Vector3.INF) -> Dictionary:
	var best := {}
	var end := to
	var ground := terrain.raycast(from, end)
	if ground != Vector3.INF:
		best = {"position": ground, "kind": "ground"}
		end = ground
	for building in buildings:
		var start := from
		if skip_roofs and not building.roof_visible:
			var cut := building.position.y + building.model.cut_y * VoxelModel.VOXEL
			if from.y > cut and end.y < cut:
				start = from.lerp(end, (from.y - cut) / (from.y - end.y))
		var beside := Vector2(building.position.x - start.x, building.position.z - start.z)
		var line := Vector2(end.x - start.x, end.z - start.z)
		if absf(beside.cross(line)) > building.wide * 1.42 * line.length() and line.length() > 0.01:
			continue
		var hit := building.raycast(start, end)
		if not hit.is_empty():
			best = {"position": hit["position"], "kind": "wall", "node": building, "material": hit["material"]}
			end = hit["position"]
	var way := Vector2(end.x - from.x, end.z - from.z)
	var long := way.length()
	way = way / long if long > 0.001 else Vector2.ZERO
	for solid in solids + woods.along(from, end):
		var off := Vector2(solid.at.x - from.x, solid.at.z - from.z)
		if absf(off.cross(way)) > solid.half.x + solid.half.z or off.dot(way) < -solid.half.x - solid.half.z:
			continue  # not even near the line
		if solid.fallen or ignore and solid.node == ignore or solid.kind == "wire":  # one can see and shoot through wire
			continue
		if over != Vector3.INF and solid.strength > 0.0 and solid.at.distance_squared_to(over) < FieldGun.OVER_BAGS * FieldGun.OVER_BAGS:
			continue
		var box := AABB(Vector3(-solid.half.x, 0, -solid.half.z), solid.half * 2.0)
		var met: Variant = box.intersects_segment(solid.to_own(from), solid.to_own(end))
		if met != null:
			end = solid.at + (met as Vector3).rotated(Vector3.UP, solid.yaw)
			best = {"position": end, "kind": solid.kind, "node": solid.node, "solid": solid}
	return best


## The first one of the other side on the way, or null.
func person_on(from: Vector3, to: Vector3, side: int) -> PlayerSoldier:
	var way := Vector2(to.x - from.x, to.z - from.z)
	var long := way.length_squared()
	var best: PlayerSoldier = null
	var nearest := 1.0
	for one in people:
		if one.down or one.side == side:
			continue
		var own := Vector2(one.position.x - from.x, one.position.z - from.z)
		var t := own.dot(way) / maxf(long, 0.001)
		if t <= 0.0 or t > nearest or (way * t).distance_squared_to(own) > 0.075:
			continue
		var y := lerpf(from.y, to.y, t) - one.position.y - one.lift
		if y > 0.0 and y < 1.72:
			nearest = t
			best = one
	return best


## One rifle bullet towards a point; returns what it hit ("person" for somebody of the other side).
## [param damage]: what it takes, without it as much as the shooter's rifle.
func bullet(from: Vector3, towards: Vector3, shooter: PlayerSoldier = null, damage := -1.0) -> Dictionary:
	var end := from + (towards - from).normalized() * 120.0
	var hit := cast(from, end)
	var man := person_on(from, hit.get("position", end), shooter.side) if shooter and not people.is_empty() else null
	if man:
		var far := Vector2(man.position.x - from.x, man.position.z - from.z).length()
		var spot := from + (end - from).normalized() * far
		effects.tracer(from, spot)
		effects.burst("dust", spot, (from - spot).normalized(), Color("d8cfae"))
		man.hurt(damage if damage >= 0.0 else shooter.damage, from, shooter)
		return {"position": spot, "kind": "person", "node": man}
	effects.tracer(from, hit.get("position", end))
	if hit.is_empty():
		return hit
	var at: Vector3 = hit["position"]
	var back := (from - at).normalized()
	match hit["kind"]:
		"ground":
			effects.burst("dust", _on_top(at), Vector3.UP, FOAM if _is_wet(at) else Effects.EARTH)
		"wall":
			if not (hit["node"] as VoxelBuilding).has_meta("sturdy"):
				(hit["node"] as VoxelBuilding).explode(at, VoxelBuilding.BULLET)
			effects.burst("dust", at, back, Color("c9b89a"))
			Sounds.at(self, "hit_wall", at, -4.0)
		"vehicle":
			effects.burst("dust", at, back, Color("ffd98a"))
			Sounds.at(self, "ricochet", at, -2.0)
		"target":
			knock_down(hit["solid"], from)
		_:
			effects.burst("dust", at, back, Color("9a7a50"))
			Sounds.at(self, "wood_break", at, -14.0)
			if hit["kind"] == "hq" and from.distance_to(at) < 18.0:  # not by chance from far away
				struck.emit(hit["solid"], 1.0, shooter.side if shooter else 0)
	return hit


## A tank shell. [param power] is one of VoxelBuilding's hits, [param crater] the radius of its hole in the ground.
func shell(from: Vector3, way: Vector3, power: Vector2, crater: float, from_node: Node3D, side := 0,
		by: PlayerSoldier = null, model := "heavy_shell", speed := SHELL_SPEED) -> void:
	var node := SoldierRig.load_model(model, self)
	node.scale = Vector3.ONE * (0.8 if model == "heavy_shell" else 1.3)
	node.transform = Transform3D(Basis.looking_at(way), from)
	_shells.append({"node": node, "way": way.normalized(), "speed": speed, "left": 160.0, "power": power, "crater": crater, "from": from_node, "side": side,
		"over": from_node.position if from_node is FieldGun else Vector3.INF, "by": by})


## A hand grenade in a high arc; it goes off where it lands, or at the wall in its way.
func throw(from: Vector3, to: Vector3, side: int, by: PlayerSoldier) -> void:
	var far := from.distance_to(to)
	lob("grenade", from, to, side, by, 0.55 + far * 0.05, 0.8 + far * 0.17, VoxelBuilding.GRENADE, 0.95, 180.0)


## Anything that flies in an arc, [param high] metres above the straight line in its middle.
func lob(model: String, from: Vector3, to: Vector3, side: int, by: PlayerSoldier, time: float, high: float, power: Vector2, crater: float,
		bite := 130.0) -> void:
	var node := SoldierRig.load_model(model, self)
	node.position = from
	_grenades.append({"node": node, "from": from, "to": to, "t": 0.0, "time": time, "high": high, "power": power, "crater": crater, "bite": bite,
		"spins": model == "grenade", "side": side, "by": by})


func _move_grenades(delta: float) -> void:
	for one: Dictionary in _grenades.duplicate():
		var node: Node3D = one["node"]
		one["t"] = float(one["t"]) + delta
		var time: float = one["time"]
		var k := minf(float(one["t"]) / time, 1.0)
		var from: Vector3 = one["from"]
		var next := from.lerp(one["to"], k) + Vector3.UP * (4.0 * k * (1.0 - k) * float(one["high"]))
		var hit := cast(node.position, next) if k > (0.12 if one["spins"] else 0.5) and k < 1.0 else {}
		if one["spins"]:
			node.rotation = Vector3(float(one["t"]) * 9.0, 0.6, 0)
		elif next.distance_squared_to(node.position) > 0.0001:
			var way := (next - node.position).normalized()
			node.basis = Basis.looking_at(way, Vector3.RIGHT if absf(way.y) > 0.98 else Vector3.UP)
		node.position = next
		if k >= 1.0 or not hit.is_empty():
			explode(hit.get("position", one["to"]), one["power"], one["crater"], hit, one["side"], one["by"], one["bite"])
			node.queue_free()
			_grenades.erase(one)


func _process(delta: float) -> void:
	_move_grenades(delta)
	for flying: Dictionary in _shells.duplicate():
		var node: Node3D = flying["node"]
		var step: Vector3 = flying["way"] * float(flying["speed"]) * delta
		var hit := cast(node.position, node.position + step, flying["from"] if is_instance_valid(flying["from"]) else null, false, flying["over"])
		if int(flying["side"]) != 0:
			var man := person_on(node.position, hit.get("position", node.position + step), flying["side"])
			if man:
				hit = {"position": man.position + Vector3.UP * 0.3, "kind": "person", "node": man}
		flying["left"] = float(flying["left"]) - step.length()
		if not hit.is_empty():
			explode(hit["position"], flying["power"], flying["crater"], hit, flying["side"], flying["by"])
		if not hit.is_empty() or float(flying["left"]) <= 0.0:
			node.queue_free()
			_shells.erase(flying)
		else:
			node.position += step


## A blast: a hole in the ground or in a wall, and everything light around it falls over.
## [param side]: whose it is; it does not hurt its own people.
func explode(at: Vector3, power: Vector2, crater: float, hit := {}, side := 0, by: PlayerSoldier = null, bite := 130.0) -> void:
	effects.flash(at + Vector3.UP * 0.5, 6.0)
	if at.y < water:
		effects.burst("blast", _on_top(at), Vector3.UP, FOAM)
		effects.burst("smoke", _on_top(at), Vector3.UP, Color(0.90, 0.95, 0.96, 0.8))
	else:
		effects.burst("blast", at)
		effects.burst("smoke", at, Vector3.UP, Color(0.35, 0.32, 0.29, 0.8))
	Sounds.at(self, "explosion_big", at, -2.0)
	shaken.emit(at, crater)
	for building in buildings:
		if not building.has_meta("sturdy") and (hit.get("node") == building or _cell(building, at).x >= 0):
			building.explode(at, power)
	if at.y - terrain.height_at(at.x, at.z) < 0.6 and hit.get("kind", "ground") != "wall":
		terrain.crater(at, crater)
	for solid in solids_near(at, crater * 2.4 + 0.1):
		if solid.kind in ["target", "tree", "wire"] and not solid.fallen and solid.at.distance_to(at) < crater * 2.4:
			knock_down(solid, at)
	for solid: Solid in solids.duplicate():
		if solid.strength > 0.0 and solid.holds(Vector3(at.x, solid.at.y + 0.1, at.z), crater * 0.6):
			solid.strength -= crater
			if solid.strength <= 0.0:
				break_up(solid)
		elif solid.kind == "hq" and solid.holds(Vector3(at.x, solid.at.y + 0.1, at.z), crater * 1.5):
			struck.emit(solid, crater * 9.0, side)
	var struck_node: Variant = hit.get("node")
	if struck_node is Tank and (struck_node as Tank).side != side:
		(struck_node as Tank).hurt(crater)
	elif struck_node is LandingCraft and side > 0:
		(struck_node as LandingCraft).hurt(crater)
	var reach := crater * 2.3
	for man: PlayerSoldier in people.duplicate():
		if man.down or man.side == side or side == 0:
			continue
		var far := man.position.distance_to(at)
		if far < reach:
			# whoever stands in a trench is safe from what bursts above
			var shelter := 0.35 if terrain.change_at(man.position.x, man.position.z) < -0.4 and at.y > man.position.y + 0.5 else 1.0
			if shelter == 1.0 and not buildings.is_empty():  # concrete stops a blast outside, not one that comes in
				var roof := roof_over(man.position)
				if roof and roof.kind in Yard.SLITS and roof_over(Vector3(at.x, man.position.y, at.z)) != roof:
					shelter = 0.12
			man.hurt(bite * (1.0 - far / reach * 0.75) * shelter, at, by)


## A fortification falls apart.
func break_up(solid: Solid) -> void:
	effects.burst("smoke", solid.at + Vector3.UP * 0.4, Vector3.UP, Color(0.75, 0.68, 0.52, 0.8))
	effects.burst("dirt", solid.at + Vector3.UP * 0.4, Vector3.UP, Color("b9a272"))
	Sounds.at(self, "sandbag", solid.at, -2.0)
	remove_solid(solid)


## A target tips over and gets up again after a while; a tree stays down and wire is pressed flat.
func knock_down(solid: Solid, from: Vector3) -> void:
	if solid.fallen:
		return
	solid.fallen = true
	if solid.node == null:
		woods.release(solid)
	var node := solid.node
	if solid.kind == "wire":
		node.create_tween().tween_property(node, "scale:y", 0.12, 0.25)
		Sounds.at(self, "wood_break", solid.at, -8.0)
		return
	var before := node.basis
	var away := solid.at - from
	away.y = 0.0
	var axis := Vector3.UP.cross(away.normalized() if away.length() > 0.01 else Vector3.FORWARD).normalized()
	var fall := func(k: float) -> void: node.basis = Basis(axis, k * 1.5) * before
	var tween := node.create_tween()
	Sounds.at(self, "wood_break", solid.at, -6.0)
	if solid.kind == "target":
		tween.tween_method(fall, 0.0, 1.0, 0.25).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_interval(3.5)
		tween.tween_method(fall, 1.0, 0.0, 0.8)
		tween.tween_callback(func() -> void: solid.fallen = false)
	else:
		tween.tween_method(fall, 0.0, 1.0, 1.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _on_part_landed(point: Vector3, voxels: int) -> void:
	effects.burst("smoke", point, Vector3.UP, Color(0.75, 0.70, 0.62, 0.7))
	if voxels > 60:
		Sounds.at(self, "wall_collapse", point, -4.0)
