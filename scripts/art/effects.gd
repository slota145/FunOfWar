class_name Effects
extends Node3D
## Dust, smoke, flashes, tracers and flying cases. Bursts come from small pools, so a long fight adds no nodes.

const MAX_CASES := 14
const EARTH := Color("80603f")
const SMOKE := Color(0.72, 0.69, 0.63, 0.8)

## (x, z) -> metres: where cases land.
var ground: Callable
## Flying or resting cases: {"node", "speed", "spin", "sound"}; speed is zero once a case lies still.
var cases: Array[Dictionary] = []
var _pools := {}
var _flash := OmniLight3D.new()
var _tracers: Array[MeshInstance3D] = []


func _init(ground_height: Callable) -> void:
	ground = ground_height
	_flash.light_color = Color("ffbe5c")
	_flash.light_energy = 0.0
	_flash.omni_range = 8.0
	add_child(_flash)


func _process(delta: float) -> void:
	_flash.light_energy = maxf(0.0, _flash.light_energy - delta * 40.0)
	for tracer in _tracers:
		tracer.visible = tracer.visible and tracer.get_meta("until", 0) > Time.get_ticks_msec()
	move_cases(delta)


static func particles(parent: Node3D, amount: int, life: float, size: float, color: Color, one_shot: bool,
		at := Vector3.ZERO) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.emitting = not one_shot
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.particle_flag_rotate_y = true
	p.angle_max = 360.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 0.5))
	shrink.add_point(Vector2(0.3, 1))
	shrink.add_point(Vector2(1, 0))
	p.scale_amount_curve = shrink
	parent.add_child(p)
	return p


## A cloud of cubes flying along [param way]; [param kind] names its pool: "dirt", "blast", "dust", "smoke".
func burst(kind: String, at: Vector3, way := Vector3.UP, color := EARTH) -> void:
	if not _pools.has(kind):
		_pools[kind] = {"next": 0, "all": [] as Array[CPUParticles3D]}
		for i in (3 if kind == "blast" else 5):
			_pools[kind]["all"].append(_make(kind))
	var pool: Dictionary = _pools[kind]
	var all: Array[CPUParticles3D] = pool["all"]
	var p := all[pool["next"]]
	pool["next"] = (int(pool["next"]) + 1) % all.size()
	p.position = at
	p.direction = way
	((p.mesh as BoxMesh).material as StandardMaterial3D).albedo_color = color
	p.restart()


func _make(kind: String) -> CPUParticles3D:
	var p: CPUParticles3D
	match kind:
		"blast":
			p = particles(self, 44, 1.5, 0.3, EARTH, true)
			p.spread = 34.0
			p.initial_velocity_min = 3.0
			p.initial_velocity_max = 9.0
			p.gravity = Vector3(0, -9.8, 0)
		"smoke":
			p = particles(self, 24, 1.6, 0.36, SMOKE, true)
			p.spread = 24.0
			p.initial_velocity_min = 1.0
			p.initial_velocity_max = 6.0
			p.damping_min = 4.0
			p.damping_max = 6.0
			p.gravity = Vector3(0, 0.7, 0)
		"dirt":
			p = particles(self, 12, 0.8, 0.1, EARTH, true)
			p.spread = 14.0
			p.initial_velocity_min = 3.0
			p.initial_velocity_max = 4.2
			p.gravity = Vector3(0, -9.8, 0)
		_:
			p = particles(self, 8, 0.6, 0.09, EARTH, true)
			p.spread = 38.0
			p.initial_velocity_min = 1.0
			p.initial_velocity_max = 3.0
			p.gravity = Vector3(0, -6.0, 0)
	p.explosiveness = 0.95
	return p


func flash(at: Vector3, energy := 8.0) -> void:
	_flash.position = at
	_flash.light_energy = energy


## A thin bright line that is gone in a moment.
func tracer(from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 0.5:
		return
	var line: MeshInstance3D = null
	for one in _tracers:
		if not one.visible:
			line = one
	if line == null:
		line = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.025, 0.025, 1.0)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("ffe9a8")
		box.material = material
		line.mesh = box
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(line)
		_tracers.append(line)
	var way := to - from
	line.transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.RIGHT)
		.scaled_local(Vector3(1, 1, way.length())), (from + to) * 0.5)
	line.set_meta("until", Time.get_ticks_msec() + 60)
	line.show()


## An empty case flies out, bounces once and stays on the ground until newer ones take its place.
func throw_case(model: String, at: Vector3, turn: float, speed: Vector3, size := 1.0, sound := "case_big") -> void:
	if cases.size() >= MAX_CASES:
		(cases.pop_front()["node"] as Node3D).queue_free()
	var node := SoldierRig.load_model(model, self)
	node.position = at
	node.rotation.y = turn
	node.scale = Vector3.ONE * size
	cases.append({"node": node, "spin": randf_range(6.0, 11.0), "speed": speed, "sound": sound})


func move_cases(delta: float) -> void:
	for case in cases:
		var speed: Vector3 = case["speed"]
		if speed == Vector3.ZERO:
			continue
		var node: Node3D = case["node"]
		speed.y -= 9.8 * delta
		node.position += speed * delta
		node.rotate_object_local(Vector3.RIGHT, float(case["spin"]) * delta)
		var low: float = ground.call(node.position.x, node.position.z) + 0.06 * node.scale.x
		if node.position.y < low and speed.y < 0.0:
			node.position.y = low
			if case["sound"] != "":
				Sounds.at(self, case["sound"], node.position, -8.0)
				case["sound"] = ""
			speed = Vector3(speed.x * 0.5, -speed.y * 0.4, speed.z * 0.5)
			case["spin"] = float(case["spin"]) * 0.5
			if speed.y < 0.5:
				speed = Vector3.ZERO
				node.rotation = Vector3(0, randf() * TAU, 0)
		case["speed"] = speed
