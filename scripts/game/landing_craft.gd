class_name LandingCraft
extends Node3D
## A boat of the invasion: it comes from the ships, runs aground, drops its ramp, and out they go. Then it backs off
## for the next ones. Shells can sink it on the way; the crew swims home, wet and offended.

## A soldier or the tank has reached the beach.
signal landed(man: PlayerSoldier, at: Vector3)
signal rolled_out(tank: Tank, at: Vector3)
signal sunk(boat: LandingCraft)
## Nobody needs it any more.
signal gone(boat: LandingCraft)

## "bow": metres from the middle to the ramp, "strength": craters of the shells it can take.
const KINDS := {
	"landing_boat": {"bow": 3.5, "deck": -0.12, "pace": 4.6, "strength": 2.0, "half": Vector3(1.45, 0.75, 3.5), "hinge": 1.7},
	"tank_ferry": {"bow": 4.7, "deck": 0.0, "pace": 3.6, "strength": 3.2, "half": Vector3(2.1, 1.0, 4.9), "hinge": 2.15},
}
const BACKWARDS := 3.4
## Turn of the open ramp, and how long it falls.
const OPEN := 1.82
const DROP := 0.55
## One jumps out after another, seconds; and the walk down the ramp.
const NEXT_MAN := 0.42
const WALK_OUT := 1.0
const ROLL_OUT := 3.4
## From here on they come, and here they vanish again.
const FAR := -112.0
const SWIM := 13.0
const SHOUTS: Array[String] = ["SWIM_1", "SWIM_2", "SWIM_3", "SWIM_4", "SWIM_5"]

var field: Battlefield
var kind := "landing_boat"
var solid: Battlefield.Solid
var health := 1.0
## Those on board; they are nobody's target until they are on the beach.
var men: Array[PlayerSoldier] = []
var tank: Tank
## "sail", "drop", "unload", "leave" or "sink".
var state := "sail"
var water := 0.0
## Where its middle comes to rest.
var goal := Vector3.ZERO
var _data: Dictionary
var _skeleton: Skeleton3D
var _ramp := 0.0
var _t := randf() * 10.0
var _since := 0.0
var _seats: Array[Vector3] = []
## On their way down the ramp: [man, seconds].
var _going: Array[Array] = []
var _tank_out := -1.0
var _swimmers: Array[Node3D] = []
var _engine: AudioStreamPlayer3D


## [param goal_at]: the point in front of which it runs aground.
func _init(on: Battlefield, what: String, goal_at: Vector3, high: float) -> void:
	field = on
	kind = what
	water = high
	_data = KINDS[kind]
	health = _data["strength"]
	var model := SoldierRig.load_model(kind, self)
	_skeleton = model.find_children("*", "Skeleton3D")[0]
	goal = Vector3(goal_at.x, water, goal_at.z - float(_data["bow"]))
	rotation.y = PI


func _ready() -> void:
	solid = field.add_solid("boat", self, Vector3(goal.x, water, FAR), PI, _data["half"])
	_engine = Sounds.at(self, "boat_engine", Vector3.UP, -10.0, true)
	_engine.stream = _engine.stream.duplicate()
	(_engine.stream as AudioStreamOggVorbis).loop = true
	_engine.play()
	_set_ramp(0.0)


## They stand in two rows; those in front leave first.
func take(crowd: Array[PlayerSoldier]) -> void:
	for man in crowd:
		var i := men.size()
		@warning_ignore("integer_division")
		var seat := Vector3((-0.48 if i % 2 else 0.48) + randf_range(-0.08, 0.08), _data["deck"], -float(_data["bow"]) + 1.25 + i / 2 * 0.98 + randf_range(-0.1, 0.1))
		men.append(man)
		_seats.append(seat)
		add_child(man)
		man.position = seat
		man.rotation.y = randf_range(-0.25, 0.25)
		man.rig.pose_stand(randf() * 6.0)


func take_tank(one: Tank) -> void:
	tank = one
	add_child(one)
	one.position = Vector3(0, float(_data["deck"]) + 0.05, -1.5)


func is_afloat() -> bool:
	return state != "sink"


## Whether it still brings somebody: only then is it worth a shell.
func is_loaded() -> bool:
	return is_afloat() and (not men.is_empty() or tank != null)


## Where one aims at it.
func hull() -> Vector3:
	return position + Vector3(0, 0.55, 0)


func step(delta: float) -> void:
	_t += delta
	_since += delta
	match state:
		"sail":
			_sail(delta)
		"drop":
			_set_ramp(minf(1.0, _ramp + delta / DROP * (0.35 + _ramp * 1.6)))
			if _ramp >= 1.0:
				_go_on("unload")
				Sounds.at(field, "ramp_drop", _bow(1.4), -3.0)
				field.effects.burst("blast" if tank else "smoke", _bow(1.6), Vector3.UP, Battlefield.FOAM)
		"unload":
			_unload(delta)
		"leave":
			_set_ramp(maxf(0.0, _ramp - delta * 0.6))
			_move(minf(BACKWARDS, _since * 1.2) * -delta)
			if position.z < FAR:
				_vanish()
		"sink":
			_sink(delta)
	if state != "sink":
		var rough := 0.35 if state in ["drop", "unload"] else 1.0
		position.y = water + 0.09 * rough * sin(_t * 1.35)
		rotation.x = (0.025 * sin(_t * 1.1) + (0.035 if state == "sail" else 0.0)) * rough
		rotation.z = 0.03 * rough * sin(_t * 0.83)
	solid.at = Vector3(position.x, water - 0.4, position.z)


func _go_on(next: String) -> void:
	state = next
	_since = 0.0


## In the space of the boat the bow is at -z; it is turned around and comes south.
func _bow(before := 0.0) -> Vector3:
	return Vector3(position.x, water, position.z + float(_data["bow"]) + before)


func _move(by: float) -> void:
	position.z += by


func _sail(delta: float) -> void:
	var left := goal.z - position.z
	_move(minf(left, float(_data["pace"]) * clampf(left * 0.28, 0.25, 1.0) * delta))
	if randf() < delta * 5.0:
		field.effects.burst("dust", _bow(0.2) + Vector3(randf_range(-1.2, 1.2), 0.1, 0), Vector3.UP, Battlefield.FOAM)
	if left < 0.08:
		_go_on("drop")


func _set_ramp(share: float) -> void:
	_ramp = share
	_skeleton.set_bone_pose_rotation(_skeleton.find_bone("ramp"), Quaternion(Vector3.RIGHT, -OPEN * share))


func _unload(delta: float) -> void:
	for one: Array in _going.duplicate():
		var man: PlayerSoldier = one[0]
		one[1] = float(one[1]) + delta
		var k := float(one[1]) / WALK_OUT
		var from: Vector3 = one[2]
		var hinge := Vector3(from.x, _data["deck"], -float(_data["bow"]) - 0.1)
		var end := hinge + Vector3(0, 0, -float(_data["hinge"]) * 0.9)
		var ground := to_global(end)
		end.y = field.terrain.height_at(ground.x, ground.z) - position.y
		man.position = from.lerp(hinge, minf(k * 2.0, 1.0)) if k < 0.5 else hinge.lerp(end, k * 2.0 - 1.0)
		man.rotation.y = lerp_angle(man.rotation.y, 0.0, delta * 8.0)
		man.rig.pose_walk(float(one[1]) * 1.9)
		if k >= 1.0:
			_going.erase(one)
			remove_child(man)
			man.rotation = Vector3(0, PI, 0)
			landed.emit(man, ground)
	if not men.is_empty() and _since > NEXT_MAN:
		_since = 0.0
		_going.append([men.pop_front(), 0.0, _seats.pop_front()])
	if tank:
		_roll_out(delta)
	elif men.is_empty() and _going.is_empty() and _since > 1.2:
		_go_on("leave")


func _roll_out(delta: float) -> void:
	if _since < 0.5:
		return
	_tank_out = maxf(_tank_out, 0.0) + delta
	var k := smoothstep(0.0, 1.0, _tank_out / ROLL_OUT)
	var from := Vector3(0, float(_data["deck"]) + 0.05, -1.5)
	var out := Vector3(0, 0, -float(_data["bow"]) - float(_data["hinge"]) - 1.9)
	var before := tank.position.z
	tank.position.z = lerpf(from.z, out.z, k)
	# both ends of its tracks lie on the deck, on the ramp or on the ground
	var high := func(z: float) -> float:
		var at := to_global(Vector3(0, 0, z))
		var ground := field.terrain.height_at(at.x, at.z) - position.y
		var into := (-float(_data["bow"]) - z) / float(_data["hinge"])
		return maxf(ground, lerpf(from.y, ground, clampf(into, 0.0, 1.0)) if into < 1.0 else ground)
	var front: float = high.call(tank.position.z - 1.7)
	var back: float = high.call(tank.position.z + 1.7)
	tank.position.y = (front + back) * 0.5
	tank.rotation.x = atan2(front - back, 3.4)
	tank.rig.roll(before - tank.position.z, before - tank.position.z)
	if _tank_out >= ROLL_OUT:
		var one := tank
		var at := to_global(tank.position)
		tank = null
		remove_child(one)
		_since = 0.0
		rolled_out.emit(one, at)


# --- the end of a boat ---

## [param amount]: the crater of the shell that hit it.
func hurt(amount: float) -> void:
	if not is_afloat():
		return
	health -= amount
	field.effects.burst("smoke", hull(), Vector3.UP, Color(0.25, 0.25, 0.26, 0.8))
	Sounds.at(field, "ricochet", hull(), 0.0)
	if health > 0.0:
		return
	_go_on("sink")
	_engine.stop()
	Sounds.at(field, "boat_sinks", position, 2.0)
	field.effects.burst("blast", hull(), Vector3.UP, Battlefield.FOAM)
	field.solids.erase(solid)
	var shouted := false
	for one: Array in _going:
		men.append(one[0])
	_going.clear()
	for man in men:
		var at := man.global_position
		remove_child(man)
		field.add_child(man)
		man.position = Vector3(at.x + randf_range(-1.6, 1.6), water - 1.2, at.z + randf_range(-1.0, 1.0))
		man.rotation = Vector3(-0.35, randf_range(-0.5, 0.5), 0)  # away from here
		man.rig.rifle.hide()
		_swimmers.append(man)
		if not shouted:
			shouted = true
			var words := Yard.make_sign(man, Vector3(0, 2.2, 0))
			words.text = tr(SHOUTS[randi() % SHOUTS.size()])
			words.create_tween().tween_property(words, "modulate:a", 0.0, 1.0).set_delay(4.5)
	men.clear()
	sunk.emit(self)


## Bow up, like in the pictures, and the crew paddles home.
func _sink(delta: float) -> void:
	var k := clampf(_since / 7.0, 0.0, 1.0)
	rotation.x = lerpf(0.0, 0.95, smoothstep(0.0, 0.6, k))
	rotation.z = 0.25 * smoothstep(0.1, 0.8, k)
	position.y = water - 5.5 * k * k
	visible = k < 1.0
	if k < 0.9 and randf() < delta * 9.0:
		field.effects.burst("dust", Vector3(position.x + randf_range(-1.5, 1.5), water + 0.1, position.z + randf_range(-2.5, 2.5)), Vector3.UP, Battlefield.FOAM)
	for i in _swimmers.size():
		var man: PlayerSoldier = _swimmers[i]
		var way := -man.basis.z
		man.position += Vector3(way.x, 0, way.z).normalized() * delta * (1.3 + 0.12 * (i % 4))
		man.position.y = water - 1.12 + 0.07 * sin(_t * 3.0 + i * 1.3)
		man.rig.pose_walk(_t * 1.4 + i)
		if randf() < delta * 1.2:
			field.effects.burst("dust", Vector3(man.position.x, water + 0.1, man.position.z), Vector3.UP, Battlefield.FOAM)
	if _since > SWIM:
		_vanish()


func _vanish() -> void:
	for man in _swimmers:
		man.queue_free()
	_swimmers.clear()
	field.solids.erase(solid)
	gone.emit(self)
	queue_free()
