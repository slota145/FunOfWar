class_name Factory
extends Node3D
## The great hall where guns and tanks are made. One thing after another is put together on its floor, and leaves
## through the gate: tanks on their own tracks, guns pushed by their crews.

## Orders; what the player reads and what they cost is in Yard.PLANS.
const MAKES: Array[String] = ["make_gun", "make_heavy_gun", "medium_tank", "heavy_tank"]
## How many of each there may be, without the gun that is there from the beginning.
const MOST := {"make_gun": 3, "make_heavy_gun": 2, "medium_tank": 3, "heavy_tank": 2}
const QUEUE := 4
## The floor above the ground, metres from the middle of the hall to the place outside where everything is out,
## and half the width of the way there, which has to stay free.
const FLOOR := 0.1
const OUT := 9.6
const WAY := 2.4
const FRONT := 4.4

var yard: Yard
var field: Battlefield
var house: VoxelBuilding
## Ordered, but not begun.
var queue: Array[String] = []
## What has just been made and is still on its way out.
var leaving: Node3D
var _look := 0.0


## A field gun that is being put together: first the carriage, then the barrel.
class GunFrame:
	extends Node3D
	var _barrel: Node3D

	func _init() -> void:
		SoldierRig.load_model("gun_carriage", self)
		_barrel = SoldierRig.load_model("gun_barrel", self)
		_barrel.position.y = 0.88

	func mount(share: float) -> void:
		visible = share > 0.0
		_barrel.visible = share >= 0.6


func _init(on: Yard) -> void:
	yard = on
	field = on.field
	yard.plant = self


## Anything that is put together piece by piece: it has mount(share).
static func frame(kind: String) -> Node3D:
	if kind == "make_gun":
		return GunFrame.new()
	return MachineRig.new(kind.trim_prefix("make_"))


## The hall stands; trees in front of its gate have to go.
func open(at: VoxelBuilding) -> void:
	house = at
	var trees: Array[Battlefield.Solid] = []
	field.woods.near(at.position + _ahead() * OUT * 0.8, OUT, trees)
	trees.append_array(field.solids_near(at.position + _ahead() * OUT * 0.8, OUT))
	for tree in trees:
		if tree.kind == "tree" and in_the_way(tree.at):
			field.knock_down(tree, at.position)


func is_open() -> bool:
	return house != null and house.integrity() > Yard.RUIN


func _ahead() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, house.rotation.y)


## Where things stand when they are out.
func exit() -> Vector3:
	return house.position + _ahead() * OUT


## Whether something here would close the gate.
func in_the_way(at: Vector3) -> bool:
	return house != null and _before(at, house.position, house.rotation.y)


static func _before(at: Vector3, from: Vector3, yaw: float) -> bool:
	var p := (at - from).rotated(Vector3.UP, -yaw)
	return absf(p.x) < WAY and p.z < 0.0 and p.z > -OUT - 3.4


## Whether tanks could leave a hall that stands here.
func has_way_out(at: Vector3, yaw: float) -> bool:
	var things := field.solids.duplicate()
	field.woods.near(at, OUT + 5.0, things)
	for i in 10:
		for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var p := at + Vector3(x * WAY, 0, -FRONT - 0.6 - i * 0.85).rotated(Vector3.UP, yaw)
			var ground := field.terrain.height_at(p.x, p.z)
			if field.blocked(p.x, p.z, ground) or field.is_deep(p.x, p.z) or absf(ground - field.terrain.height_at(at.x, at.z)) > 1.3:
				return false
			for solid: Battlefield.Solid in things:
				if not solid.fallen and not solid.kind in ["vehicle", "tree"] and solid.holds(Vector3(p.x, solid.at.y + 0.1, p.z), 0.05):
					return false
			for plan in yard.plans:
				if plan.far(p) < 0.05:
					return false
	return true


# --- orders ---

func _made() -> Array[Yard.Plan]:
	return yard.plans.filter(func(p: Yard.Plan) -> bool: return p.kind in MAKES)


## On the floor and in the queue.
func count_of(kind: String) -> int:
	return queue.count(kind) + _made().filter(func(p: Yard.Plan) -> bool: return p.kind == kind).size()


func existing(kind: String) -> int:
	match kind:
		"make_gun":
			return yard.guns.filter(func(g: FieldGun) -> bool: return not g is GunNest and not g is HeavyGun).size() - 1
		"make_heavy_gun":
			return yard.guns.filter(func(g: FieldGun) -> bool: return g is HeavyGun).size()
	return yard.tanks.filter(func(t: Tank) -> bool: return t.kind == kind and not t.wrecked).size()


func is_enough(kind: String) -> bool:
	return existing(kind) + count_of(kind) >= int(MOST[kind])


func may(kind: String) -> bool:
	return is_open() and queue.size() + _made().size() < QUEUE and not is_enough(kind)


func order(kind: String) -> bool:
	if not may(kind):
		return false
	queue.append(kind)
	_look = 0.0
	return true


func step(delta: float) -> void:
	_look -= delta
	if _look > 0.0 or house == null:
		return
	_look = 0.5
	if not is_instance_valid(leaving) or Machine.flat_far(leaving.position, house.position) > OUT - 1.0:
		leaving = null
	if queue.is_empty() or not is_open() or leaving or not _made().is_empty():
		return
	var plan := yard.add_plan(queue.pop_front(), house.position, house.rotation.y)
	plan.at.y = house.position.y + FLOOR
	plan.node.position = plan.at
	yard.changed.emit()


## The last blow of a hammer: out it goes.
func finish(plan: Yard.Plan) -> void:
	if plan.kind in ["medium_tank", "heavy_tank"]:
		var tank := Tank.new(field, plan.kind)
		tank.enlist()
		tank.place(plan.at, plan.yaw)
		tank.leaving = OUT
		leaving = tank
	else:
		var gun: FieldGun = HeavyGun.new(field) if plan.kind == "make_heavy_gun" else FieldGun.new(field)
		gun.place(plan.at, plan.yaw)
		leaving = gun
		var kind := "heavy_gun" if gun is HeavyGun else "gun"
		gun.roll_to(_parking(kind), plan.yaw, yard.ways, exit())
	Sounds.at(field, "voice_yes", plan.at, -4.0)
	yard.made.emit(leaving)


## A free place near the gate where a gun can wait for its orders.
func _parking(kind: String) -> Vector3:
	var gate := exit()
	for far: float in [4.5, 6.0, 7.5, 9.0]:
		for i in 12:
			var at := gate + Vector3.FORWARD.rotated(Vector3.UP, house.rotation.y + ((i + 1) / 2) * (1 if i % 2 else -1) * TAU / 12.0) * far
			at.y = field.terrain.height_at(at.x, at.z)
			if yard.fits(kind, at, house.rotation.y):
				return at
	gate.y = field.terrain.height_at(gate.x, gate.z)
	return gate
