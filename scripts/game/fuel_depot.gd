class_name FuelDepot
extends Node3D
## The fuel depot: two tanks and a hand pump. Whoever works the lever fills a drum and rolls it away.

## Radius and height of a drum.
const DRUM := 0.30
const DRUM_TALL := 0.88
## Where one stands to pump, seen from the pump, and the space that stays free around it.
const HANDLE := Vector3(0, 0, -0.72)
const ROOM := 4.2
const TANK := Color("8f9694")
const RED := Color("a83c2c")

var field: Battlefield
var _lever := Node3D.new()
var _filled: Node3D
var _left := 0.0


func _init(on: Battlefield, at: Vector3) -> void:
	field = on
	position = at
	for spot: Vector3 in [Vector3(-1.45, 0, 2.1), Vector3(1.05, 0, 2.4)]:
		field.add_solid("prop", _make_tank(), _ground(at + spot), 0.0, Vector3(0.95, 1.6, 0.95))
	field.add_solid("prop", _make_pump(), at, 0.0, Vector3(0.24, 0.55, 0.24))
	add_child(_lever)
	_lever.position = Vector3(0, 0.98, -0.05)
	var s := LowPoly.new()
	s.box(Vector3(0, 0.0, -0.22), Vector3(0.05, 0.05, 0.50), Yard.IRON.darkened(0.3))
	s.prism(Vector3(-0.17, 0, -0.46), 0.024, 0.024, 0.34, 6, RED, Basis(Vector3.BACK, -PI / 2))
	s.attach(_lever)
	_lever.rotation.x = 0.55
	for i in 5:
		var drum := make_drum()
		field.add_solid("prop", drum, _ground(at + Vector3(2.75 + 0.64 * (i % 2), 0, 0.3 + 0.62 * (i / 2))), i * 1.3, Vector3(0.28, 0.44, 0.28))
	_filled = make_drum()
	add_child(_filled)
	_filled.position = Vector3(0.62, 0, -0.35)
	_filled.hide()
	Yard.make_sign(self, Vector3(0, 1.9, 0)).text = tr("SIGN_FUEL")


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)


static func make_drum() -> Node3D:
	var holder := Node3D.new()
	SoldierRig.load_model("barrel", holder)
	return holder


func _process(delta: float) -> void:
	_left -= delta
	if _left < 0.0:
		_filled.hide()
		_lever.rotation.x = lerpf(_lever.rotation.x, 0.55, 1.0 - exp(-delta * 6.0))


## Somebody has the lever: 0 up, 1 pressed down.
func press(share: float) -> void:
	_lever.rotation.x = lerpf(0.55, -0.35, share)
	_filled.show()
	_left = 0.4


## An upright tank with iron hoops, a ladder and a pipe towards the pump.
static func _make_tank() -> Node3D:
	var s := LowPoly.new()
	s.prism(Vector3.ZERO, 1.12, 1.08, 0.14, 14, Color("8a8272"))
	s.prism(Vector3(0, 0.14, 0), 0.95, 0.95, 2.75, 14, TANK)
	for y: float in [0.16, 1.0, 1.9, 2.8]:
		s.prism(Vector3(0, y, 0), 0.985, 0.985, 0.09, 14, TANK.darkened(0.28))
	s.prism(Vector3(0, 2.89, 0), 0.97, 0.30, 0.32, 14, TANK.lightened(0.1))
	s.prism(Vector3(0, 3.2, 0), 0.16, 0.16, 0.14, 8, Yard.IRON.darkened(0.3))
	for x: float in [-0.19, 0.19]:
		s.box(Vector3(x, 1.65, -1.06), Vector3(0.045, 3.0, 0.045), Yard.IRON.darkened(0.35))
	for i in 9:
		s.box(Vector3(0, 0.35 + i * 0.32, -1.06), Vector3(0.38, 0.035, 0.035), Yard.IRON.darkened(0.2))
	# a red flame on a white board: smoking is for others
	s.box(Vector3(0.62, 1.55, -0.80), Vector3(0.46, 0.46, 0.03), Color("ece4cc"), Basis(Vector3.UP, -0.66))
	s.box(Vector3(0.64, 1.52, -0.825), Vector3(0.20, 0.20, 0.03), RED, Basis(Vector3.UP, -0.66) * Basis(Vector3.BACK, PI / 4))
	s.prism(Vector3(0, 0.35, -0.9), 0.06, 0.06, 0.55, 6, Yard.IRON.darkened(0.3), Basis(Vector3.RIGHT, -PI / 2))
	var holder := Node3D.new()
	s.attach(holder)
	return holder


static func _make_pump() -> Node3D:
	var s := LowPoly.new()
	s.box(Vector3(0, 0.05, 0), Vector3(0.62, 0.10, 0.62), Color("6f5a3e"))
	s.prism(Vector3(0, 0.10, 0), 0.15, 0.12, 0.72, 8, RED)
	s.prism(Vector3(0, 0.82, 0), 0.17, 0.17, 0.07, 8, RED.darkened(0.25))
	s.prism(Vector3(0, 0.89, 0), 0.07, 0.05, 0.16, 8, Yard.IRON)
	# the hose hangs down to the drum beside it
	for part: Array in [[Vector3(0.12, 0.66, 0), Vector3(0.34, 0.80, -0.1)], [Vector3(0.34, 0.80, -0.1), Vector3(0.54, 0.96, -0.28)],
			[Vector3(0.54, 0.96, -0.28), Vector3(0.62, 0.88, -0.35)]]:
		var way: Vector3 = part[1] - part[0]
		s.prism(part[0], 0.035, 0.035, way.length(), 6, Color("2f2b27"), Basis(Quaternion(Vector3.UP, way.normalized())))
	var holder := Node3D.new()
	s.attach(holder)
	return holder
