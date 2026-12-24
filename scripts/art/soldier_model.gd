class_name SoldierModel
extends Node3D
## A chunky low-poly soldier made in code, about 1.7 m tall, facing -Z. Separate joints for the body,
## head, arms and legs; poses are plain rotations, animated by whoever owns the model.

const SKIN := Color("d9a57c")
const BOOTS := Color("3a2c20")
const STRAP := Color("5b4226")

## Joints. Everything above the hips hangs on the body.
var body := Node3D.new()
var head := Node3D.new()
var arm_l := Node3D.new()
var arm_r := Node3D.new()
var leg_l := Node3D.new()
var leg_r := Node3D.new()


func _init(uniform := Color("6f7346"), helmet := Color("4c5233")) -> void:
	add_child(body)
	body.position.y = 0.72
	var dark := uniform.darkened(0.18)

	var torso := LowPoly.new()
	torso.box(Vector3(0, 0.27, 0), Vector3(0.44, 0.56, 0.28), uniform, Basis.IDENTITY, 0.92)
	torso.box(Vector3(0, 0.05, 0), Vector3(0.47, 0.08, 0.31), STRAP)
	for x: float in [-0.13, 0.13]:
		torso.box(Vector3(x, 0.32, 0), Vector3(0.05, 0.5, 0.3), STRAP)
		torso.box(Vector3(x, 0.08, -0.17), Vector3(0.12, 0.13, 0.07), STRAP.lightened(0.12))
	torso.box(Vector3(0, 0.33, 0.21), Vector3(0.32, 0.3, 0.15), Color("8a7a50"))
	torso.prism(Vector3(-0.2, 0.52, 0.21), 0.07, 0.07, 0.4, 6, Color("9c9270"), Basis(Vector3.FORWARD, PI / 2))
	torso.attach(body)

	body.add_child(head)
	head.position = Vector3(0, 0.56, 0)
	var skull := LowPoly.new()
	skull.box(Vector3(0, 0.16, 0), Vector3(0.27, 0.27, 0.27), SKIN)
	skull.box(Vector3(0, 0.13, -0.16), Vector3(0.07, 0.08, 0.06), SKIN.darkened(0.12))
	for x: float in [-0.065, 0.065]:
		skull.box(Vector3(x, 0.175, -0.137), Vector3(0.035, 0.05, 0.01), Color("2a211c"))
	skull.box(Vector3(0, 0.065, -0.142), Vector3(0.13, 0.03, 0.02), Color("6b4a2c"))
	skull.prism(Vector3(0, 0.265, 0), 0.235, 0.2, 0.06, 8, helmet.darkened(0.1))
	skull.prism(Vector3(0, 0.32, 0), 0.195, 0.11, 0.13, 8, helmet)
	skull.attach(head)

	for side: float in [-1.0, 1.0]:
		var arm := arm_l if side < 0 else arm_r
		body.add_child(arm)
		arm.position = Vector3(0.28 * side, 0.49, 0)
		var sleeve := LowPoly.new()
		sleeve.box(Vector3(0, -0.2, 0), Vector3(0.13, 0.46, 0.15), dark)
		sleeve.box(Vector3(0, -0.48, 0), Vector3(0.11, 0.12, 0.12), SKIN)
		sleeve.attach(arm)

		var leg := leg_l if side < 0 else leg_r
		add_child(leg)
		leg.position = Vector3(0.115 * side, 0.74, 0)
		var trouser := LowPoly.new()
		trouser.box(Vector3(0, -0.25, 0), Vector3(0.19, 0.5, 0.21), dark.darkened(0.08))
		trouser.box(Vector3(0, -0.6, 0), Vector3(0.18, 0.28, 0.2), BOOTS)
		trouser.box(Vector3(0, -0.68, -0.09), Vector3(0.18, 0.12, 0.2), BOOTS)
		trouser.attach(leg)


## Raises both arms forward by [param angle] (radians, 0 = hanging).
func reach(angle: float) -> void:
	arm_l.rotation.x = angle
	arm_r.rotation.x = angle


## Steps in place; [param phase] in radians, [param size] is the swing.
func stride(phase: float, size: float, swing_arms := true) -> void:
	leg_l.rotation.x = sin(phase) * size
	leg_r.rotation.x = -sin(phase) * size
	body.position.y = 0.72 + absf(cos(phase)) * 0.04 * minf(size * 2.0, 1.0)
	if swing_arms:
		arm_l.rotation.x = -sin(phase) * size
		arm_r.rotation.x = sin(phase) * size
