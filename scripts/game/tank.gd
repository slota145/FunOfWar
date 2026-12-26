class_name Tank
extends Node3D
## A tank to drive: tracks, a turret that follows the aim, a gun, and enough weight to go through a wall.

## Hatch: where the commander stands, from the ground in the middle of the tank.
const KINDS := {
	"medium_tank": {"speed": 7.0, "turn": 1.25, "turret": 0.9, "reload": 2.8, "power": VoxelBuilding.SHELL, "crater": 1.15,
		"hatch": Vector3(0.36, 2.98, 0.24), "half": Vector3(1.45, 1.35, 2.5), "strength": 5.5},
	"heavy_tank": {"speed": 4.6, "turn": 0.85, "turret": 0.6, "reload": 4.2, "power": VoxelBuilding.HEAVY_SHELL, "crater": 1.6,
		"hatch": Vector3(0.475, 2.9, 0.07), "half": Vector3(1.75, 1.35, 2.9), "strength": 12.0},
}
## Shells took its last strength.
signal destroyed
## Just before that: whoever sits inside jumps out, if somebody helps him.
signal bailed

## Seconds of driving, and of standing with a running engine, on a full tank; below DRY somebody should bring a drum.
const FULL_TANK := 220.0
const IDLE_TANK := 1200.0
const DRY := 0.3
const DRUM := 0.5
const FUMES := 0.3
const START_FUEL := 0.6
## The share of its strength that one piece of scrap gives back.
const PATCH := 0.25
## Metres a second out of the factory.
const LEAVE_PACE := 1.7

const LOWEST := deg_to_rad(-9.0)
const TOP := deg_to_rad(22.0)

var field: Battlefield
var rig: TankRig
var kind := "medium_tank"
var solid: Battlefield.Solid
var speed := 0.0
## Someone is inside, the engine runs.
var crew: SoldierRig
## 1: ours, -1: theirs, 0: nobody's. [member health] in craters of the shells that hit it.
var side := 0
var health := 1000000.0
var strength := 1000000.0
var wrecked := false
## The player when he fires, for the score.
var gunner: PlayerSoldier
## Ours from the factory: it burns fuel, gets repaired, and a helper drives it. See Armour.
var enlisted := false
var fuel := 1.0
var driver: Helper
## Seconds since the player left it: his seat stays free for a while.
var left_alone := 100.0
## Seconds for which it stays where it is, because somebody brings something.
var waits := 0.0
## Key of what its driver is doing.
var mood := "MOOD_TANK"
## Metres that it still has to go straight ahead to be out of the factory.
var leaving := 0.0
var turret_yaw := 0.0
var barrel_pitch := 0.0
var _data: Dictionary
var _yaw := 0.0
var _tilt := Vector2.ZERO
var _since := 100.0
var _wants_shot := 0.0
var _crush := 0.0
var _way := 0.0
var _engine: AudioStreamPlayer3D
var _loaded_heard := true
var _label: Label3D
var _cough := 0.0
var _held := 0.0
var _t := 0.0


func _init(on: Battlefield, tank_kind := "medium_tank") -> void:
	field = on
	kind = tank_kind
	_data = KINDS[kind.trim_prefix("enemy_")].duplicate()
	rig = TankRig.new(kind)
	add_child(rig)


## Another crew loads at another pace.
func set_reload(seconds: float) -> void:
	_data["reload"] = seconds


func place(at: Vector3, yaw: float) -> void:
	_yaw = yaw
	var half: Vector3 = _data["half"]
	solid = field.add_solid("vehicle", self, at, yaw, half)
	_settle(1.0)


const CREEP := 1.5
const CREEP_TURN := 0.6


## Ours from now on, fresh from the factory.
func enlist() -> void:
	enlisted = true
	side = 1
	fuel = START_FUEL
	strength = _data["strength"]
	health = strength
	_label = Yard.make_sign(self, Vector3(0, 4.0, 0))
	_label.font_size = 40


## Every frame, whoever drives it: fuel, what is written above it, and the way out of the factory.
func tend(delta: float, lonely: bool) -> void:
	if wrecked:
		_label.hide()
		return
	waits -= delta
	if crew:
		fuel = maxf(0.0, fuel - delta / (FULL_TANK if absf(speed) > 0.1 else IDLE_TANK))
	else:
		left_alone += delta
	if leaving > 0.0:
		_leave_hall(delta)
	_cough -= delta
	if _cough <= 0.0 and (fuel <= 0.0 and crew or health < strength * 0.5):
		_cough = randf_range(1.2, 2.4)
		field.effects.burst("smoke", to_global(Vector3(0.4, 1.9, 1.8)), Vector3.UP, Color(0.16, 0.15, 0.14, 0.8))
	var words := PackedStringArray()
	if fuel < DRY:
		words.append(tr("SIGN_LOW_FUEL").format({"left": ceili(fuel * 100.0)}) if fuel > 0.0 else tr("SIGN_NO_FUEL"))
	if is_damaged():
		words.append(tr("SIGN_DAMAGED").format({"left": ceili(health / strength * 100.0)}))
	if lonely:
		words.append(tr("SIGN_NO_DRIVER"))
	_label.text = "\n".join(words)
	_label.visible = not words.is_empty()
	_label.modulate = Color("ffb35c") if fuel < DRY or is_damaged() else Color("f7f0d6")


## Straight out through the gate; whoever stands in front of it has time to step aside.
func _leave_hall(delta: float) -> void:
	var ahead := -basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var nose := position + ahead * (float(_data["half"].z) + 0.8)
	if waits <= 0.0 and field.people.any(func(m: PlayerSoldier) -> bool: return not m.down and Machine.flat_far(m.position, nose) < 1.3):
		_held += delta
		if _held < 3.0:
			return
	else:
		_held = 0.0
	var by := minf(LEAVE_PACE * delta, leaving)
	leaving -= by
	if leaving <= 0.0:
		leaving = 0.0
	position += ahead * by
	rig.roll(by, by)
	solid.at = position
	_settle(delta)


## Carefully into a narrow pit, guided by hand signals: there is no room for steering. True when it stands there.
func creep_to(delta: float, at: Vector3, yaw: float, aim: Vector3, trigger: bool) -> bool:
	var by := Vector3(at.x - position.x, 0, at.z - position.z)
	var turn := clampf(angle_difference(_yaw, yaw), -CREEP_TURN * delta, CREEP_TURN * delta)
	var there := by.length() < 0.05 and absf(turn) < 0.001
	if waits <= 0.0 and not there:
		var move := by.limit_length(CREEP * pace() * delta)
		position += move
		_yaw += turn
		var ahead := move.dot(Vector3.FORWARD.rotated(Vector3.UP, _yaw))
		rig.roll(ahead - turn * float(_data["half"].x), ahead + turn * float(_data["half"].x))
	speed = 0.0
	step(delta, 0.0, 0.0, aim, trigger)
	return there


func is_damaged() -> bool:
	return enlisted and not wrecked and health < strength * 0.97


func patch() -> void:
	health = minf(strength, health + strength * PATCH)


func wants_fuel() -> bool:
	return enlisted and not wrecked and fuel < 1.0 - DRUM * 0.5


func runs_dry() -> bool:
	return enlisted and not wrecked and fuel < DRY


func refuel() -> void:
	fuel = minf(1.0, fuel + DRUM)


func pace() -> float:
	return 1.0 if fuel > 0.0 else FUMES


## Metres from a point to its side.
func far(at: Vector3) -> float:
	var p := solid.to_own(at)
	var half: Vector3 = _data["half"]
	return Vector2(maxf(absf(p.x) - half.x, 0.0), maxf(absf(p.z) - half.z, 0.0)).length()


## Where its driver climbs up.
func door() -> Vector3:
	return position + Vector3(-float(_data["half"].x) - 0.55, 0, 0.5).rotated(Vector3.UP, _yaw)


func stop() -> void:
	speed = 0.0


## [param throttle] and [param steer] (to the right) go from -1 to 1, [param aim] is a point in the world.
func step(delta: float, throttle: float, steer: float, aim: Vector3, trigger: bool) -> void:
	_t += delta
	_since += delta
	_wants_shot = 1.2 if trigger else _wants_shot - delta
	var top: float = _data["speed"] * pace()
	if waits > 0.0:
		throttle = 0.0
	var wanted := throttle * top * (0.55 if throttle < 0.0 else 1.0)
	speed = move_toward(speed, wanted, delta * (5.0 if absf(wanted) > absf(speed) else 9.0))
	var turn := -steer * float(_data["turn"]) * delta
	_drive(delta, turn)
	_settle(delta)
	_aim(delta, aim)
	if _wants_shot > 0.0 and _since >= float(_data["reload"]) and _on_target(aim):
		_fire()
	if not _loaded_heard and _since > float(_data["reload"]) - 1.0:
		_loaded_heard = true
		Sounds.at(self, "cannon_load", Vector3.UP * 2.0, -8.0)
	if _engine:
		var work := clampf(absf(speed) / top + absf(steer) * 0.4, 0.0, 1.0)
		_engine.pitch_scale = lerpf(_engine.pitch_scale, 0.7 + 0.45 * work, 1.0 - exp(-delta * 4.0))
		_engine.volume_db = lerpf(_engine.volume_db, -13.0 + 8.0 * work, 1.0 - exp(-delta * 4.0))
	_pose_crew()


func _drive(delta: float, turn: float) -> void:
	var half: Vector3 = _data["half"]
	var forward := Vector3.FORWARD.rotated(Vector3.UP, _yaw + turn)
	var next := position + forward * speed * delta
	var edge := field.terrain.reach() - 3.5
	next.x = clampf(next.x, -edge, edge)
	next.z = clampf(next.z, -edge, edge)
	# feel around with points along the edges
	var bumps := PackedVector3Array()
	var stuck := false
	var ends := PackedFloat32Array()
	if absf(speed) > 0.05:
		ends.append(-half.z * signf(speed))
	var feelers := PackedVector3Array()
	for z in ends:
		for i in 9:
			feelers.append(Vector3(lerpf(-half.x, half.x, i / 8.0), 0, z))
	if turn != 0.0:
		for x: float in [-half.x, half.x]:
			for i in 7:
				feelers.append(Vector3(x, 0, lerpf(-half.z, half.z, i / 6.0)))
	var building: VoxelBuilding = null
	for feeler in feelers:
		var at := next + feeler.rotated(Vector3.UP, _yaw + turn)
		for high: float in [0.75, 1.15, 1.6]:
			var met := field.wall_at(at + Vector3.UP * high)
			if met and met.has_meta("sturdy"):
				stuck = true
			elif met:
				building = met
				bumps.append(at + Vector3.UP * high)
		stuck = stuck or field.is_deep(at.x, at.z)
		for other in field.solids_near(at, 5.0):
			if other == solid or other.fallen or not other.holds(at + Vector3.UP * 0.5):
				continue
			if other.kind in ["tree", "target", "wire"]:
				field.knock_down(other, position)
			else:
				stuck = true
	if building:
		_crush -= delta
		if _crush <= 0.0:
			_crush = 0.2
			var middle := Vector3.ZERO
			for bump in bumps:
				middle += bump / bumps.size()
			building.damage(bumps[randi() % bumps.size()], 0.75, 11.0)
			building.damage(middle, 0.75, 11.0)
			field.effects.burst("dust", middle, -forward * signf(speed), Color("c9b89a"))
			if randf() < 0.3:
				Sounds.at(field, "hit_wall", middle, -4.0)
		speed = clampf(speed, -1.2, 1.2)
		stuck = true
	if stuck:
		if not building:
			speed = 0.0
		next = position
		turn = 0.0
	var moved := (next - position).length() * signf(speed)
	position = Vector3(next.x, position.y, next.z)
	_yaw += turn
	rig.roll(moved - turn * half.x, moved + turn * half.x)
	_way += absf(moved) + absf(turn)
	if _way > 0.22:
		_way = 0.0
		for x: float in [-1.45, -1.2, -0.95, 0.95, 1.2, 1.45]:
			field.terrain.rut(to_global(Vector3(x * half.x / 1.45, 0, 1.2)))
	solid.at = position
	solid.yaw = _yaw


## Lies down on the ground under both tracks.
func _settle(delta: float) -> void:
	var half: Vector3 = _data["half"]
	var x := half.x * 0.8
	var z := half.z * 0.68
	var high := {}
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var sum := 0.0
			for k: float in [0.4, 1.0]:
				var at := position + Vector3(sx * x, 0, sz * z * k).rotated(Vector3.UP, _yaw)
				sum += field.floor_at(at.x, at.z, position.y, 0.6)
			high[Vector2(sx, sz)] = sum * 0.5
	var fl: float = high[Vector2(-1, -1)]
	var fr: float = high[Vector2(1, -1)]
	var bl: float = high[Vector2(-1, 1)]
	var br: float = high[Vector2(1, 1)]
	var soft := 1.0 if delta >= 1.0 else 1.0 - exp(-delta * 7.0)
	var kick := 0.05 * exp(-_since * 6.0) * cos(turret_yaw)
	_tilt = _tilt.lerp(Vector2(atan2(fl + fr - bl - br, z * 1.4 * 2.0) + kick, atan2(fr + br - fl - bl, x * 4.0)), soft)
	position.y = lerpf(position.y, (fl + fr + bl + br) * 0.25, soft)
	basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _tilt.x) * Basis(Vector3.BACK, _tilt.y)


## The turn and the pitch the gun needs to look at a point.
func _wanted(aim: Vector3) -> Vector2:
	var own := to_local(aim) - rig.turret_rest()
	var barrel := to_local(rig.barrel_transform().origin)
	var flat := Vector2(own.x, own.z).length()
	return Vector2(atan2(-own.x, -own.z),
		clampf(atan2(to_local(aim).y - barrel.y, maxf(flat - 0.8, 1.0)), LOWEST, TOP))


func _aim(delta: float, aim: Vector3) -> void:
	var wanted := _wanted(aim)
	var most := float(_data["turret"]) * delta
	turret_yaw = wrapf(turret_yaw + clampf(angle_difference(turret_yaw, wanted.x), -most, most), -PI, PI)
	barrel_pitch = move_toward(barrel_pitch, wanted.y, most * 0.6)
	var recoil := 0.42 * smoothstep(0.7, 0.0, _since)
	rig.aim(turret_yaw, barrel_pitch, recoil)


func _on_target(aim: Vector3) -> bool:
	var wanted := _wanted(aim)
	return absf(angle_difference(turret_yaw, wanted.x)) < 0.035 and absf(barrel_pitch - wanted.y) < 0.035


func _fire() -> void:
	_since = 0.0
	_wants_shot = 0.0
	_loaded_heard = false
	var barrel := rig.barrel_transform()
	var way := -barrel.basis.z.normalized()
	var muzzle := rig.muzzle()
	field.shell(muzzle, way, _data["power"], _data["crater"], self, side, gunner)
	field.effects.flash(muzzle)
	field.effects.burst("smoke", muzzle, way)
	field.shaken.emit(position, 0.8)
	Sounds.at(field, "cannon_shot", muzzle, 0.0)
	# the empty case leaves through the hatch
	get_tree().create_timer(0.55, false).timeout.connect(func() -> void:
		field.effects.throw_case("heavy_shell_case", hatch() + Vector3.UP * 0.1, _yaw, basis * Vector3(1.6, 2.6, 1.0), 0.8))


func hurt(amount: float) -> void:
	if wrecked:
		return
	health -= amount
	if health > 0.0:
		return
	wrecked = true
	speed = 0.0
	bailed.emit()
	var top := hatch()
	field.effects.burst("blast", top, Vector3.UP, Color("4a4238"))
	field.effects.burst("smoke", top, Vector3.UP, Color(0.2, 0.19, 0.18, 0.85))
	var out := leave()
	if out:
		out.queue_free()
	rig.aim(turret_yaw + 0.25, LOWEST, 0.3)
	var burnt: StandardMaterial3D = LowPoly.material().duplicate()
	burnt.albedo_color = Color(0.36, 0.34, 0.32)
	for mesh: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = burnt
	var smoke := Effects.particles(self, 14, 3.2, 0.42, Color(0.2, 0.19, 0.18, 0.6), false, to_local(top))
	smoke.direction = Vector3.UP
	smoke.spread = 10.0
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 1.6
	smoke.gravity = Vector3(0.3, 0.3, 0)
	destroyed.emit()


# --- the crew ---

## Top of the commander's hatch in the world; it turns with the turret.
func hatch() -> Vector3:
	return _hatch_place().origin


func _hatch_place() -> Transform3D:
	return rig.turret_transform() * Transform3D(Basis.IDENTITY, (_data["hatch"] as Vector3) - rig.turret_rest())


func board(commander: SoldierRig) -> void:
	crew = commander
	if _engine == null:
		_engine = Sounds.at(self, "tank_loop", Vector3.UP, -16.0, true)
		_engine.stream = _engine.stream.duplicate()
		(_engine.stream as AudioStreamOggVorbis).loop = true
		_engine.play()
	add_child(crew)
	_pose_crew()


func leave() -> SoldierRig:
	var out := crew
	crew = null
	left_alone = 0.0
	gunner = null
	if out:
		remove_child(out)
		out.transform = Transform3D.IDENTITY
	if _engine:
		_engine.queue_free()
		_engine = null
	speed = 0.0
	return out


## The commander stands in the hatch up to his belt, hands on its rim.
func _pose_crew() -> void:
	if crew == null:
		return
	crew.global_transform = _hatch_place() * Transform3D(Basis.IDENTITY, Vector3(0, -0.92, 0))
	var sway := sin(_t * 7.0) * 0.01 * absf(speed)
	crew.pose_work(0.12 + sway, 0.0, Vector3(-0.30, 1.0, -0.24), Vector3(0.30, 1.0, -0.24))


func ready_share() -> float:
	return clampf(_since / float(_data["reload"]), 0.0, 1.0)
