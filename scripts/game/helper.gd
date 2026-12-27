class_name Helper
extends RefCounted
## The head of a helper: looks for a job that fits his order, walks there and does it.

const ORDERS: Array[String] = ["build", "gather", "follow"]
## Room that people keep between each other.
const APART := 0.75
## So many carry ammunition at the same time.
const CARRIERS := 4

## Key of his name.
var name := ""
## The model of his body, for his portrait.
var face := "soldier"
## His foreman, whose orders he follows, or null: then he is one himself.
var boss: Helper
## Everybody who works here, himself included.
var mates: Array[Helper] = []
var body: PlayerSoldier
var yard: Yard
var ways: PathMap
## The one to follow.
var leader: Node3D
var order := "build"
## The offer he works on, or {}.
var job := {}
## Key of what he is doing, for the player.
var mood := "MOOD_IDLE"
var home := Vector3.ZERO
## The machine or the tank he works with, or null. In charge: he has reached it; at the wheel: he sits in it.
var machine: Node3D
var in_charge := false
var at_wheel := false
var _to_wheel := true
var _way := PackedVector3Array()
## The plan for which he brings material, from the pile or from farther away.
var _fetching: Yard.Plan
## The machine or the tank for which he gets a drum or a piece of scrap.
var _client: Node3D
var _rest := 0.0
var _stuck := 0.0
var _helped := {}
## Seconds for which he squeezes past somebody who stands in the way.
var _squeeze := 0.0
var _tries := 0
var _nearest := 1000.0
var _label: Label3D
## Things he could not reach: he leaves them for a while (target -> time when he tries again).
var _avoid := {}
var _t := 0.0
## Things to fetch from the rack of the armoury, or with a "-" to bring back.
var wishes: Array[String] = []
var _asked := 0.0


func _init(called: String, man: PlayerSoldier, at: Yard, map: PathMap, boss: Node3D) -> void:
	name = called
	body = man
	yard = at
	ways = map
	leader = boss
	home = man.position
	_label = Yard.make_sign(body, Vector3(0, 2.1, 0))
	_label.font_size = 40
	_label.text = body.tr(name)


func next_order() -> void:
	give_order(ORDERS[(ORDERS.find(order) + 1) % ORDERS.size()])


func give_order(new_order: String) -> void:
	if order != new_order:
		order = new_order
		_start_afresh()


func _start_afresh() -> void:
	job = {}
	_fetching = null
	_client = null
	_way.clear()
	_rest = 0.0


## Whether there is something more useful to do in a battle than shooting: building, ammunition, a new gun.
func wants_work() -> bool:
	if not job.is_empty() and yard.valid(job, body.cargo):
		return true
	if yard.field.now < _asked:
		return false
	_asked = yard.field.now + randf_range(0.5, 0.9)
	job = {}
	if order == "build" or not wishes.is_empty() or body.cargo == "ammo":
		job = _choose()
	elif order == "gather" and body.cargo == "":
		job = _supply()
	if job.is_empty():
		return false
	_way.clear()
	_nearest = 1000.0
	_tries = 0
	body.always_aims = false
	body.ducks = false
	return true


# --- his gear ---

## "has", "comes" (he is on his way), "goes" (he brings it back) or "".
func gear(kind: String) -> String:
	if "-" + kind in wishes:
		return "goes"
	return "has" if body.has(kind) else "comes" if kind in wishes else ""


func wish(kind: String) -> void:
	var arms := yard.arms
	match gear(kind):
		"goes":
			wishes.erase("-" + kind)
		"comes":
			wishes.erase(kind)
			arms.keep(kind, -1)
		"has":
			wishes.append("-" + kind)
		_:
			if arms.spare(kind) <= 0:
				return
			wishes.append(kind)
			arms.keep(kind, 1)
	if job.get("do", "") in ["arm", "disarm"]:
		job = {}
	_rest = 0.0
	_asked = 0.0


func _next_wish() -> Dictionary:
	var one := wishes[0]
	return yard.offer("disarm", one.trim_prefix("-")) if one.begins_with("-") else yard.offer("arm", one)


func _got_it(done: Dictionary) -> void:
	if done["do"] == "arm":
		wishes.erase(done["target"])
		yard.arms.keep(done["target"], -1)
	else:
		wishes.erase("-" + str(done["target"]))


## Ammunition for those on the line who have none near them.
func _supply() -> Dictionary:
	var arms := yard.arms
	if arms == null or not arms.is_open() or arms.wanted.is_empty():
		return {}
	if body.cargo != "ammo":
		var busy := mates.filter(func(m: Helper) -> bool:
			return m != self and (m.body.cargo == "ammo" or m.job.get("do", "") == "take" and str(m.job["target"]) == "ammo")).size()
		var take := yard.offer("take", "ammo")
		return take if busy < mini(arms.wanted.size(), CARRIERS) and int(yard.stock["ammo"]) > busy and _may(take) else {}
	var best := {}
	var nearest := 1000.0
	for at in arms.wanted:
		var taken := mates.any(func(m: Helper) -> bool:
			return m != self and m.job.get("do", "") == "supply" and at.distance_to(m.job["target"]) < Armoury.NEAR)
		var far := body.position.distance_to(at)
		if not taken and far < nearest and _may(yard.offer("supply", at)):
			nearest = far
			best = yard.offer("supply", at)
	return best


## The people of this foreman, without himself.
func squad() -> Array[Helper]:
	var out: Array[Helper] = []
	out.assign(mates.filter(func(m: Helper) -> bool: return m.boss == self))
	return out


## Joins the squad of another foreman.
func join(foreman: Helper) -> void:
	boss = foreman
	_label.modulate = foreman.color()
	_label.font_size = 32


## The names of a squad share a colour, the same as on the screen.
func color() -> Color:
	var foremen := mates.filter(func(m: Helper) -> bool: return m.boss == null)
	return UiKit.squad_color(maxi(0, foremen.find(self))).lightened(0.5)


func step(delta: float) -> void:
	_t += delta
	if boss and order != boss.order:
		order = boss.order
		_start_afresh()
	if machine:
		_work_machine(delta)
		return
	_keep_apart(delta)
	_rest -= delta
	if not job.is_empty() and not yard.valid(job, body.cargo):
		job = {}
	if job.is_empty() and _rest <= 0.0:
		job = _choose()
		_way.clear()
		_nearest = 1000.0
		_tries = 0
		if job.is_empty():
			_rest = 0.6
	if job.is_empty():
		_wait(delta)
		return
	mood = "MOOD_" + str(job["do"]).to_upper()
	if job["do"] == "refuel" and job["target"] is Machine and _await_machine(delta):
		return
	if _at_job():
		_way.clear()
		if yard.act(body, job, delta):
			if job["do"] in ["arm", "disarm"]:
				_got_it(job)
			job = {}  # the next one follows at once
	elif not _walk(delta, _spot()):
		_avoid[_name_of(job)] = _t + 15.0
		job = {}
		_rest = 0.5


static func _name_of(one: Dictionary) -> Variant:
	return one["target"]["node"] if one["do"] == "pick" else (one["target"] if one["target"] != null else one["do"])


func _may(one: Dictionary) -> bool:
	return float(_avoid.get(_name_of(one), 0.0)) <= _t


# --- choosing ---

func _choose() -> Dictionary:
	var cargo := body.cargo
	var before := _fetching
	var client := _client
	_fetching = null
	_client = null
	if not wishes.is_empty() and cargo == "":
		return _next_wish()
	if order == "follow":
		return {}  # his hands stay as they are
	var ammunition := _supply() if cargo in ["", "ammo"] else {}
	if not ammunition.is_empty():
		return ammunition
	if cargo != "":
		if cargo == "scrap" and is_instance_valid(client) and not _repair().is_empty():
			return _repair()
		if order == "build":
			# first the plan for which he took it
			var wanting := yard.plans.duplicate()
			if before in wanting:
				wanting.erase(before)
				wanting.push_front(before)
			for plan: Yard.Plan in wanting:
				if plan.data()["item"] == cargo and plan.lacks() > _coming(plan) and _may(yard.offer("deliver", plan)):
					_fetching = plan
					return yard.offer("deliver", plan)
		if cargo == "fuel" and not _refuel().is_empty():
			return _refuel()
		if cargo == "scrap" and order == "build" and not _repair().is_empty():
			return _repair()
		if not yard.is_full(cargo):
			return yard.offer("store", cargo)
		var here := yard.offer("drop", null)  # no room in the pile
		here["at"] = body.position
		return here
	if order == "gather":
		var tank := _refuel()
		if not tank.is_empty():
			return tank
		var enough := yard.fuel_wanted() if yard.big == null or not yard.big.brings_fuel() else 2  # the rest comes by truck
		var kind := "fuel" if _soon("fuel") < enough or _soon("scrap") >= yard.room() else "scrap"
		return _source(kind) if _soon(kind) < yard.room() else {}
	var thirsty := _refuel()
	if not thirsty.is_empty():
		return thirsty
	var broken := _repair()
	if not broken.is_empty():
		return broken
	# plans in the order in which the player placed them; where a mate works already, only if nothing else is left
	for together: bool in [false, true]:
		for plan in yard.plans:
			var work := yard.offer("build", plan)
			if not _may(work) or not yard.is_next(plan):
				continue
			if plan.can_work() and (together and not plan.kind in Armoury.MAKES or not _mate_at(plan)):
				return work
			if plan.lacks() > _coming(plan):
				var kind: String = plan.data()["item"]
				if not kind in Yard.KINDS and int(yard.stock[kind]) <= _mates_with("take", kind) \
						and not yard.loose.any(func(item: Dictionary) -> bool: return item["kind"] == kind and not _mate_at(item["node"])):
					continue  # it is still being made
				_fetching = plan
				return yard.offer("take", kind) if int(yard.stock[kind]) > _mates_with("take", kind) else _source(kind)
	return {}


## A machine that runs dry: a drum from the pile, or straight from the pump, and off to it.
func _refuel() -> Dictionary:
	return _serve("refuel", "fuel", yard.engines().filter(func(e: Node3D) -> bool: return e.call("runs_dry")))


## A tank that was hit: scrap from the pile, and a hammer.
func _repair() -> Dictionary:
	var all: Array[Node3D] = []
	all.assign(yard.broken())
	return _serve("repair", "scrap", all)


func _serve(do: String, kind: String, all: Array[Node3D]) -> Dictionary:
	for one in all:
		if _mate_at(one) or mates.any(func(m: Helper) -> bool: return m != self and m._client == one):
			continue
		var work := yard.offer(do, one)
		if not _may(work):
			continue
		if body.cargo == kind:
			_client = null
			return work
		if body.cargo == "":
			_client = one
			return yard.offer("take", kind) if int(yard.stock[kind]) > _mates_with("take", kind) else _source(kind)
	return {}


## Keeps an eye on where the machine goes that he is to refuel. True while there is nothing to do but wait for it.
func _await_machine(delta: float) -> bool:
	var one: Machine = job["target"]
	var meeting := yard.big.meeting(one)
	if meeting == one.position and one.far(body.position) < 7.0:
		one.waits = 0.3
	if Machine.flat_far(meeting, job["at"]) > 1.0:
		job["at"] = meeting
		_way.clear()
		_nearest = 1000.0
	if meeting != one.position and Machine.flat_far(body.position, meeting) < 0.9:
		_way.clear()
		body.step(delta, Vector3.ZERO, one.position, false)
		return true
	return false


# --- mates ---

## Whether somebody else has this target already.
func _mate_at(target: Variant) -> bool:
	for mate in mates:
		if mate != self and not mate.job.is_empty() and is_same(_name_of(mate.job), target):
			return true
	return false


func _mates_with(do: String, target: Variant) -> int:
	return mates.filter(func(m: Helper) -> bool:
		return m != self and m.job.get("do", "") == do and m.job["target"] == target).size()


## Pieces of material that mates are bringing to a plan.
func _coming(plan: Yard.Plan) -> int:
	return mates.filter(func(m: Helper) -> bool: return m != self and m._fetching == plan).size()


## How much there will be in the pile when the mates come back.
func _soon(kind: String) -> int:
	var out: int = yard.stock[kind]
	for mate in mates:
		if mate == self or mate.order != "gather":
			continue
		var do: String = mate.job.get("do", "")
		if mate.body.cargo == kind or kind == "fuel" and do == "pump" or kind == "scrap" and do in ["rummage", "pick"]:
			out += 1
	return out


## Nobody stands inside somebody else; people who meet pass on the right.
func _keep_apart(delta: float) -> void:
	var others: Array[Vector3] = []
	if leader.is_visible_in_tree():
		others.append(leader.position)
	for mate in mates:
		if mate != self and not mate.at_wheel:
			others.append(mate.body.position)
	_squeeze = 1.5 if _stuck > 0.5 else _squeeze - delta
	body.keep_apart(others, APART if _squeeze <= 0.0 else APART * 0.4, delta)


## Where to get more of something that is not in the pile.
func _source(kind: String) -> Dictionary:
	var best := {}
	var nearest := 1000.0
	for item in yard.loose:
		var far := body.position.distance_to(item["at"])
		if item["kind"] == kind and far < nearest and not _mate_at(item["node"]) and _may(yard.offer("pick", item)):
			nearest = far
			best = yard.offer("pick", item)
	return best if not best.is_empty() else yard.offer("pump" if kind == "fuel" else "rummage", null)


func _at_job() -> bool:
	var at := body.position
	match job["do"]:
		"deliver", "build":
			var far: float = job["target"].far(at)
			if job["target"].kind in Factory.MAKES:  # everybody to his own side of it, unless there is no way
				return far < 1.1 and (_tries > 0 or _stuck > 0.7 or Machine.flat_far(at, _spot()) < 0.7)
			if Dugout.is_pit(job["target"].kind):  # one digs around his own feet
				return Machine.flat_far(at, _spot()) < 1.3
			# beside bags and wire, not in the middle of them
			return far < 1.1 and (far > 0.28 or job["target"].kind == "trench" or job["do"] == "deliver")
		"store", "take", "arm", "disarm":
			return yard._pile_far(job["target"], at) < 0.9
		"pump":
			return Vector2(at.x - yard.pump_at.x, at.z - yard.pump_at.z).length() < 0.45
		"refuel", "repair":
			return float(job["target"].far(at)) < 1.0
		"rummage":
			return yard.junk_far(at) < 0.75
	return Vector2(at.x - job["at"].x, at.z - job["at"].z).length() < 0.9


## Where to stand for the job.
func _spot() -> Vector3:
	var at: Vector3 = job["at"]
	# people spread around large things
	var number := mates.find(self)
	if job["do"] == "rummage" and number >= 2:
		return at + Vector3(0.9, 0, 0).rotated(Vector3.UP, number * 2.4)
	if job["do"] in ["build", "deliver"]:
		var plan: Yard.Plan = job["target"]
		if Dugout.is_pit(plan.kind):
			var next := yard.next_spot(plan, body.position)
			if next == Vector4.INF:  # only the boards are missing
				return at + Vector3((plan.half.x - 0.7) * (1.0 if number % 2 else -1.0), 0, (fposmod(number * 0.38, 1.0) - 0.5) * plan.half.z).rotated(Vector3.UP, plan.yaw)
			return Yard._at(next)
		var side := signf(plan.to_own(body.position).z)
		if plan.is_large():
			var along := fposmod(number * 0.38 + 0.2, 1.0) * 2.0 - 1.0
			if plan.kind in Factory.MAKES:  # all around it
				var away := [Vector3(along * plan.half.x, 0, -plan.half.z - 0.7), Vector3(plan.half.x + 0.7, 0, along * plan.half.z),
					Vector3(-plan.half.x - 0.7, 0, along * plan.half.z), Vector3(along * plan.half.x, 0, plan.half.z + 0.6)]
				return at + (away[number % 4] as Vector3).rotated(Vector3.UP, plan.yaw)
			if number % 3 == 0:
				return at + Vector3(along * plan.half.x, 0, (side if side != 0.0 else 1.0) * (plan.half.z + 0.7)).rotated(Vector3.UP, plan.yaw)
			return at + Vector3((1.0 if number % 3 == 1 else -1.0) * (plan.half.x + 0.7), 0, along * plan.half.z).rotated(Vector3.UP, plan.yaw)
		if plan.kind in Armoury.MAKES:  # the smith in the middle, the carriers beside him; the wall is behind the bench
			return at + Vector3((number % 3 - 1) * 0.3, 0, -plan.half.z - 0.5).rotated(Vector3.UP, plan.yaw)
		return at + Vector3(0, 0, (side if side != 0.0 else 1.0) * (plan.half.z + 0.6)).rotated(Vector3.UP, plan.yaw)
	return at


# --- at a machine ---

func take_machine(one: Node3D) -> void:
	_start_afresh()
	if body.cargo != "":
		yard.act(body, yard.offer("drop", null), 0.0)
	machine = one
	one.set("driver", self)
	in_charge = false
	at_wheel = false
	_to_wheel = true
	_tries = 0


## Gives the seat back: to the player, or because his foreman has other orders.
func leave_machine() -> void:
	if at_wheel:
		_step_out()
	machine.set("driver", null)
	machine.call("stop")
	machine = null
	in_charge = false
	_start_afresh()


## In charge of the machine, but beside it.
func on_foot() -> bool:
	return machine != null and in_charge and not at_wheel


func climb_in() -> void:
	_to_wheel = true


func _step_out() -> void:
	at_wheel = false
	var rig: SoldierRig = machine.call("leave")
	body.add_child(rig)
	body.show()
	var at := yard.field.push_out(machine.call("door"), PlayerSoldier.RADIUS)
	body.position = Vector3(at.x, yard.field.terrain.height_at(at.x, at.z), at.z)
	if not body in yard.field.people and body.has_meta("counted"):
		yard.field.people.append(body)
	Sounds.at(yard.field, "steps_grass", body.position, -10.0)


func _work_machine(delta: float) -> void:
	if boss == null or boss.order == "follow" or body.down or machine.get("crew") and not at_wheel:
		leave_machine()
		return
	if at_wheel:
		body.position = machine.position
		mood = machine.get("mood")
		return
	_keep_apart(delta)
	if not _to_wheel:
		return  # he loads by hand, see Scrapyard
	mood = "MOOD_TO_TANK" if machine is Tank else "MOOD_TO_MACHINE"
	var door: Vector3 = machine.call("door")
	if Machine.flat_far(body.position, door) > 1.0:
		if not _walk(delta, door):
			_tries = 0
		return
	_way.clear()
	at_wheel = true
	in_charge = true
	if body in yard.field.people:  # nobody shoots at a man in a cab
		body.set_meta("counted", true)
		yard.field.people.erase(body)
	body.remove_child(body.rig)
	body.hide()
	machine.call("board", body.rig)
	Sounds.at(yard.field, "voice_yes", machine.position, -8.0)


## Throws scrap onto the truck from this place, piece after piece.
func load_by_hand(delta: float, place: Vector3) -> void:
	if at_wheel:
		_step_out()
		_nearest = 1000.0
		_way.clear()
	_to_wheel = false
	mood = "MOOD_LOAD"
	if Machine.flat_far(body.position, place) > 0.6:
		if not _walk(delta, place):
			_tries = 0
		return
	yard.act(body, {"do": "load", "target": null, "at": place, "hold": true, "text": ""}, delta)


## At the fuel depot beside the truck: pumps a drum full, rolls it over and lifts it onto the bed; its own tank comes first.
func fill_drums(delta: float) -> void:
	if at_wheel:
		_step_out()
		_nearest = 1000.0
		_way.clear()
	_to_wheel = false
	var full := body.cargo == "fuel"
	mood = "MOOD_DRUMS" if full else "MOOD_PUMP"
	var truck: Machine = machine
	var place := truck.bed() + Vector3(0, 0, 1.75) if full else yard.pump_at
	var far := Machine.flat_far(body.position, place)
	if far > 0.45 and not (full and truck.far(body.position) < 0.7):
		if not _walk(delta, place):
			_tries = 0
		return
	_way.clear()
	_nearest = 1000.0
	yard.act(body, yard.offer("pump" if not full else "refuel" if truck.wants_fuel() else "stow", truck if full else null), delta)


# --- walking ---

## Follows the way to a place; false once he gives up.
func is_stuck() -> bool:
	return _stuck > 0.4 or not _helped.is_empty()


func _walk(delta: float, to: Vector3) -> bool:
	if _way.is_empty():
		_way = ways.find(body.position, to)
		_way.append(to)
	while _way.size() > 1 and Vector2(_way[0].x - body.position.x, _way[0].z - body.position.z).length() < 0.35:
		_way.remove_at(0)
	var by := _way[0] - body.position
	by.y = 0.0
	body.step(delta, by.normalized() if by.length() > 0.05 else Vector3.ZERO, _way[0], false)
	# no nearer for a while: look for another way, then leave it
	var left := by.length()
	for i in range(1, _way.size()):
		left += Vector2(_way[i].x - _way[i - 1].x, _way[i].z - _way[i - 1].z).length()
	if left < _nearest - 0.15:
		_nearest = left
		_stuck = 0.0
	else:
		_stuck += delta
	if _stuck > 1.6:
		_stuck = 0.0
		_nearest = 1000.0
		_tries += 1
		_helped = Trooper.help_on(body, _way, _helped)
		_way.clear()
		return _tries < 4
	return true


func _wait(delta: float) -> void:
	var to := leader.position if order == "follow" else home
	var far := Vector2(to.x - body.position.x, to.z - body.position.z).length()
	mood = "MOOD_FOLLOW" if order == "follow" else ("MOOD_FULL" if order == "gather" else "MOOD_IDLE")
	if mood == "MOOD_IDLE" and mates.any(func(m: Helper) -> bool: return m != self and not m.job.is_empty()):
		mood = "MOOD_SUPERVISE"
	if far > (3.0 if order == "follow" else 2.5) or not _way.is_empty() and far > 2.0:
		if not _way.is_empty() and _way[-1].distance_to(to) > 2.0:
			_way.clear()  # the leader went on
			_nearest = 1000.0
		if not _walk(delta, to):
			_tries = 0
		return
	_way.clear()
	_tries = 0
	body.step(delta, Vector3.ZERO, body.position - body.basis.z, false)
