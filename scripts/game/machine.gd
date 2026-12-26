class_name Machine
extends Node3D
## A machine of the scrapyard. A helper follows ways with it (travel), or the player drives it himself (drive).

## "half", "front" and "back" (metres from the middle to the ends), "axle": how far behind the middle it turns,
## "radius" of its narrowest curve (0: it turns on the spot), "seat" of the driver, where he gets in, and his eyes.
const KINDS := {
	"work_truck": {"half": Vector3(1.1, 1.1, 2.55), "front": 2.6, "back": 2.55, "speed": 6.5, "axle": 1.42, "radius": 3.6,
		"seat": Vector3(-0.36, 1.20, -0.62), "door": Vector3(-1.75, 0, -0.6), "eyes": Vector3(-0.30, 2.05, -1.32), "load": 16},
	"bulldozer": {"half": Vector3(1.15, 0.95, 1.6), "front": 2.45, "back": 1.6, "speed": 2.6, "axle": 0.0, "radius": 0.0,
		"seat": Vector3(0, 1.26, 0.72), "door": Vector3(-1.85, 0, 0.6), "eyes": Vector3(0, 2.05, 0.35), "load": 8},
	"crane": {"half": Vector3(1.36, 1.3, 1.75), "front": 1.75, "back": 1.75, "speed": 1.8, "axle": 0.0, "radius": 0.0,
		"seat": Vector3(0.76, 1.3, -0.95), "door": Vector3(2.1, 0, -0.9), "eyes": Vector3(0.76, 2.2, -1.3), "load": 6},
}
## Seconds for which it waits for somebody who stands in its way, and seconds after which it turns as sharply as it must.
const PATIENCE := 4.0
const LOST := 4.0
## Seconds of work, and of idling with a driver, on a full tank; below DRY somebody should bring a drum, which holds DRUM.
const FULL_TANK := 280.0
const IDLE_TANK := 1500.0
const DRY := 0.3
const DRUM := 0.75
const FUMES := 0.35
const START_FUEL := 0.6
## So many drums stand on the bed of the truck.
const DRUMS := 6

var field: Battlefield
var kind := ""
var rig: MachineRig
var solid: Battlefield.Solid
var yaw := 0.0
var speed := 0.0
## Whoever sits in it: the helper who works with it, or null (the player, or nobody).
var driver: Helper
var crew: SoldierRig
## Pieces of scrap on it, or drums: what it is called in freight. Never both at once.
var cargo := 0
var freight := "scrap"
## Seconds since the player left it: his seat stays free for a while.
var left_alone := 100.0
## Key of what its driver is doing.
var mood := "MOOD_DRIVE"
## What is left in its tank, 0 to 1. It never stops for good: on fumes it only crawls.
var fuel := START_FUEL
## Seconds for which it stays where it is, because somebody brings a drum.
var waits := 0.0
var _data: Dictionary
var _way := PackedVector3Array()
var _backwards := false
var _held := 0.0
var _lost := 0.0
var _nearest := 1000.0
## Turning round in several moves: the side to which the nose goes (0: not now), and seconds left of this move.
var _backing := 0.0
var _shunted := 0.0
var _tilt := Vector2.ZERO
var _engine: AudioStreamPlayer3D
var _load: Node3D
var _load_shown := 0.0
var _drums: Array[Node3D] = []
var _drums_shown := 0.0
var _label: Label3D
var _ruts := 0.0
var _cough := 0.0
var _t := 0.0


func _init(on: Battlefield, what: String) -> void:
	field = on
	kind = what
	_data = KINDS[kind]
	rig = MachineRig.new(kind)
	rig.mount(1.0)
	add_child(rig)
	_label = Yard.make_sign(self, Vector3(0, 3.2, 0))
	_label.font_size = 40
	match kind:
		"work_truck":
			_load = heap(Vector3(0.98, 1.45, 1.18), 46, 3)
			_load.position = Vector3(0, 1.12, 1.20)
			for i in DRUMS:
				var drum := FuelDepot.make_drum()
				add_child(drum)
				@warning_ignore("integer_division")
				drum.position = Vector3(0.62 * (i % 3 - 1), 1.10, 0.75 + 0.66 * (i / 3))
				drum.rotation.y = i * 1.1
				drum.hide()
				_drums.append(drum)
		"bulldozer":
			_load = heap(Vector3(1.25, 0.95, 0.75), 26, 5)
			_load.position = Vector3(0, 0, -2.75)
	if _load:
		add_child(_load)
		_load.hide()


## A pile of scrap: half of its width, its height and half of its length.
static func heap(size: Vector3, count: int, number: int, flat := 0.45) -> Node3D:
	var s := LowPoly.new()
	s.prism(Vector3.ZERO, size.x * 1.02, size.x * flat, size.y * 0.80, 10, Color("4a4038"), Basis.IDENTITY, Vector2(1.0, size.z / size.x))
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var big := clampf(size.x * 0.75, 0.75, 1.9)
	for i in count:
		var angle := rng.randf() * TAU
		var far := sqrt(rng.randf()) * 0.98
		var high := size.y * clampf((1.0 - far) / (1.0 - flat), 0.04, 1.0) * rng.randf_range(0.82, 1.0)
		var at := Vector3(cos(angle) * far * size.x, high, sin(angle) * far * size.z)
		var turned := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.BACK, rng.randf_range(-0.7, 0.7))
		var color: Color = [Yard.RUST, Yard.IRON, Yard.RUST.darkened(0.25), Color("59646c"), Color("6b7143"), Color("8d7b52")][rng.randi() % 6]
		color = color.darkened(0.22)
		match i % 5:
			0, 4:  # a girder
				var long := rng.randf_range(0.7, 1.3) * big
				for y: float in [-0.06, 0.06]:
					s.box(at + turned * Vector3(0, y * big, 0), Vector3(long, 0.028 * big, 0.12 * big), color, turned)
				s.box(at, Vector3(long, 0.12 * big, 0.03 * big), color.darkened(0.2), turned)
			1:
				s.box(at, Vector3(rng.randf_range(0.5, 0.9) * big, 0.03, rng.randf_range(0.4, 0.7) * big), color, turned)
			2:
				s.prism(at, 0.21 * big, 0.21 * big, 0.10 * big, 9, color, turned * Basis(Vector3.RIGHT, rng.randf_range(0.6, 1.6)))
			3:
				s.prism(at, 0.05 * big, 0.05 * big, rng.randf_range(0.6, 1.1) * big, 6, color, turned * Basis(Vector3.RIGHT, rng.randf_range(0.5, 1.5)))
	var holder := Node3D.new()
	s.attach(holder)
	return holder


func place(at: Vector3, turned: float) -> void:
	yaw = turned
	solid = field.add_solid("vehicle", self, at, yaw, _data["half"])
	_settle(1.0)


func place_again(at: Vector3, turned: float) -> void:
	yaw = turned
	_put(at, 0.0, 0.0)
	_settle(1.0)


func step(delta: float) -> void:
	_t += delta
	if crew == null:
		left_alone += delta
		speed = 0.0
	if _load:
		_load_shown = move_toward(_load_shown, 0.0 if carries("fuel") else float(cargo) / room(), delta * 1.2)
		_drums_shown = minf(_drums_shown + delta * 2.0, cargo) if carries("fuel") else 0.0
		for i in _drums.size():
			_drums[i].visible = i < roundi(_drums_shown)
		_load.visible = _load_shown > 0.01
		_load.scale = Vector3(1.0, maxf(_load_shown, 0.05), 1.0) if kind == "work_truck" else Vector3.ONE * lerpf(0.35, 1.0, _load_shown)
	waits -= delta
	if crew:
		fuel = maxf(0.0, fuel - delta / (FULL_TANK if absf(speed) > 0.1 or _strain() > 0.0 else IDLE_TANK))
	_puff(delta)
	_label.visible = cargo > 0 or fuel < DRY or crew == null and driver == null
	_label.text = "%d/%d" % [cargo, room()] if cargo > 0 else tr("SIGN_NO_DRIVER") if crew == null and driver == null else ""
	if fuel < DRY:
		_label.text = (tr("SIGN_LOW_FUEL").format({"left": ceili(fuel * 100.0)}) if fuel > 0.0 else tr("SIGN_NO_FUEL")) + "\n" + _label.text
	_label.modulate = Color("ffb35c") if fuel < DRY else Color("f7f0d6")
	if _engine:
		var work := clampf(absf(speed) / float(_data["speed"]) + _strain(), 0.0, 1.0)
		_engine.pitch_scale = lerpf(_engine.pitch_scale, 0.75 + 0.4 * work, 1.0 - exp(-delta * 4.0))
		_engine.volume_db = lerpf(_engine.volume_db, -20.0 + 8.0 * work, 1.0 - exp(-delta * 4.0))
	_pose_crew()


func _strain() -> float:
	return 0.3 if kind == "bulldozer" and cargo > 0 else 0.0


## An engine on its last drops coughs black smoke.
func _puff(delta: float) -> void:
	_cough -= delta
	if fuel <= 0.0 and crew and _cough <= 0.0:
		_cough = randf_range(1.2, 2.4)
		field.effects.burst("smoke", to_global(Vector3(0.4, 1.9, -float(_data["front"]) * 0.5)), Vector3.UP, Color(0.16, 0.15, 0.14, 0.8))


## How fast it goes and works: slowly without fuel.
func pace() -> float:
	return 1.0 if fuel > 0.0 else FUMES


func wants_fuel() -> bool:
	return fuel < 1.0 - DRUM * 0.5


func runs_dry() -> bool:
	return fuel < DRY


func refuel() -> void:
	fuel = minf(1.0, fuel + DRUM)


## Metres from a point to its side.
func far(at: Vector3) -> float:
	var p := solid.to_own(at)
	var half: Vector3 = _data["half"]
	return Vector2(maxf(absf(p.x) - half.x, 0.0), maxf(absf(p.z) - half.z, 0.0)).length()


func room() -> int:
	return DRUMS if carries("fuel") else int(_data["load"])


func carries(what: String) -> bool:
	return cargo > 0 and freight == what


## Whether one more piece of this kind fits on it.
func takes(what: String) -> bool:
	return cargo == 0 or freight == what and cargo < room()


func put(what: String, count := 1) -> void:
	if cargo == 0:
		freight = what
	cargo += count


func is_on_wheels() -> bool:
	return float(_data["radius"]) > 0.0


func ahead() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, yaw)


## The point in front where a blade pushes, and the middle of a bed.
func tip() -> Vector3:
	return position + ahead() * float(_data["front"])


func bed() -> Vector3:
	return position - ahead() * 1.2


# --- by itself ---

func go(points: PackedVector3Array, backwards := false) -> void:
	_way = points.duplicate()
	_backwards = backwards
	_lost = 0.0
	_nearest = 1000.0


func stop() -> void:
	_way.clear()


func there() -> bool:
	return _way.is_empty()


static func flat_far(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Follows its way like something with wheels (or tracks). True once it is there.
func travel(delta: float, pace_ := 1.0) -> bool:
	if _way.is_empty():
		speed = move_toward(speed, 0.0, delta * 6.0)
		return true
	if waits > 0.0:
		speed = move_toward(speed, 0.0, delta * 6.0)
		_put(position + ahead() * speed * delta, 0.0, speed * delta)
		_settle(delta)
		return false
	var axle: float = _data["axle"]
	var radius: float = _data["radius"]
	var me := position - ahead() * axle
	me.y = 0.0
	if radius > 0.0:
		_leave_behind(me)
	while _way.size() > 1 and flat_far(me, _way[0]) < (2.4 if radius > 0.0 else 0.7):
		_way.remove_at(0)
	var way := ahead() * (-1.0 if _backwards else 1.0)
	var to := _way[0] - me
	to.y = 0.0
	var far := to.length()
	if _way.size() == 1 and (far < 0.12 or far < 1.6 and to.dot(way) <= 0.0):
		_way.clear()
		speed = 0.0
		return true
	var left := far
	for i in range(1, _way.size()):
		left += flat_far(_way[i], _way[i - 1])
	if left < _nearest - 0.2:
		_nearest = left
		_lost = 0.0
	elif _held <= 0.0:
		_lost += delta
	var off := way.signed_angle_to(to, Vector3.UP)
	if radius > 0.0 and not _backwards and _shunt(delta, me, off):
		return false
	var top := float(_data["speed"]) * pace_ * pace() * (0.5 if _backwards else 1.0)
	var wanted := minf(top, 0.5 + left * 1.1) * clampf(1.15 - absf(off) * 0.6, 0.3, 1.0)
	if radius == 0.0 and absf(off) > 0.35:
		wanted = 0.0
	if _in_the_way(way):
		_held += delta
		if _held < PATIENCE:
			wanted = 0.0
	else:
		_held = 0.0
	speed = move_toward(speed, wanted * (-1.0 if _backwards else 1.0), delta * (3.0 if wanted > absf(speed) else 8.0))
	var most := 0.9 if radius == 0.0 else maxf(absf(speed) / radius, 1.2 if _lost > LOST else 0.0)
	var turn := clampf(off, -most * delta, most * delta)
	if _held > 0.0 and _held < PATIENCE:
		turn = 0.0
	me += way * absf(speed) * delta
	yaw = wrapf(yaw + turn, -PI, PI)
	_put(me + ahead() * axle, turn, speed * delta)
	_settle(delta)
	return false


## Forgets the points that it has passed already, though not exactly.
func _leave_behind(me: Vector3) -> void:
	var nearest := 0
	var along := 0.0
	for i in range(1, mini(_way.size(), 16)):
		along += flat_far(_way[i], _way[i - 1])
		if along > 8.0:
			break
		if flat_far(me, _way[i]) < flat_far(me, _way[nearest]):
			nearest = i
	for i in nearest:
		_way.remove_at(0)


## What lies behind is not reached in circles: it backs up with the wheels turned until the nose points there.
func _shunt(delta: float, me: Vector3, off: float) -> bool:
	if _backing == 0.0:
		if absf(off) < 1.35 or _shunted > 0.0:
			_shunted -= delta
			return false
		_backing = signf(off)
		_shunted = 3.5
	_shunted -= delta
	speed = move_toward(speed, -2.4, delta * 5.0)
	var turn := _backing * absf(minf(speed, 0.0)) / float(_data["radius"]) * delta
	var next := me + ahead() * speed * delta
	var at := next + Vector3.FORWARD.rotated(Vector3.UP, yaw + turn) * float(_data["axle"])
	if absf(off) < 0.6 or _shunted <= 0.0 or _in_the_way(-ahead()) or not _fits(at, yaw + turn, true) and _fits(position, yaw, true):
		_backing = 0.0
		_shunted = 2.0  # now forward for a while
		return false
	yaw = wrapf(yaw + turn, -PI, PI)
	_put(at, turn, speed * delta)
	_settle(delta)
	return true


func _in_the_way(way: Vector3) -> bool:
	var end: float = _data["back"] if _backwards else _data["front"]
	var spot := position + way * (end + 1.0)
	for man in field.people:
		if not man.down and flat_far(man.position, spot) < 1.4:
			return true
	for other in field.solids:
		if other.kind == "vehicle" and other != solid and flat_far(other.at, position) < 9.0 \
				and other.holds(Vector3(spot.x, other.at.y + 0.5, spot.z), 0.7):
			return true
	return false


## The last few centimetres to exactly this place. True once it stands there.
func align(delta: float, at: Vector3, turned: float) -> bool:
	var by := angle_difference(yaw, turned)
	var step_ := clampf(by, -delta * 0.7, delta * 0.7)
	yaw += step_
	var next := position.move_toward(Vector3(at.x, position.y, at.z), delta * 0.8)
	_put(next, step_, 0.0)
	_settle(delta)
	return absf(by) < 0.01 and flat_far(position, at) < 0.03


func _put(at: Vector3, turn: float, by: float) -> void:
	position = Vector3(at.x, position.y, at.z)
	solid.at = position
	solid.yaw = yaw
	var side: float = _data["half"].x
	var tracks := float(_data["radius"]) == 0.0
	rig.roll(by - (turn * side if tracks else 0.0), by + (turn * side if tracks else 0.0))
	_ruts += absf(by)
	if tracks and _ruts > 0.4:
		_ruts = 0.0
		for x: float in [-0.9, 0.9]:
			field.terrain.rut(position + Vector3(x, 0, 1.0).rotated(Vector3.UP, yaw))


# --- by the player ---

## [param throttle] and [param steer] (to the right) go from -1 to 1.
func drive(delta: float, throttle: float, steer: float) -> void:
	var wanted := throttle * float(_data["speed"]) * pace() * (0.5 if throttle < 0.0 else 1.0)
	speed = move_toward(speed, wanted, delta * (3.5 if absf(wanted) > absf(speed) else 8.0))
	var axle: float = _data["axle"]
	var radius: float = _data["radius"]
	var turn := -steer * delta * (speed / radius if radius > 0.0 else 0.9)
	var me := position - ahead() * axle + ahead() * speed * delta
	var next := me + Vector3.FORWARD.rotated(Vector3.UP, yaw + turn) * axle
	if (speed != 0.0 or turn != 0.0) and not _fits(next, yaw + turn, speed < 0.0) and _fits(position, yaw, speed < 0.0):
		speed = 0.0
		_settle(delta)
		return
	yaw = wrapf(yaw + turn, -PI, PI)
	_put(next, turn, speed * delta)
	_settle(delta)


## Whether nothing hard is where it would stand. The bulldozer simply pushes trees and wire over.
func _fits(at: Vector3, turned: float, _back: bool) -> bool:
	var edge := field.terrain.reach() - 2.0
	var wide: float = _data["half"].x
	var around := field.solids_near(at, 9.0)
	field.woods.near(at, 5.0, around)
	for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for i in 8:
			if absf(x) < 1.0 and i > 0 and i < 7:
				continue
			var p := at + Vector3(x * wide, 0, lerpf(-float(_data["front"]), _data["back"], i / 7.0)).rotated(Vector3.UP, turned)
			if absf(p.x) > edge or absf(p.z) > edge or field.is_deep(p.x, p.z) or field.wall_at(p + Vector3.UP * 0.8):
				return false
			for other in around:
				if other == solid or other.fallen or not other.holds(Vector3(p.x, other.at.y + 0.2, p.z)):
					continue
				if other.kind == "wire" or kind == "bulldozer" and other.kind == "tree":
					field.knock_down(other, position)
				else:
					return false
	return true


## Lies down on the ground.
func _settle(delta: float) -> void:
	var half: Vector3 = _data["half"]
	var x := half.x * 0.8
	var z := half.z * 0.68
	var high := {}
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var at := position + Vector3(sx * x, 0, sz * z).rotated(Vector3.UP, yaw)
			high[Vector2(sx, sz)] = field.terrain.height_at(at.x, at.z)
	var fl: float = high[Vector2(-1, -1)]
	var fr: float = high[Vector2(1, -1)]
	var bl: float = high[Vector2(-1, 1)]
	var br: float = high[Vector2(1, 1)]
	var soft := 1.0 if delta >= 1.0 else 1.0 - exp(-delta * 7.0)
	_tilt = _tilt.lerp(Vector2(atan2(fl + fr - bl - br, z * 4.0), atan2(fr + br - fl - bl, x * 4.0)), soft)
	position.y = lerpf(position.y, (fl + fr + bl + br) * 0.25, soft)
	basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _tilt.x) * Basis(Vector3.BACK, _tilt.y)


# --- the driver ---

func door() -> Vector3:
	return position + (_data["door"] as Vector3).rotated(Vector3.UP, yaw)


func hatch() -> Vector3:
	return to_global(_data["seat"])


func eyes() -> Vector3:
	return to_global(_data["eyes"])


func board(man: SoldierRig) -> void:
	crew = man
	add_child(crew)
	crew.position = (_data["seat"] as Vector3) - Vector3(0, 0.6, 0)
	crew.rotation = Vector3.ZERO
	_engine = Sounds.at(self, "tank_loop" if kind != "work_truck" else "truck_loop", Vector3.UP, -20.0, true)
	_engine.stream = _engine.stream.duplicate()
	(_engine.stream as AudioStreamOggVorbis).loop = true
	_engine.play()
	_pose_crew()


func leave() -> SoldierRig:
	var out := crew
	crew = null
	left_alone = 0.0
	stop()
	if out:
		remove_child(out)
		out.transform = Transform3D.IDENTITY
	if _engine:
		_engine.queue_free()
		_engine = null
	return out


func _pose_crew() -> void:
	if crew:
		var jolt := sin(_t * 9.0) * 0.012
		crew.pose_sit(Vector3(-0.22, 0.98 + jolt, -0.42), Vector3(0.18, 0.98 - jolt, -0.44), sin(_t * 0.7) * 0.35)
