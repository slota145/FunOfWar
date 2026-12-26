class_name TrenchLining
extends Node3D
## Boards along the walls of the trenches and slats on their floor. They only look nice: the walls that count are soil.
## Every stretch measures the real hole, so its boards leave gaps where another trench joins, and a blast tears them out.

## Length of a section, and rows of boards in it.
const SECTION := 0.5
const ROWS := 4
const THICK := 0.045
## How far a bite of the shovel reaches past the end of a stretch.
const PAST := 0.38
## A wall is where the ground is so much higher than the floor; nobody looks for it farther away than this.
const WALL := 0.4
const FARTHEST := 0.85
const NEAREST := 0.24
## The wall behind the step for the riflemen: where to look for it, and how high the step is at most.
const BEHIND_STEP := 0.62
const STEP_HIGH := 0.75
const STEP := -2.0
const SEEN := 75.0
const WOOD: Array[Color] = [Color("7a5636"), Color("70502f"), Color("80603c"), Color("664828")]
const SOIL := Color("7f5630")


class Stretch:
	var at := Vector3.ZERO
	var yaw := 0.0
	var half := 1.0
	## How much of it is boarded, 0 to 1.
	var done := 0.0
	var broken := {}
	var node: MeshInstance3D

	func spot(x: float, z: float) -> Vector3:
		return at + Vector3(x, 0, z).rotated(Vector3.UP, yaw)

	func sections() -> int:
		return maxi(1, roundi(half * 2.0 / SECTION))


var field: Battlefield
var stretches: Array[Stretch] = []


func _init(on: Battlefield) -> void:
	field = on
	field.shaken.connect(func(at: Vector3, crater: float) -> void: _blast.call_deferred(at, crater))


## Boards a stretch of a trench as far as [param done] says; a second call for the same place goes on with it.
func board(at: Vector3, yaw: float, half: float, done := 1.0) -> Stretch:
	var one: Stretch
	for other in stretches:
		if Machine.flat_far(other.at, at) < 0.05 and absf(angle_difference(other.yaw, yaw)) < 0.01:
			one = other
	if one == null:
		one = Stretch.new()
		one.at = at
		one.yaw = yaw
		one.half = half
		stretches.append(one)
	if done <= one.done:
		return one
	one.done = done
	_build(one)
	if done >= 1.0:  # neighbours may have to make room
		for other in stretches:
			if other != one and Machine.flat_far(other.at, at) < other.half + half + 1.5:
				_build(other)
	return one


## New boards where the hole is still a trench.
func mend() -> void:
	for one in stretches:
		if not one.broken.is_empty():
			one.broken.clear()
			_build(one)


func _blast(at: Vector3, crater: float) -> void:
	for one in stretches:
		if Machine.flat_far(one.at, at) > one.half + crater + 1.0:
			continue
		var count := one.sections()
		var torn := false
		for i in count:
			var middle := one.spot(((i + 0.5) / count * 2.0 - 1.0) * one.half, 0.0)
			if not one.broken.has(i) and Machine.flat_far(middle, at) < crater + 0.35:
				one.broken[i] = true
				torn = true
		if torn:
			field.effects.burst("dirt", at + Vector3.UP * 0.4, Vector3.UP, WOOD[0])
			Sounds.at(field, "wood_break", at, -7.0)
			_build(one)


## How far from the middle line the ground rises like a wall, or INF.
func _edge(one: Stretch, x: float, z: float, along: bool, from: float, floor_: float) -> float:
	var off := from
	while off <= from + FARTHEST:
		var p := one.spot(x + (off if along else 0.0) * signf(x), 0.0) if along else one.spot(x, off * z)
		if field.terrain.height_at(p.x, p.z) > floor_ + WALL:
			return off
		off += 0.04
	return INF


func _build(one: Stretch) -> void:
	if one.node:
		one.node.queue_free()
		one.node = null
	var count := one.sections()
	var ready := ceili(one.done * count - 0.001)
	var long := one.half * 2.0 / count
	# does the trench go on past its ends?
	var past := {}
	for end: float in [-1.0, 1.0]:
		var p := one.spot(end * (one.half + PAST + 0.35), 0.0)
		var here := one.spot(end * (one.half - 0.1), 0.0)
		past[end] = field.terrain.height_at(p.x, p.z) > field.terrain.height_at(here.x, here.z) + WALL
	# the walls, measured section by section
	var parts: Array[Dictionary] = []
	var line := {-1.0: FARTHEST, 1.0: FARTHEST, STEP: 1.5}
	for i in ready:
		if one.broken.has(i):
			continue
		var a := -one.half + i * long - (PAST if i == 0 and past[-1.0] else 0.0)
		var b := -one.half + (i + 1) * long + (PAST if i == count - 1 and past[1.0] else 0.0)
		var middle := one.spot((a + b) * 0.5, 0.15)
		var floor_ := field.terrain.height_at(middle.x, middle.z)
		parts.append({"i": i, "a": a, "b": b, "floor": floor_, "side": 0.0})
		var on_step := one.spot((a + b) * 0.5, -BEHIND_STEP)
		var step := field.terrain.height_at(on_step.x, on_step.z)
		var has_step := step > floor_ + 0.3 and step < floor_ + STEP_HIGH
		if has_step:
			parts.append({"i": i, "a": a, "b": b, "floor": step, "side": 0.0, "step": true})
		for side: float in [-1.0, 1.0, STEP] if has_step else [-1.0, 1.0]:
			var foot := step if side == STEP else floor_
			# a longer first or last section goes round a corner: each half of it for itself
			var cuts: Array[float] = [a, b]
			if b - a > long * 1.2:
				cuts.insert(1, a + PAST if i == 0 and past[-1.0] else b - PAST)
			for k in cuts.size() - 1:
				var edges: Array[float] = []
				var tops: Array[float] = []
				for share: float in [0.12, 0.5, 0.88]:
					var x := lerpf(cuts[k], cuts[k + 1], share)
					var edge := _edge(one, x, signf(side), false, BEHIND_STEP if side == STEP else 0.12, foot)
					if edge < INF:
						edges.append(edge)
						var rim := one.spot(x, (edge + 0.1) * signf(side))
						tops.append(field.terrain.height_at(rim.x, rim.z))
				if edges.size() < 2:
					continue
				line[side] = minf(line[side], edges.min())
				parts.append({"i": i + k * 7, "a": cuts[k], "b": cuts[k + 1], "floor": foot, "side": side, "top": minf(tops.min(), floor_ + 1.3), "deep": edges.max()})
	if parts.is_empty():
		return
	for side: float in line:
		line[side] = clampf(line[side] - 0.03, NEAREST, 0.6 if side == -1.0 else 1.3)
	var s := LowPoly.new()
	var base := one.at.y
	for part in parts:
		var low := float(part["floor"]) - base
		var middle := (float(part["a"]) + float(part["b"])) * 0.5
		var size := float(part["b"]) - float(part["a"])
		var number: int = part["i"]
		var side: float = part["side"]
		if side == 0.0:
			if part.has("step"):
				# two long boards to stand on
				for k in 2:
					var deep: float = (line[STEP] - line[-1.0]) * 0.5
					s.box(Vector3(middle, low + 0.012, -line[-1.0] - deep * (k + 0.5)), Vector3(size, 0.035, deep - 0.03), WOOD[(number / 3 + k * 2) % 4])
				continue
			for k in 2:
				var wide: float = line[-1.0] + line[1.0]
				s.box(Vector3(lerpf(part["a"], part["b"], 0.27 + 0.48 * k), low + 0.012, (line[1.0] - line[-1.0]) * 0.5),
						Vector3(size * 0.40, 0.03, wide - 0.04), WOOD[(number * 3 + k) % 4].darkened(0.12))
			continue
		var z: float = line[side]
		var high := float(part["top"]) - base + 0.05
		var rows := clampi(roundi((high - low) / 0.26), 1, ROWS)
		var row := (high - low) / rows
		var number_of_side := 1 if side > 0.0 else 0
		side = signf(side)
		for r in rows:
			@warning_ignore("integer_division")
			var tone := WOOD[((number + r * 2) / 3 + r + number_of_side) % 4]  # a board is three sections long
			var lean := 0.005 * (r % 3)
			s.box(Vector3(middle, low + row * (r + 0.5), side * (z + THICK * 0.5 - lean)), Vector3(size, row - 0.022, THICK), tone)
		# dark behind the gaps between the boards, and soil in the notches behind them
		s.box(Vector3(middle, (low + high) * 0.5 - 0.03, side * (z + THICK + 0.01)), Vector3(size, high - low - 0.08, 0.02), Color("33261b"))
		if float(part["deep"]) > z + 0.08:
			var back := float(part["deep"]) + 0.06
			s.box(Vector3(middle, high - 0.13, side * (z + back + THICK) * 0.5), Vector3(size, 0.06, back - z), SOIL)
		if number % 2 == 0 and high - low > 0.6 or part["side"] == STEP and number % 2 == 0:
			s.box(Vector3(part["a"] + 0.05, (low + high) * 0.5 + 0.03, side * (z - 0.03)), Vector3(0.085, high - low + 0.10, 0.07), WOOD[3])
	# the walls at closed ends
	for end: float in past:
		var i := 0 if end < 0.0 else count - 1
		if not past[end] or i >= ready or one.broken.has(i):
			continue
		var here := one.spot(end * (one.half - 0.05), 0.2)
		var floor_ := field.terrain.height_at(here.x, here.z)
		var edge := _edge(one, end * (one.half - 0.2), 0.0, true, 0.0, floor_)
		if edge == INF:
			continue
		var x := end * (one.half - 0.2 + edge - 0.03)
		var rim := one.spot(x + end * 0.14, 0.0)
		var low := floor_ - base
		var high := minf(field.terrain.height_at(rim.x, rim.z), floor_ + 1.3) - base + 0.05
		var row := (high - low) / ROWS
		var wide: float = line[-1.0] + line[1.0]
		for r in ROWS:
			s.box(Vector3(x, low + row * (r + 0.5), (line[1.0] - line[-1.0]) * 0.5), Vector3(THICK, row - 0.022, wide), WOOD[(r * 3 + i) % 4])
		var step_at := one.spot(end * (one.half - 0.05), -BEHIND_STEP)
		var step := field.terrain.height_at(step_at.x, step_at.z)
		if step > floor_ + 0.3 and step < floor_ + STEP_HIGH and step - base < high - 0.1:
			var tall := high - (step - base)
			for r in 2:
				s.box(Vector3(x, step - base + tall * (r + 0.5) / 2.0, -(line[-1.0] + line[STEP]) * 0.5), Vector3(THICK, tall / 2.0 - 0.022, line[STEP] - line[-1.0]), WOOD[(r + i) % 4])
	one.node = s.attach(self, one.at)
	one.node.rotation.y = one.yaw
	one.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	one.node.visibility_range_end = SEEN
