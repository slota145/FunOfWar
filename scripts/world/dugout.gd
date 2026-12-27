class_name Dugout
extends Node3D
## Pits for guns, machine guns, mortars and tanks: how deep and wide they are, where people dig, what fits in,
## and the boards along their walls. The front is at -Z, the way in at +Z. The walls that count are soil.

## "deep": voxels; "ramp": metres at the back that get shallow; "front": voxels of soil in front, "sides": beside it;
## "takes": what can stand in it.
const PITS := {
	"pit_mg": {"deep": 2, "ramp": 0.5, "front": 1, "sides": 2, "takes": ["nest"]},
	"pit_mortar": {"deep": 4, "ramp": 1.0, "front": 1, "sides": 1, "takes": ["mortar"]},
	"pit_gun": {"deep": 2, "ramp": 0.8, "front": 0, "sides": 2, "takes": ["gun", "heavy_gun"]},
	"pit_tank": {"deep": 4, "ramp": 2.4, "front": 1, "sides": 1, "takes": []},
}
const GRID := 0.6
const BITE := 0.52
## The soil lands so far beside the edge that no bite reaches it again.
const RIM := 0.95
## How near a gun jumps into its pit.
const PULL := 2.4
const SECTION := 0.6
const THICK := 0.05
const SEEN := 75.0

var field: Battlefield
## Finished ones: {"kind", "at", "yaw", "half", "node"}.
var pits: Array[Dictionary] = []
## Bunkers with room for a gun or a machine gun, which pull it in like a pit does: {"kind", "at", "yaw", "house", "takes"}.
var halls: Array[Dictionary] = []


func _init(on: Battlefield) -> void:
	field = on
	field.shaken.connect(func(at: Vector3, crater: float) -> void: _blast.call_deferred(at, crater))


static func is_pit(kind: String) -> bool:
	return PITS.has(kind)


## Where to dig, and how deep (w, in voxels).
static func spots(kind: String, at: Vector3, yaw: float, half: Vector3) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var data: Dictionary = PITS[kind]
	var wide := half - Vector3(0.48, 0, 0.48)
	var nx := ceili(wide.x * 2.0 / GRID)
	var nz := ceili(wide.z * 2.0 / GRID)
	for i in nx + 1:
		for k in nz + 1:
			var own := Vector3(lerpf(-wide.x, wide.x, float(i) / nx), 0, lerpf(-wide.z, wide.z, float(k) / nz))
			var p := at + own.rotated(Vector3.UP, yaw)
			out.append(Vector4(p.x, p.y, p.z, _depth(data, own.z, half.z)))
	return out


static func _depth(data: Dictionary, z: float, half_z: float) -> int:
	var deep: int = data["deep"]
	var up := clampf((z - half_z + float(data["ramp"])) / float(data["ramp"]), 0.0, 1.0)
	return clampi(ceili(deep * (1.0 - up)), 1, deep)


## The last touch of the shovel: straight walls, square corners and an even floor.
func square(kind: String, at: Vector3, yaw: float, half: Vector3) -> void:
	var step := Terrain.VOXEL
	var wide := ceili(Vector2(half.x, half.z).length() / step)
	var middle := Vector3(floorf(at.x / step) + 0.5, 0, floorf(at.z / step) + 0.5) * step
	for x in range(-wide, wide + 1):
		for z in range(-wide, wide + 1):
			var p := middle + Vector3(x, 0, z) * step
			var own := (p - Vector3(at.x, 0, at.z)).rotated(Vector3.UP, -yaw)
			if absf(own.x) <= half.x and absf(own.z) <= half.z:
				var by := roundi((at.y - field.terrain.height_at(p.x, p.z)) / step) - _depth(PITS[kind], own.z, half.z)
				if by != 0:
					field.terrain.shift(p.x, p.z, by)


## Where the soil of a bite may go: beside the pit and in front of it, {"at", "most"}.
static func rims(kind: String, at: Vector3, yaw: float, half: Vector3, from: Vector3) -> Array[Dictionary]:
	var own := (from - at).rotated(Vector3.UP, -yaw)
	var side := 1.0 if own.x >= 0.0 else -1.0
	var out: Array[Dictionary] = [{"own": Vector3(side * (half.x + RIM), 0, own.z), "most": PITS[kind]["sides"]}]
	if int(PITS[kind]["front"]) > 0:
		out.append({"own": Vector3(own.x, 0, -half.z - RIM), "most": PITS[kind]["front"]})
	for one in out:
		one["at"] = at + (one["own"] as Vector3).rotated(Vector3.UP, yaw)
	return out


static func far(pit: Dictionary, at: Vector3) -> float:
	var p := (at - (pit["at"] as Vector3)).rotated(Vector3.UP, -float(pit["yaw"]))
	var half: Vector3 = pit["half"]
	return Vector2(maxf(absf(p.x) - half.x, 0.0), maxf(absf(p.z) - half.z, 0.0)).length()


## The nearest pit made for this kind of thing, or {}.
func pit_for(kind: String, at: Vector3) -> Dictionary:
	var best := {}
	var nearest := PULL
	for pit in pits:
		var away := Machine.flat_far(pit["at"], at)
		if kind in PITS[pit["kind"]]["takes"] and away < nearest:
			nearest = away
			best = pit
	nearest = PULL * 1.3
	for hall in halls_for(kind):
		var away := Machine.flat_far(hall["at"], at)
		if away < nearest:
			nearest = away
			best = hall
	return best


## Bunkers that stand and have room for this kind of thing.
func halls_for(kind: String) -> Array[Dictionary]:
	return halls.filter(func(hall: Dictionary) -> bool:
		return hall["takes"] == kind and is_instance_valid(hall["house"]) and (hall["house"] as VoxelBuilding).integrity() > Yard.RUIN)


## The bunker in which a thing at this place stands, or {}.
func hall_at(kind: String, at: Vector3) -> Dictionary:
	for hall in halls_for(kind):
		if Machine.flat_far(hall["at"], at) < 0.3:
			return hall
	return {}


## Whether a point lies in a pit that is no place for this kind.
func in_the_way(kind: String, at: Vector3) -> bool:
	return pits.any(func(pit: Dictionary) -> bool: return far(pit, at) < 0.05 and not kind in PITS[pit["kind"]]["takes"])


# --- boards ---

func add(kind: String, at: Vector3, yaw: float, half: Vector3) -> void:
	var pit := {"kind": kind, "at": at, "yaw": yaw, "half": half, "node": null, "torn": [] as Array[Vector3]}
	pits.append(pit)
	_board(pit)


func mend() -> void:
	for pit in pits:
		if not (pit["torn"] as Array).is_empty():
			(pit["torn"] as Array).clear()
			_board(pit)


func _blast(at: Vector3, crater: float) -> void:
	for pit in pits:
		if crater > 0.7 and far(pit, at) < crater + 0.3:
			(pit["torn"] as Array).append(Vector3(at.x, crater + 0.35, at.z))
			field.effects.burst("dirt", at + Vector3.UP * 0.4, Vector3.UP, TrenchLining.WOOD[0])
			_board(pit)


## Measures the hole and puts boards in front of its three walls; where a blast tore them out, they are missing.
func _board(pit: Dictionary) -> void:
	if pit["node"]:
		(pit["node"] as Node3D).queue_free()
		pit["node"] = null
	var at: Vector3 = pit["at"]
	var yaw: float = pit["yaw"]
	var half: Vector3 = pit["half"]
	var s := LowPoly.new()
	var count := 0
	# each wall: the way out to it, the way along it, how far it is, and half of its length
	for wall: Array in [[Vector3.FORWARD, Vector3.RIGHT, half.z, half.x], [Vector3.LEFT, Vector3.FORWARD, half.x, half.z],
			[Vector3.RIGHT, Vector3.FORWARD, half.x, half.z]]:
		var out: Vector3 = wall[0]
		var along: Vector3 = wall[1]
		var sections := maxi(1, roundi(float(wall[3]) * 2.0 / SECTION))
		var long := float(wall[3]) * 2.0 / sections
		var parts: Array[Dictionary] = []
		var line := 100.0
		for i in sections:
			var middle := (i + 0.5) * long - float(wall[3])
			var world := at + (out * float(wall[2]) + along * middle).rotated(Vector3.UP, yaw)
			if (pit["torn"] as Array).any(func(t: Vector3) -> bool: return Vector2(t.x - world.x, t.z - world.z).length() < t.y):
				continue
			var edges: Array[float] = []
			var top := 100.0
			var low := _height(at, yaw, out * (float(wall[2]) - 0.7) + along * middle)
			for share: float in [-0.35, 0.0, 0.35]:
				var off := float(wall[2]) - 0.7
				var foot := _height(at, yaw, out * off + along * (middle + share * long))  # it may lie on the ramp
				while off < float(wall[2]) + 0.7:
					var there := _height(at, yaw, out * off + along * (middle + share * long))
					if there > foot + 0.2:
						edges.append(off)
						top = minf(top, _height(at, yaw, out * (off + 0.12) + along * (middle + share * long)))
						break
					off += 0.05
			if edges.size() < 3:
				continue
			line = minf(line, edges.min())
			parts.append({"i": i, "at": middle, "low": low, "top": minf(top, low + 1.4), "deep": edges.max()})
		for part in parts:
			var low: float = float(part["low"]) - at.y
			var high: float = float(part["top"]) - at.y + 0.05
			var rows := clampi(roundi((high - low) / 0.26), 1, 5)
			var row := (high - low) / rows
			var turned := Basis(Vector3.UP, atan2(-along.z, along.x))
			var number: int = part["i"]
			for r in rows:
				@warning_ignore("integer_division")
				var tone := TrenchLining.WOOD[((number + r * 2) / 3 + r) % 4]
				s.box(out * (line - THICK * 0.5) + along * float(part["at"]) + Vector3.UP * (low + row * (r + 0.5)), Vector3(long, row - 0.022, THICK), tone, turned)
			s.box(out * (line + 0.01) + along * float(part["at"]) + Vector3.UP * ((low + high) * 0.5 - 0.03), Vector3(long, high - low - 0.08, 0.02), Color("33261b"), turned)
			var back := float(part["deep"]) + 0.1 - line
			if back > 0.12:  # soil in the notches behind them
				s.box(out * (line + back * 0.5) + along * float(part["at"]) + Vector3.UP * (high - 0.13), Vector3(long, 0.06, back), TrenchLining.SOIL, turned)
			if number % 2 == 0:
				s.box(out * (line - THICK - 0.03) + along * (float(part["at"]) - long * 0.4) + Vector3.UP * ((low + high) * 0.5 + 0.04),
						Vector3(0.09, high - low + 0.10, 0.07), TrenchLining.WOOD[3], turned)
			count += 1
	if count == 0:
		return
	var node: MeshInstance3D = s.attach(self, at)
	node.rotation.y = yaw
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = SEEN
	pit["node"] = node


func _height(at: Vector3, yaw: float, own: Vector3) -> float:
	var p := at + own.rotated(Vector3.UP, yaw)
	return field.terrain.height_at(p.x, p.z)
