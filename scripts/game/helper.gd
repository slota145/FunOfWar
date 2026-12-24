class_name Helper
extends RefCounted
## The head of a helper: looks for a job that fits his order, walks there and does it.

const ORDERS: Array[String] = ["build", "gather", "follow"]
const NAME := "HELPER_NAME"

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
var _way := PackedVector3Array()
var _rest := 0.0
var _stuck := 0.0
var _tries := 0
var _nearest := 1000.0
var _label: Label3D
## Things he could not reach: he leaves them for a while (target -> time when he tries again).
var _avoid := {}
var _t := 0.0


func _init(man: PlayerSoldier, at: Yard, map: PathMap, boss: Node3D) -> void:
	body = man
	yard = at
	ways = map
	leader = boss
	home = man.position
	_label = Yard._sign(body, Vector3(0, 2.1, 0))
	_label.font_size = 40
	_label.text = body.tr(NAME)


func next_order() -> void:
	order = ORDERS[(ORDERS.find(order) + 1) % ORDERS.size()]
	job = {}
	_way.clear()
	_rest = 0.0


func step(delta: float) -> void:
	_t += delta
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
	if _at_job():
		_way.clear()
		if yard.act(body, job, delta):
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
	if order == "follow":
		return {}  # his hands stay as they are
	if cargo != "":
		if order == "build":
			for plan in yard.plans:
				if plan.data()["item"] == cargo and plan.lacks() > 0 and _may(yard.offer("deliver", plan)):
					return yard.offer("deliver", plan)
		return yard.offer("store", cargo)
	if order == "gather":
		return _source("wood" if int(yard.stock["wood"]) <= int(yard.stock["bags"]) else "bags")
	# plans in the order in which the player placed them
	for plan in yard.plans:
		var work := yard.offer("build", plan)
		if not _may(work):
			continue
		if plan.can_work():
			return work
		if plan.lacks() > 0:
			var kind: String = plan.data()["item"]
			return yard.offer("take", kind) if int(yard.stock[kind]) > 0 else _source(kind)
	return {}


## Where to get more of something that is not in the pile.
func _source(kind: String) -> Dictionary:
	if kind == "bags":
		for item in yard.loose:
			if item["kind"] == kind and _may(yard.offer("pick", item)):
				return yard.offer("pick", item)
		return yard.offer("fill", null)
	var best := {}
	var nearest := 1000.0
	for item in yard.loose:
		var far := body.position.distance_to(item["at"])
		if item["kind"] == kind and far < nearest and _may(yard.offer("pick", item)):
			nearest = far
			best = yard.offer("pick", item)
	if not best.is_empty():
		return best
	for solid in yard.field.solids:
		var far := body.position.distance_to(solid.at) + solid.at.distance_to(yard.pile_at["wood"])
		if solid.kind == "tree" and not solid.fallen and far < nearest and _may(yard.offer("chop", solid)):
			nearest = far
			best = yard.offer("chop", solid)
	return best


func _at_job() -> bool:
	var at := body.position
	match job["do"]:
		"deliver", "build":
			var far: float = job["target"].far(at)
			# beside bags and wire, not in the middle of them
			return far < 1.1 and (far > 0.28 or job["target"].kind == "trench" or job["do"] == "deliver")
		"store", "take":
			return yard._pile_far(job["target"], at) < 0.9
		"fill":
			return Vector2(at.x - yard.sand_at.x, at.z - yard.sand_at.z).length() < 1.9
		"chop":
			return Vector2(at.x - job["at"].x, at.z - job["at"].z).length() < 1.15
	return Vector2(at.x - job["at"].x, at.z - job["at"].z).length() < 0.9


## Where to stand for the job.
func _spot() -> Vector3:
	var at: Vector3 = job["at"]
	if job["do"] in ["build", "deliver"]:
		var plan: Yard.Plan = job["target"]
		var side := signf(plan.to_own(body.position).z)
		return at + Vector3(0, 0, (side if side != 0.0 else 1.0) * (float(plan.data()["half"].z) + 0.6)).rotated(Vector3.UP, plan.yaw)
	return at


# --- walking ---

## Follows the way to a place; false once he gives up.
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
		_way.clear()
		return _tries < 4
	return true


func _wait(delta: float) -> void:
	var to := leader.position if order == "follow" else home
	var far := Vector2(to.x - body.position.x, to.z - body.position.z).length()
	mood = "MOOD_FOLLOW" if order == "follow" else "MOOD_IDLE"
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
