class_name PlayerSoldier
extends Node3D
## A soldier who can do everything the player needs: walks, climbs, shoots, digs, carries and works.
## The helpers are the same soldiers, moved by their own heads.

## Somebody or something took his last strength.
signal fell(man: PlayerSoldier, by: PlayerSoldier)
signal was_hurt(from: Vector3)

const SPEED := 3.7
## With something in the arms.
const LADEN_SPEED := 2.7
const ROLLING_SPEED := 2.3
const RADIUS := 0.28
const CLIMB := 1.6
const RELOAD := 1.6
## Digging is quicker here than in the model's own pace.
const DIG_PACE := 1.7
const REACH := 1.5
## Guns: seconds until the next burst, bullets of a burst and seconds between them, the share of [member damage],
## how much wider the shots of a helper stray, rounds in the pouches, and the muzzle in the gun's own space.
const GUNS := {
	"rifle": {"model": "rifle", "reload": RELOAD, "burst": 1, "pace": 0.0, "damage": 1.0, "stray": 1.0, "load": 20, "muzzle": 0.66},
	"smg": {"model": "submachine_gun", "reload": 1.5, "burst": 10, "pace": 0.1, "damage": 0.5, "stray": 1.5, "load": 90, "muzzle": 0.5},
	"launcher": {"model": "rocket_launcher", "reload": 4.5, "burst": 1, "pace": 0.0, "damage": 1.0, "stray": 0.5, "load": 4, "muzzle": 0.7},
}
## Grenades in a pouch, how far they fly, and the seconds of a throw and of the moment when the hand lets go.
const GRENADES := 3
const THROW := 17.0
const THROW_TIME := 0.9
const LET_GO := 0.45
## With empty pouches there is only what he finds in his pockets: everything takes so many times longer.
const HUNGER := 2.6
## And that many bullets at once.
const SCRAPED := 3
const DUCK := -0.68
const ROCKET_SPEED := 38.0

var field: Battlefield
var rig: SoldierRig
var tool := "rifle"
## The gun in his hands and all that he has.
var gun := "rifle"
var kit: Array[String] = ["rifle"]
## Rounds for each gun; empty: they never run out.
var ammo := {}
## -1: he has no pouch for them.
var grenades := -1
## Shots so far.
var fired := 0
## Rifles are up all the time in the views from behind and from the eyes.
var always_aims := false
var pitch := 0.0
var walking := false
## 1: ours, -1: theirs. Only those in Battlefield.people can be hit.
var side := 1
var health := 100.0
## Knocked out and gone from the field for now.
var down := false
## What one of his bullets takes.
var damage := 34.0
var speed := SPEED
## In a trench he steps up to shoot over its bank: metres.
var lift := 0.0
## He keeps his head down behind bags.
var ducks := false
var _t := 0.0
var _walk := 0.0
var _fall := 0.0
var _since := 100.0
var _dig := -1.0
var _dug := 0
var _bolt_heard := true
## Bullets left of this burst.
var _mag := 0
var _throw := -1.0
var _throw_at := Vector3.ZERO
var _pin: Node3D
var _step := 0.0
## What he carries: "", "scrap", "ammo"..., or "fuel": a drum that he rolls in front of him.
var cargo := ""
var _cargo_node: Node3D
var _toil := ""
var _toil_t := 0.0
var _hammer := MeshInstance3D.new()

## Kinds of work: seconds of one stroke and the part of it at which the tool lands.
const TOIL := {
	"rummage": [1.1, 0.7], "hammer": [0.55, 0.5], "pat": [0.7, 0.5],
	"dig": [SoldierRig.DIG_TIME / DIG_PACE, 0.28], "pump": [0.9, 0.55], "refuel": [0.9, 0.6],
}


## [param look]: the name of a soldier in assets/models.
var _rumble: AudioStreamPlayer3D


func _init(on: Battlefield, look := "soldier") -> void:
	field = on
	rig = SoldierRig.new(look)
	add_child(rig)
	_hammer.mesh = _make_hammer()
	_hammer.material_override = LowPoly.material()
	_hammer.hide()
	rig.skeleton.add_child(_hammer)


## [param move]: direction in the world (up to length 1), [param aim]: the point he looks at.
func step(delta: float, move: Vector3, aim: Vector3, trigger: bool) -> void:
	_t += delta
	_since += delta
	if _toil != "":
		_stop_toil()
	if cargo != "":
		trigger = false
	var digging := _dig >= 0.0
	if digging:
		move = Vector3.ZERO
	_walk_on(delta, move)
	var to := aim - position
	_step_up(delta, to, trigger or always_aims or _since < 0.5)
	var aims := always_aims or trigger or _since < 2.4 or digging
	if cargo != "":
		aims = always_aims
	var facing := Vector3(to.x, 0, to.z) if aims else move
	if facing.length() > 0.15:
		rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), 1.0 - exp(-delta * (30.0 if always_aims else 14.0)))
	var flat := Vector2(to.x, to.z).length()
	var wanted := clampf(atan2(to.y - 1.35 - lift, maxf(flat, 0.6)), -1.0, 1.0)
	pitch = lerpf(pitch, wanted if aims and tool == "rifle" else 0.0, 1.0 - exp(-delta * 16.0))
	if cargo != "":
		pass  # both hands are full
	elif tool == "rifle":
		if _since >= reload():
			_mag = mini(int(GUNS[gun]["burst"]), SCRAPED if is_short() else 100)
		if trigger and _mag > 0 and _since >= float(GUNS[gun]["pace"]) and _throw < 0.0 and absf(angle_difference(rotation.y, atan2(-to.x, -to.z))) < 0.3:
			_shoot(aim)
		_work_bolt()
	elif trigger and not digging:
		_dig = 0.0
		_dug = 0
	if _dig >= 0.0:
		_keep_digging(delta, aim)
	if _throw >= 0.0:
		_keep_throwing(delta)
	_pose(aims)


## Where he gets out of a wall, or INF.
var _out := Vector3.INF


func _walk_on(delta: float, move: Vector3) -> void:
	walking = move.length() > 0.1
	var way := move.limit_length() * (speed if cargo == "" else ROLLING_SPEED if cargo == "fuel" else LADEN_SPEED) * delta
	var climbing := false
	if walking and _no_room(position):
		# in a wall or over an edge, however he got there: out again by the shortest way
		if _out == Vector3.INF or _out.distance_to(position) > 3.0:
			_out = field.nearest_room(position)
		if _out != Vector3.INF:
			position = position.move_toward(_out, SPEED * 0.5 * delta)
			_walk += delta * 1.75
			return
	_out = Vector3.INF
	if walking:
		for one: Vector3 in [way, Vector3(way.x, 0, 0), Vector3(0, 0, way.z)]:
			if one.length() < 0.0001:
				continue
			var next := field.push_out(position + one, RADIUS)
			var edge := field.terrain.reach() - 2.0
			next.x = clampf(next.x, -edge, edge)
			next.z = clampf(next.z, -edge, edge)
			var ahead := next + one.normalized() * RADIUS
			if _no_room(next) or _no_room(ahead):
				continue
			var rise := field.terrain.height_at(ahead.x, ahead.z) - position.y
			if rise > CLIMB:
				continue
			if rise > Battlefield.STEP + 0.1:
				climbing = true  # up the wall of a trench first, then over its edge
				position.y += 1.9 * delta
			else:
				position = Vector3(next.x, position.y, next.z)
			break
		_walk += delta * 1.75
		_step += way.length()
		if _step > 6.0:
			_step = 0.0
			Sounds.at(field, "steps_grass", position, -16.0)
	var low := field.floor_at(position.x, position.z, position.y)
	if low >= position.y:
		position.y = lerpf(position.y, low, 1.0 - exp(-delta * 14.0))
		_fall = 0.0
	elif not climbing:
		_fall += 14.0 * delta
		position.y = maxf(low, position.y - maxf(_fall, 1.5) * delta)


## Asked for the height at which he will stand there: a step up needs room above it, and a step down is a way out under a low door.
func _no_room(at: Vector3) -> bool:
	if field.is_deep(at.x, at.z):
		return true
	var feet := clampf(field.floor_at(at.x, at.z, position.y), position.y - Battlefield.STEP, position.y + Battlefield.STEP)
	return field.blocked(at.x, at.z, feet)


## Helps somebody who is stuck to another place.
func pull_to(place: Vector3) -> void:
	position = place
	_fall = 0.0
	_out = Vector3.INF
	field.effects.burst("dust", place + Vector3.UP * 0.3, Vector3.UP, Color("c9b89a"))


# --- trenches ---

## How far he has to step up in a trench to shoot this way over its bank.
func needed_lift(way: Vector3) -> float:
	var terrain := field.terrain
	if terrain.change_at(position.x, position.z) > -0.4:
		return 0.0
	way.y = 0.0
	way = way.normalized()
	var crest := -100.0
	for i in 9:
		var at := position + way * (0.3 + i * 0.25)
		crest = maxf(crest, terrain.height_at(at.x, at.z))
	return clampf(crest + 0.14 - (position.y + 1.27), 0.0, 0.75)


func _step_up(delta: float, to: Vector3, aims: bool) -> void:
	var wanted := needed_lift(to) if aims and tool == "rifle" and cargo == "" else (DUCK if ducks and not walking else 0.0)
	if lift != wanted:
		lift = move_toward(lift, wanted, delta * 3.0)
		rig.position.y = lift


# --- being hit ---

func hurt(amount: float, from: Vector3, by: PlayerSoldier) -> void:
	if down:
		return
	health -= amount
	was_hurt.emit(from)
	if health > 0.0:
		if randf() < 0.4:
			Sounds.at(field, "voice_ouch", position, -8.0)
		return
	down = true
	put_down()
	_stop_toil()
	_dig = -1.0
	_stop_throwing()
	Sounds.at(field, "voice_ouch", position, -3.0)
	# no blood here: a puff, and only the helmet is left
	field.effects.burst("smoke", position + Vector3.UP * 0.8, Vector3.UP, Color(0.96, 0.95, 0.90, 0.9))
	hide()
	fell.emit(self, by)


## Back on his feet at another place.
func revive(at: Vector3) -> void:
	down = false
	health = 100.0
	position = at
	lift = 0.0
	ducks = false
	rig.position.y = 0.0
	show()


## Steps aside from others who stand too near; those who meet pass on the right.
func keep_apart(others: Array[Vector3], room: float, delta: float) -> void:
	for other in others:
		var away := position - other
		away.y = 0.0
		if away.length() >= room or absf(position.y - other.y) > 1.5:
			continue
		if away.length() < 0.02:
			away = basis.x
		away = away.normalized() * minf(room - away.length(), delta * SPEED)
		if walking:
			away += basis.x * delta * 1.8
		var next := field.push_out(position + away, RADIUS)
		# not into a house or the river, and not into the wall of a trench
		if not field.blocked(next.x, next.z, position.y) and not field.is_deep(next.x, next.z) \
				and absf(field.floor_at(next.x, next.z, position.y) - position.y) < 0.4:
			position = Vector3(next.x, position.y, next.z)


## Where bullets leave the rifle.
func muzzle() -> Vector3:
	return rig.rifle.global_transform * Vector3(0, 0.02, -float(GUNS[gun]["muzzle"]))


func _shoot(aim: Vector3) -> void:
	var burst := int(GUNS[gun]["burst"])
	var first := _mag == mini(burst, SCRAPED if is_short() else 100)
	_since = 0.0
	_mag -= 1
	fired += 1
	if not ammo.is_empty():
		ammo[gun] = maxi(0, int(ammo.get(gun, 0)) - 1)
	var from := muzzle()
	if gun == "launcher":
		_fire_rocket(from, aim)
		return
	_bolt_heard = burst > 1
	field.bullet(from, aim, self, damage * float(GUNS[gun]["damage"]))
	if burst > 1:
		field.effects.flash(from, 1.8)
		if first:
			Sounds.at(field, "smg_burst", from, -5.0)
		return
	field.effects.flash(from, 2.5)
	field.effects.burst("dust", from, (aim - from).normalized(), Color(0.85, 0.82, 0.76))
	Sounds.at(field, ["rifle_shot_a", "rifle_shot_b"][randi() % 2], from, -3.0)


func _fire_rocket(from: Vector3, aim: Vector3) -> void:
	var way := (aim - from).normalized()
	field.shell(from, way, VoxelBuilding.GRENADE, 1.1, self, side, self, "rocket", ROCKET_SPEED)
	field.effects.flash(from, 4.0)
	field.effects.burst("smoke", from - way * 1.6, -way, Color(0.85, 0.82, 0.76, 0.8))
	Sounds.at(field, "rocket_shot", from, -3.0)


# --- guns and grenades ---

func reload() -> float:
	return float(GUNS[gun]["reload"]) * (HUNGER if is_short() else 1.0)


## Out of rounds for the gun in his hands.
func is_short() -> bool:
	return not ammo.is_empty() and int(ammo.get(gun, 0)) <= 0


## The burst is over, the next one takes a while.
func has_paused() -> bool:
	return _mag <= 0


func take_gun(kind: String) -> void:
	if gun == kind:
		return
	gun = kind
	rig.take(GUNS[kind]["model"])
	_mag = 0
	_since = 0.0
	_bolt_heard = true


## Something from the armoury for him to keep: a gun with full pouches, or grenades.
func equip(kind: String) -> void:
	if kind == "grenades":
		grenades = GRENADES
		return
	if not kind in kit:
		kit.append(kind)
	if not ammo.is_empty():
		ammo[kind] = GUNS[kind]["load"]
	if kind != "launcher":
		take_gun(kind)


func unequip(kind: String) -> void:
	if kind == "grenades":
		grenades = -1
		return
	kit.erase(kind)
	ammo.erase(kind)
	if gun == kind:
		take_gun(main_gun())


func has(kind: String) -> bool:
	return grenades >= 0 if kind == "grenades" else kind in kit


## What he fights people with.
func main_gun() -> String:
	return "smg" if "smg" in kit else "rifle"


## The share of rounds that he has left, by the emptiest of his pouches.
func supply() -> float:
	if ammo.is_empty():
		return 1.0
	var out := 1.0
	for kind in kit:
		if kind != "rifle" or main_gun() == "rifle":
			out = minf(out, float(ammo.get(kind, 0)) / float(GUNS[kind]["load"]))
	return out if grenades < 0 else minf(out, 0.5 + 0.5 * grenades / GRENADES)


## Fills all pouches; returns how much of them was empty (1 = one whole pouch).
func fill_up() -> float:
	var out := 0.0
	if not ammo.is_empty():
		for kind in kit:
			out += 1.0 - float(ammo.get(kind, 0)) / float(GUNS[kind]["load"])
			ammo[kind] = GUNS[kind]["load"]
	if grenades >= 0:
		out += 1.0 - float(grenades) / GRENADES
		grenades = GRENADES
	return out


## Pulls the pin; the grenade leaves his hand a moment later.
func throw_grenade(at: Vector3) -> bool:
	if grenades <= 0 or _throw >= 0.0 or cargo != "" or down:
		return false
	_stop_toil()
	_dig = -1.0
	grenades -= 1
	_throw = 0.0
	var way := at - position
	way.y = 0.0
	at = position + way.limit_length(THROW)
	_throw_at = Vector3(at.x, field.floor_at(at.x, at.z, position.y + 3.0), at.z)
	_pin = SoldierRig.load_model("grenade", rig.skeleton)
	return true


func _keep_throwing(delta: float) -> void:
	var before := _throw
	_throw += delta
	var to := _throw_at - position
	rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-delta * 14.0))
	if before < LET_GO and _throw >= LET_GO:
		field.throw(to_global(Vector3(0.25, 1.75, -0.35)), _throw_at, side, self)
		_pin.hide()
	if _throw >= THROW_TIME:
		_stop_throwing()


func _stop_throwing() -> void:
	_throw = -1.0
	if _pin:
		_pin.queue_free()
		_pin = null


func _work_bolt() -> void:
	if not _bolt_heard and _since > 0.6:
		_bolt_heard = true
		Sounds.at(field, "rifle_bolt", position, -7.0)
		var side := basis * Vector3(1.6, 1.8, 0.3)
		field.effects.throw_case("shell_case", rig.rifle.global_position, rotation.y, side, 0.28, "case_small")


## Down with the blade, a bite of soil, and over the shoulder with it.
func _keep_digging(delta: float, aim: Vector3) -> void:
	var before := _dig
	_dig += delta * DIG_PACE
	var bite := SoldierRig.DIG_TIME * 0.28
	var throw := SoldierRig.DIG_TIME * 0.60
	if before < bite and _dig >= bite:
		var to := aim - position
		to.y = 0.0
		var at := position + to.limit_length(REACH)
		if to.length() < 0.5:
			at = position - basis.z * 0.7
		if field.wall_at(Vector3(at.x, field.terrain.height_at(at.x, at.z) + 0.05, at.z)) == null:
			_dug = field.terrain.dig(at, 0.62)
		Sounds.at(field, ["dig_a", "dig_b"][randi() % 2], position, -5.0)
	if before < throw and _dig >= throw and _dug > 0:
		field.effects.burst("dirt", to_global(Vector3(-0.5, 1.1, -0.4)), basis * Vector3(-1, 1.1, 0.1))
		field.terrain.pile(to_global(Vector3(-1.75, 0, -0.3)), 0.6, _dug / 2)
	if _dig >= SoldierRig.DIG_TIME:
		_dig = -1.0


func _pose(aims: bool) -> void:
	if _throw >= 0.0:
		var back := smoothstep(0.0, 0.3, _throw) * (1.0 - smoothstep(0.32, LET_GO, _throw))
		var ahead := smoothstep(0.34, LET_GO + 0.05, _throw) * (1.0 - smoothstep(0.65, THROW_TIME, _throw))
		var hand := Vector3(0.30, 1.05, -0.30).lerp(Vector3(0.36, 1.58, 0.28), back).lerp(Vector3(0.18, 1.45, -0.55), ahead)
		rig.pose_work(0.12 + 0.35 * ahead - 0.15 * back, -0.5 * back, Vector3(-0.30, 1.20, -0.42), hand)
		_pin.position = hand + Vector3(0, 0.06, 0)
	elif _dig >= 0.0:
		rig.pose_dig(_dig)
	elif cargo == "fuel":
		_roll()
	elif cargo != "":
		rig.pose_carry(_walk, _cargo_node, walking)
	elif tool == "shovel":
		if walking:
			rig.pose_walk(_walk, rig.shovel)
		else:
			rig.pose_stand(_t, rig.shovel)
	elif aims:
		rig.pose_aim(_since if gun == "rifle" else minf(_since, 0.44), pitch, _walk if walking else -1.0)
	elif walking:
		rig.pose_walk(_walk)
	else:
		rig.pose_stand(_t)


## How ready the next shot is, 0 to 1.
func ready_share() -> float:
	return clampf(_since / reload(), 0.0, 1.0) if tool == "rifle" and _mag <= 0 else 1.0


# --- carrying and working ---

func pick_up(kind: String) -> void:
	put_down()
	cargo = kind
	_dig = -1.0
	_cargo_node = Yard.make_item(kind)
	rig.skeleton.add_child(_cargo_node)
	if kind == "fuel":
		_roll()
	else:
		rig.pose_carry(_walk, _cargo_node, false)


## The drum lies across his way and turns as far as he goes.
func _roll() -> void:
	rig.pose_roll(_walk, walking, FuelDepot.DRUM)
	_cargo_node.transform = Transform3D(Basis(Vector3.RIGHT, -_walk / 1.75 * ROLLING_SPEED / FuelDepot.DRUM) * Basis(Vector3.BACK, PI / 2),
		Vector3(FuelDepot.DRUM_TALL * 0.5, FuelDepot.DRUM, -0.62))
	if walking and _rumble == null:
		_rumble = Sounds.at(_cargo_node, "drum_roll", Vector3.ZERO, -15.0, true)
		_rumble.stream = _rumble.stream.duplicate()
		(_rumble.stream as AudioStreamOggVorbis).loop = true
		_rumble.play()
	if _rumble:
		_rumble.stream_paused = not walking


## Empties the hands; returns what was in them.
func put_down() -> String:
	var out := cargo
	cargo = ""
	_rumble = null  # it goes away with the drum
	if _cargo_node:
		_cargo_node.queue_free()
		_cargo_node = null
	return out


## One frame of work on something at [param at] instead of step(); true whenever the tool lands.
func toil(delta: float, what: String, at: Vector3) -> bool:
	_t += delta
	_walk_on(delta, Vector3.ZERO)
	if _toil != what:
		_stop_toil()
		_toil = what
	var to := at - position
	if Vector2(to.x, to.z).length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-delta * 10.0))
	var stroke: float = TOIL[what][0]
	var lands: float = TOIL[what][1]
	var before := _toil_t
	_toil_t += delta
	_hammer.visible = what == "hammer"
	var p := fmod(_toil_t, stroke) / stroke
	match what:
		"dig":
			rig.pose_dig(p * SoldierRig.DIG_TIME)
		"pump":  # the lever goes down with both hands and the back
			var press := smoothstep(0.1, lands, p) * (1.0 - smoothstep(0.6, 1.0, p))
			var grip := lerpf(1.32, 0.92, press)
			rig.pose_work(lerpf(0.12, 0.5, press), 0.0, Vector3(-0.07, grip, -0.47), Vector3(0.07, grip, -0.47))
		"refuel":  # tips the drum up to the filler
			var tip := smoothstep(0.0, 0.5, p) * (1.0 - smoothstep(0.75, 1.0, p))
			rig.pose_work(0.2, 0.0, Vector3(-0.26, lerpf(0.95, 1.12, tip), -0.42), Vector3(0.26, lerpf(1.05, 1.22, tip), -0.40))
			if _cargo_node:
				_cargo_node.transform = Transform3D(Basis(Vector3.RIGHT, -0.5 - 0.7 * tip), Vector3(0, 0.75 + 0.1 * tip, -0.30))
		"rummage":
			# both hands in the heap, then a tug with the whole back
			var tug := smoothstep(0.45, lands, p) * (1.0 - smoothstep(0.75, 1.0, p))
			var stir := sin(p * TAU * 2.0) * 0.08 * (1.0 - tug)
			rig.pose_work(lerpf(0.75, 0.15, tug), stir * 2.0, Vector3(-0.18 + stir, 0.62 + 0.22 * tug, lerpf(-0.60, -0.42, tug)),
				Vector3(0.18 + stir, 0.60 + 0.24 * tug, lerpf(-0.62, -0.42, tug)))
		_:
			var up := smoothstep(0.0, 0.35, p) * (1.0 - smoothstep(0.38, lands, p))
			var hand := Vector3(0.16, lerpf(0.72, 1.12, up), lerpf(-0.50, -0.36, up))
			_hammer.transform = Transform3D(Basis(Vector3.RIGHT, lerpf(-0.1, 1.1, up)), hand)
			rig.pose_work(0.62, 0.0, Vector3(-0.17, 0.70, -0.46), hand)
	return floori((_toil_t - lands * stroke) / stroke) > floori((before - lands * stroke) / stroke)


## How far the tool of his present work is down, 0 to 1.
func pressed() -> float:
	if _toil == "":
		return 0.0
	var p := fmod(_toil_t, float(TOIL[_toil][0])) / float(TOIL[_toil][0])
	return smoothstep(0.1, float(TOIL[_toil][1]), p) * (1.0 - smoothstep(0.6, 1.0, p))


func _stop_toil() -> void:
	_toil = ""
	_toil_t = 0.0
	_hammer.hide()


## A hammer along -Z, held at the origin.
static func _make_hammer() -> ArrayMesh:
	var s := LowPoly.new()
	s.box(Vector3(0, 0, 0.11), Vector3(0.034, 0.04, 0.32), Color("a87f4d"))
	s.box(Vector3(0, 0, 0.01), Vector3(0.07, 0.15, 0.06), Color("7d858c"))
	return s.commit()
