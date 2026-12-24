class_name FieldGunModel
extends Node3D
## Low-poly anti-tank gun made in code, firing towards -Z. The barrel slides back on firing.

const STEEL := Color("5a6047")
const DARK := Color("33362b")

## Slides along Z when the gun recoils.
var barrel := Node3D.new()


func _init() -> void:
	var forward := Basis(Vector3.RIGHT, -PI / 2)
	var frame := LowPoly.new()
	for x: float in [-0.62, 0.62]:
		var axle := Basis(Vector3.FORWARD, PI / 2)
		frame.prism(Vector3(x - 0.07, 0.42, 0), 0.42, 0.42, 0.14, 12, DARK, axle)
		frame.prism(Vector3(x - 0.09, 0.42, 0), 0.24, 0.24, 0.18, 8, STEEL.lightened(0.12), axle)
	frame.box(Vector3(0, 0.45, 0), Vector3(1.2, 0.14, 0.2), DARK)
	for x: float in [-1.0, 1.0]:
		var spread := Basis(Vector3.UP, 0.22 * x)
		frame.box(Vector3(0.2 * x, 0.3, 0) + spread * Vector3(0, -0.08, 1.1), Vector3(0.13, 0.13, 2.2), STEEL,
			spread * Basis(Vector3.RIGHT, 0.12))
		frame.box(Vector3(0.36 * x, 0.92, -0.18), Vector3(0.56, 0.85, 0.05), STEEL, Basis(Vector3.UP, -0.2 * x))
	frame.attach(self)
	add_child(barrel)
	barrel.position = Vector3(0, 0.88, 0)
	var tube := LowPoly.new()
	tube.box(Vector3(0, 0, 0.25), Vector3(0.22, 0.24, 0.45), DARK)
	tube.box(Vector3(0, -0.12, -0.35), Vector3(0.16, 0.12, 1.0), STEEL.darkened(0.15))
	tube.prism(Vector3(0, 0, 0), 0.075, 0.055, 2.3, 8, STEEL, forward)
	tube.prism(Vector3(0, 0, -2.2), 0.1, 0.1, 0.24, 8, DARK, forward)
	tube.attach(barrel)


## World position of the muzzle and of the breech, where cases fly out.
func muzzle() -> Vector3:
	return barrel.to_global(Vector3(0, 0, -2.5))


func breech() -> Vector3:
	return barrel.to_global(Vector3(0, 0, 0.5))
