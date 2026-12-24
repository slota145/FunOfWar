class_name BattleTest
extends Screen
## Measures how big a battle this device can carry: ever larger ones, then the largest again with single things
## switched off (what costs how much), and a house shot to pieces. Ends with a report to copy.
## The soldiers have no real wits yet, but walk, shoot and dig with the same code as the player's own one.

const OURS: Array[String] = ["soldier", "soldier", "soldier", "machine_gunner", "engineer", "medic", "officer"]
const CHUNKS := 9
## A battle this slow (frames per second) is the last one: bigger ones would only heat the phone.
const TOO_SLOW := 15.0
const SMOOTH := 50.0
const PLAYABLE := 30.0
## A change of the picture may choke the first frames, so at least so many pass before measuring.
const SETTLE_FRAMES := 12
## The largest battle again, each time with one thing changed; "again" at the end shows a device slowing down from heat.
const VARIANTS: Array[String] = ["base", "shadows", "pixels", "statues", "hidden", "quiet", "closeup", "again"]


## One man of the battle and his very simple mind.
class Fighter:
	var body: PlayerSoldier
	var side := 1.0
	var goal := Vector3.ZERO
	var aim := Vector3.ZERO
	var left := 0.0
	var walks := false


## Soldiers in the following battles, and seconds of settling down and of measuring. Tests make them shorter.
var sizes: Array[int] = [10, 20, 40, 60, 80, 100, 150, 200, 300]
var settle := 1.2
var measure := 4.5
var measure_variant := 2.5

## "intro", "battle", "variant", "house" or "done".
var stage := "intro"
var results: Array[Dictionary] = []
var variants := {}
var house := {}
var field := Battlefield.new()
var fighters: Array[Fighter] = []
var tanks: Array[Tank] = []

var _camera := Camera3D.new()
var _sun: DirectionalLight3D
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _index := -1
var _t := 0.0
var _clock := 0
var _settling := 0
var _measured := 0.0
var _boom := 0.0
var _variant := ""
var _vsync := DisplayServer.VSYNC_ENABLED
var _interrupted := false
var _collapsing: VoxelBuilding
## Samples of the running measurement: milliseconds of every frame, and sums of the rest.
var _frames := PackedFloat32Array()
var _sums := {}
var _fighters_ms := 0.0
var _tanks_ms := 0.0

@onready var _intro: Control = %Intro
@onready var _running: Control = %Running
@onready var _done: Control = %Done


func _ready() -> void:
	_rng.seed = 7
	_noise.seed = 4
	_noise.frequency = 0.04
	add_child(field)
	move_child(field, 0)
	field.setup(CHUNKS, _height, _kind)
	_sun = field.add_light()
	_sun.shadow_enabled = Game.shadows()
	_add_world()
	field.add_child(_camera)
	_camera.fov = 50.0
	_camera.far = 160.0
	_camera.current = true
	_place_camera()
	_vsync = DisplayServer.window_get_vsync_mode()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	%Start.pressed.connect(start)
	%Again.pressed.connect(get_tree().change_scene_to_file.bind(Game.BATTLE_TEST))
	%Copy.pressed.connect(_copy)
	for button: Button in [%Back, %Menu]:
		button.pressed.connect(_leave)
	%Stop.pressed.connect(go_back)
	%Start.grab_focus.call_deferred()


func _exit_tree() -> void:
	DisplayServer.window_set_vsync_mode(_vsync)
	get_viewport().scaling_3d_scale = 1.0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)


func _notification(what: int) -> void:
	super(what)
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_interrupted = _interrupted or stage in ["battle", "variant", "house"]


## Back during the test ends it early, with the results so far.
func go_back() -> void:
	if stage in ["intro", "done"] or results.is_empty():
		_leave()
	else:
		_finish()


func _leave() -> void:
	get_tree().change_scene_to_file(Game.MAIN_MENU)


# --- the place ---

func _height(x: float, z: float) -> float:
	var h := _noise.get_noise_2d(x, z) * 0.9 + 0.35
	for flat: Vector3 in [Vector3(-17, 9, -17), Vector3(17, 9, -19), Vector3(24, 7, 12)]:
		h = lerpf(0.0, h, smoothstep(flat.y - 1.0, flat.y + 3.0, Vector2(x - flat.x, z - flat.z).length()))
	return h - 1.0 if absf(x) < 26.0 and absf(absf(z) - _trench(x)) < 0.6 else h


static func _trench(x: float) -> float:
	return 7.0 + (0.75 if fposmod(x, 6.0) < 3.0 else 0.0)


func _kind(x: float, z: float) -> int:
	return Terrain.SOIL if absf(x) < 27.0 and absf(absf(z) - _trench(x)) < 1.3 else Terrain.GRASS


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, field.terrain.height_at(at.x, at.z), at.z)


func _add_world() -> void:
	_collapsing = field.add_building("house", Vector3(-17, 0, -17), 0.0)
	field.add_building("barn", Vector3(17, 0, -19), 0.0)
	field.add_building("shed", Vector3(24, 0, 12), PI / 2)
	for i in 10:
		var side := 1.0 if i % 2 == 0 else -1.0
		field.add_solid("prop", SoldierRig.load_model("sandbags_straight", field),
			_on_ground(Vector3(-20.0 + i * 4.4, 0, side * 4.6)), 0.0, Vector3(1.0, 0.5, 0.23))
	var kinds := ["tree_spruce", "tree_oak", "tree_birch"]
	for i in 30:
		var angle := TAU * i / 30.0
		var at := Vector3(cos(angle), 0, sin(angle)) * _rng.randf_range(30.0, 34.0)
		if at.z > 24.0:
			continue  # not in front of the camera
		var tree := SoldierRig.load_model(kinds[i % 3], field)
		field.add_solid("tree", tree, _on_ground(at), _rng.randf() * TAU, Vector3(0.22, 1.6, 0.22))
		tree.scale = Vector3.ONE * _rng.randf_range(0.65, 0.95)


func _place_camera() -> void:
	if _variant == "closeup" and not fighters.is_empty():
		# as in the game itself: from above over one soldier
		var at := fighters[0].body.position
		_camera.fov = 42.0
		_camera.position = at + Vector3(0, 11.8, 7.8)
		_camera.look_at(at + Vector3(0, 0.6, -0.8))
		return
	_camera.fov = 50.0
	_camera.position = Vector3(sin(_t * 0.25) * 2.0, 21, 34)
	_camera.look_at(Vector3(0, 0, 0))


# --- the course of the test ---

func start() -> void:
	_intro.hide()
	_running.show()
	# frames as fast as they come, where the system allows it; otherwise a fast device looks like 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_next_battle()


func _next_battle() -> void:
	_index += 1
	if _index >= sizes.size() or not results.is_empty() and float(results[-1]["fps"]) < TOO_SLOW:
		_next_variant()
		return
	stage = "battle"
	_fill(sizes[_index])
	_begin()


func _next_variant() -> void:
	stage = "variant"
	var next := VARIANTS.find(_variant) + 1
	_change(_variant, false)
	if next >= VARIANTS.size():
		_variant = ""
		stage = "house"
	else:
		_variant = VARIANTS[next]
		_change(_variant, true)
	_begin()


func _change(what: String, on: bool) -> void:
	match what:
		"shadows":
			_sun.shadow_enabled = Game.shadows() != on
		"pixels":
			get_viewport().scaling_3d_scale = 0.7 if on else 1.0
		"hidden":
			for one in fighters:
				one.body.visible = not on


func _begin() -> void:
	_t = 0.0
	_boom = 0.0
	_clock = 0
	_settling = 0
	_measured = 0.0
	_frames.clear()
	_sums = {}


func _fill(count: int) -> void:
	while fighters.size() < count:
		var i := fighters.size()
		var one := Fighter.new()
		one.side = 1.0 if i % 2 == 0 else -1.0
		var kind := OURS[(i / 2) % OURS.size()]
		one.body = PlayerSoldier.new(field, kind if one.side > 0.0 else "enemy_" + kind)
		if one.side < 0.0:
			one.body.rig.take("enemy_rifle")
		field.add_child(one.body)
		one.body.position = _on_ground(_place(one.side))
		one.goal = one.body.position
		one.body.rotation.y = 0.0 if one.side > 0.0 else PI
		if i % 12 >= 10:
			one.body.tool = "shovel"
		one.left = _rng.randf_range(0.0, 2.0)
		fighters.append(one)
	while tanks.size() < mini(count / 20, 8):
		var ours := tanks.size() % 2 == 0
		var tank := Tank.new(field, "medium_tank" if ours else "enemy_medium_tank")
		var row := tanks.size() / 2
		tank.place(_on_ground(Vector3(-5.0 + row * 8.0 if ours else 6.0 - row * 8.0, 0, 15.0 if ours else -15.0)),
			0.0 if ours else PI)
		tanks.append(tank)


## Somewhere on the own half.
func _place(side: float) -> Vector3:
	return Vector3(_rng.randf_range(-24, 24), 0, side * _rng.randf_range(3.5, 21.0))


func _process(delta: float) -> void:
	if stage in ["intro", "done"]:
		return
	var now := Time.get_ticks_usec()
	var frame := (now - _clock) / 1000.0 if _clock > 0 else 0.0
	_clock = now
	_t += frame / 1000.0
	delta = minf(delta, 0.05)
	_fighters_ms = 0.0
	_tanks_ms = 0.0
	if _variant != "statues":
		_fight(delta)
	_place_camera()
	_settling += 1
	if _t > settle and _settling > SETTLE_FRAMES:
		_measured += frame / 1000.0
		_sample(frame)
	_show_progress()
	if _measured >= (measure_variant if stage == "variant" else measure):
		_store()


func _fight(delta: float) -> void:
	var from := Time.get_ticks_usec()
	for one in fighters:
		_think(one, delta)
	var between := Time.get_ticks_usec()
	for i in tanks.size():
		var side := 1.0 if i % 2 == 0 else -1.0
		var throttle := signf(sin(_t * 1.3 + i)) * 0.6
		var aim := Vector3(sin(i * 2.4 + floorf(_t / 3.0)) * 14.0, 0.2, -side * 5.0)
		tanks[i].step(delta, throttle, 0.0, aim, _variant != "quiet")
	_fighters_ms = (between - from) / 1000.0
	_tanks_ms = (Time.get_ticks_usec() - between) / 1000.0
	_boom -= delta
	if _boom <= 0.0 and _variant != "quiet":
		if stage == "house":
			_boom = 0.45
			var at := _collapsing.position + Vector3(_rng.randf_range(-4, 4), _rng.randf_range(0.6, 3.5), 3.0)
			field.explode(at, VoxelBuilding.HEAVY_SHELL, 1.2, {"kind": "wall", "node": _collapsing})
		else:
			_boom = clampf(60.0 / fighters.size(), 0.4, 3.0)
			field.explode(_on_ground(Vector3(_rng.randf_range(-22, 22), 0, _rng.randf_range(-3, 3))), VoxelBuilding.SHELL, 1.1)


## Walks to a place on his half, then stands there and shoots or digs for a while, and so on.
func _think(one: Fighter, delta: float) -> void:
	one.left -= delta
	var way := one.goal - one.body.position
	way.y = 0.0
	if one.walks and way.length() < 0.5:
		one.left = 0.0
	if one.left <= 0.0:
		one.walks = not one.walks
		one.left = _rng.randf_range(3.0, 6.0)
		one.goal = _place(one.side)
		var enemy := fighters[_rng.randi() % fighters.size()]
		one.aim = enemy.body.position
		if enemy.side == one.side:
			one.aim = _on_ground(Vector3(one.aim.x, 0, -one.aim.z))
		if one.body.tool == "shovel":
			one.aim = one.body.position + Vector3(0, 0, -one.side * 1.2)
	var shoots := not one.walks and _variant != "quiet"
	one.body.step(delta, way.normalized() if one.walks else Vector3.ZERO, one.aim, shoots)


# --- measuring ---

func _sample(frame: float) -> void:
	_frames.append(frame)
	var view := get_viewport().get_viewport_rid()
	var now := {
		"men": _fighters_ms, "tanks": _tanks_ms,
		"cpu": RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu(),
		"gpu": RenderingServer.viewport_get_measured_render_time_gpu(view),
		"calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"tris": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0,
	}
	for key: String in now:
		_sums[key] = float(_sums.get(key, 0.0)) + float(now[key])


## Megabytes; phones do not tell the engine, but the system keeps a file with it. 0 if nobody knows.
static func _memory(what: String, line: String) -> int:
	var bytes: int = OS.get_memory_info().get(what, -1)
	if bytes > 0:
		@warning_ignore("integer_division")
		return bytes / 1048576
	var file := FileAccess.open("/proc/meminfo", FileAccess.READ)
	while file and not file.eof_reached():
		var words := file.get_line().split(" ", false)
		if words.size() > 1 and words[0] == line + ":":
			@warning_ignore("integer_division")
			return int(words[1]) / 1024
	return 0


## Averages of the finished measurement. "low": frames per second during the slowest hundredth of the frames.
func _summary() -> Dictionary:
	var out := {"men_count": fighters.size(), "tank_count": tanks.size(), "frames": _frames.size()}
	var count := maxi(_frames.size(), 1)
	var sorted := _frames.duplicate()
	sorted.sort()
	var whole := 0.0
	for ms in sorted:
		whole += ms
	var slowest := maxi(1, count / 100)
	var slow := 0.0
	for i in mini(slowest, sorted.size()):
		slow += sorted[-1 - i]
	out["ms"] = whole / count
	out["fps"] = 1000.0 * count / maxf(whole, 0.001)
	out["low"] = 1000.0 * slowest / maxf(slow, 0.001)
	out["worst"] = sorted[-1] if not sorted.is_empty() else 0.0
	for key: String in ["men", "tanks", "cpu", "gpu", "calls", "tris"]:
		out[key] = float(_sums.get(key, 0.0)) / count
	out["memory"] = _memory("available", "MemAvailable")
	out["video"] = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	return out


func _store() -> void:
	match stage:
		"battle":
			results.append(_summary())
			_next_battle()
		"variant":
			variants[_variant] = _summary()
			_next_variant()
		"house":
			house = _summary()
			_finish()


func _show_progress() -> void:
	var words := ""
	match stage:
		"battle":
			words = tr("BENCH_STAGE") % [_index + 1, sizes.size(), fighters.size()]
		"variant":
			words = tr("BENCH_VARIANT") % [VARIANTS.find(_variant) + 1, VARIANTS.size()]
		"house":
			words = tr("BENCH_HOUSE")
	%Stage.text = words + "   |   " + tr("FRAMES") % Engine.get_frames_per_second()
	var parts := sizes.size() + VARIANTS.size() + 1
	var before := _index
	if stage == "variant":
		before = sizes.size() + VARIANTS.find(_variant)
	elif stage == "house":
		before = parts - 1
	%Progress.value = 100.0 * (before + clampf(_t / (settle + measure), 0.0, 1.0)) / parts


# --- the results ---

func _finish() -> void:
	_change(_variant, false)
	_variant = ""
	stage = "done"
	DisplayServer.window_set_vsync_mode(_vsync)
	_running.hide()
	_done.show()
	var smooth := largest(SMOOTH)
	var playable := largest(PLAYABLE)
	%Verdict.text = tr("BENCH_VERDICT") % [smooth, playable]
	%Device.text = "%s, %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name()]
	for key: String in ["BENCH_COL_MEN", "BENCH_COL_FPS", "BENCH_COL_LOW", "BENCH_COL_MARK"]:
		_cell(tr(key), Color("ffd15a"))
	for one in results:
		var fps: float = one["fps"]
		var mark := "BENCH_SMOOTH" if fps >= SMOOTH else ("BENCH_PLAYABLE" if fps >= PLAYABLE else "BENCH_SLOW")
		var color := Color("a9d26a") if fps >= SMOOTH else (Color("ffd15a") if fps >= PLAYABLE else Color("ff9a6a"))
		_cell(str(one["men_count"]))
		_cell(str(roundi(fps)))
		_cell(str(roundi(one["low"])))
		_cell(tr(mark), color)
	%Copy.grab_focus()


func _cell(words: String, color := Color("f7f0d6")) -> void:
	var label := Label.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = words
	label.add_theme_color_override("font_color", color)
	%Table.add_child(label)


## The largest battle before the first one with fewer frames than that; 0 if there is none.
func largest(fps: float) -> int:
	var out := 0
	for one in results:
		if float(one["fps"]) < fps:
			break
		out = one["men_count"]
	return out


func _copy() -> void:
	DisplayServer.clipboard_set(report())
	%Copy.text = "BENCH_COPIED"


## The report for the makers of the game: plain text, always in English, short enough for a chat.
func report() -> String:
	var view := Vector2i(get_viewport().get_visible_rect().size)
	var window := DisplayServer.window_get_size()
	var lines := PackedStringArray([
		"FUN OF WAR BATTLE TEST 1",
		"build %d, %s, quality %s, shadows %s" % [Updater.build, Game.version(), Game.quality(), Game.shadows()],
		"device: %s | %s %s | %s x%d | RAM %d MB" % [OS.get_model_name(), OS.get_name(), OS.get_version(),
			OS.get_processor_name(), OS.get_processor_count(), _memory("physical", "MemTotal")],
		"gpu: %s | %s %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method(),
			RenderingServer.get_video_adapter_api_version()],
		"screen: %dx%d (view %dx%d) %.0f Hz | interrupted: %s" % [window.x, window.y, view.x, view.y,
			DisplayServer.screen_get_refresh_rate(), _interrupted],
		"columns: men/tanks | fps, 1% low, worst ms | ms: frame, men, tanks, render cpu, gpu | calls, k tris | MB free ram, video",
	])
	for one in results:
		lines.append(_line("%d/%d" % [one["men_count"], one["tank_count"]], one))
	for key: String in variants:
		lines.append(_line(key, variants[key]))
	if not house.is_empty():
		lines.append(_line("house", house))
	return "\n".join(lines)


static func _line(name: String, one: Dictionary) -> String:
	return "%s | %.1f, %.1f, %.0f | %.2f, %.2f, %.2f, %.2f, %.2f | %.0f, %.0f | %.0f, %.0f" % [name, one["fps"], one["low"],
		one["worst"], one["ms"], one["men"], one["tanks"], one["cpu"], one["gpu"], one["calls"], one["tris"],
		one["memory"], one["video"]]
