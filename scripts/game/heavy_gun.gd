class_name HeavyGun
extends FieldGun
## A long gun on a cross: it reaches farther than anything else and hits twice as hard, but loading takes its time.
## Its crew pushes it on two borrowed axles; once it stands in its place, it stays there.

const ROUNDS := 8
## Where the gunner sits, and the wheel he turns.
const SEAT := Vector3(-0.76, 0.74, 0.91)
const HANDS := Vector3(-0.60, 0.86, 0.30)
const HINGE := Vector3(0, 1.69, 0.60)
const LIFT := 0.32

## It stands where the player wanted it.
var placed := false
var _rig: Skeleton3D
var _axles := Node3D.new()
var _model: Node3D
var _for_good := false


func _build() -> void:
	reach = 78.0
	nearest = 14.0
	loaded = 6.0
	places = [Vector3(-0.76, 0, 1.35), Vector3(0.42, 0, 1.95)]
	crates = Vector3(1.75, 0, 2.7)
	breech = Vector3(0, 1.71, 1.25)
	axis = HINGE
	muzzle_z = -4.25
	half = Vector3(1.1, 0.8, 1.1)
	power = VoxelBuilding.HEAVY_SHELL
	crater = 1.9
	_model = SoldierRig.load_model("heavy_gun", self)
	_rig = _model.find_children("*", "Skeleton3D")[0]
	_barrel = Node3D.new()
	add_child(_barrel)
	_barrel.position = axis
	_shell = SoldierRig.load_model("heavy_shell", self)
	_shell.hide()
	add_child(_load_of_air)
	var s := LowPoly.new()
	for z: float in [-1.35, 1.35]:
		s.prism(Vector3(-1.0, 0.34, z), 0.05, 0.05, 2.0, 6, Color("3d4038"), Basis(Vector3.BACK, -PI / 2))
		for x: float in [-1.0, 0.86]:
			s.prism(Vector3(x, 0.34, z), 0.34, 0.34, 0.14, 12, Color("34332e"), Basis(Vector3.BACK, -PI / 2))
			s.prism(Vector3(x - 0.01, 0.34, z), 0.17, 0.17, 0.16, 8, Color("6b7143"), Basis(Vector3.BACK, -PI / 2))
	s.attach(_axles)
	add_child(_axles)
	_show_axles()


func _show_axles() -> void:
	_axles.visible = not placed
	_model.position.y = 0.0 if placed else LIFT


func full_load() -> int:
	return ROUNDS


func can_move() -> bool:
	return not placed


func wants_crew() -> bool:
	return placed or rolling


## The first place that the player chooses is also the last one; [param first] is only the way out of the factory.
func roll_to(at: Vector3, yaw: float, ways: PathMap, first := Vector3.INF) -> bool:
	if placed or not super(at, yaw, ways, first):
		return false
	_for_good = first == Vector3.INF
	return true


func step(delta: float) -> void:
	var before := rolling
	super(delta)
	if before and not rolling:
		placed = _for_good
		_show_axles()
	if not wants_crew():
		for i in 2:
			release(i)


func release(i: int) -> void:
	if crew[i]:
		crew[i].lift = 0.0
		crew[i].rig.position.y = 0.0
	super(i)


func leave() -> void:
	release(0)
	super()


## The barrel is high above any bags.
func _make_embrasure() -> void:
	pass


## The cross stays as it lies while the rest turns on it.
func _show_barrel(recoil: float) -> void:
	_barrel.position = axis
	_barrel.rotation.x = _pitch
	_rig.set_bone_pose_rotation(_rig.find_bone("base"), Quaternion(Vector3.UP, -_off))
	_rig.set_bone_pose_rotation(_rig.find_bone("mount"), Quaternion(Vector3.UP, _off))
	_rig.set_bone_pose_rotation(_rig.find_bone("barrel"), Quaternion(Vector3.RIGHT, _pitch))
	var tube := _rig.find_bone("tube")
	_rig.set_bone_pose_position(tube, _rig.get_bone_rest(tube).origin + Vector3(0, 0, recoil))


func _throw_case() -> void:
	field.effects.throw_case("heavy_shell_case", _barrel.global_transform * Vector3(0, 0.02, 0.7), rotation.y,
		global_basis * Vector3(randf_range(-0.6, 0.3), randf_range(1.4, 2.0), randf_range(1.9, 2.6)), 0.8)


## The gunner sits, the loader stands behind the breech; a lonely gunner has to get up for every shell.
func _pose_gunner() -> void:
	var man := crew[0]
	var at := to_global(SEAT - Vector3(0, 0.6, 0))
	man.position = Vector3(at.x, field.floor_at(at.x, at.z, global_position.y), at.z)
	man.rotation.y = rotation.y
	man.lift = SEAT.y - 0.6
	man.rig.position.y = man.lift
	var turning := Vector3(0, cos(_t * 4.0), sin(_t * 4.0)) * 0.09
	man.rig.pose_sit(man.rig.to_local(to_global(HANDS + turning)), Vector3(0.22, 0.95, -0.40), 0.1)
