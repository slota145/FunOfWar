class_name BattleControls
extends Control
## Turns keyboard, mouse and touch into the same few wishes, and draws the touch buttons and the sights.
## Touch: a stick appears under the left thumb; elsewhere a finger aims at the ground (view from above)
## or looks around (other views); only the two fire buttons shoot. Fingers are followed here, because Godot's buttons only know the first one.

signal pressed(what: String)
## Drawing on the ground: "down", "move" or "up" at a place on the screen.
signal drawn(phase: String, place: Vector2)

const STICK_SIZE := 90.0
const LOOK_BY_MOUSE := 0.0028
const LOOK_BY_TOUCH := 0.006
const CREAM := Color("f7f0d6")
const GREEN := Color(0.30, 0.33, 0.20, 0.72)
const GOLD := Color("ffd15a")
## Name, text, place from the bottom right corner (a negative x: from the left, a negative y: from the top), radius,
## and the mode in which it is there ("" = always).
const BUTTONS: Array[Array] = [
	["fire", "TOUCH_FIRE", Vector2(105, 120), 74.0, "play"],
	["fire_left", "TOUCH_FIRE", Vector2(-115, 345), 62.0, "play"],
	["tool", "TOUCH_SHOVEL", Vector2(255, 78), 52.0, "play"],
	["use", "TOUCH_ENTER", Vector2(90, 270), 56.0, "play"],
	["build", "TOUCH_BUILD", Vector2(375, 72), 48.0, "play"],
	["order_0", "HELPER_ZENEK", Vector2(485, 72), 48.0, "play"],
	["order_1", "HELPER_MIETEK", Vector2(595, 72), 48.0, "play"],
	["sandbags", "PLAN_SANDBAGS", Vector2(105, 110), 66.0, "choose"],
	["wire", "PLAN_WIRE", Vector2(255, 110), 66.0, "choose"],
	["trench", "PLAN_TRENCH", Vector2(405, 110), 66.0, "choose"],
	["gun", "PLAN_GUN", Vector2(555, 110), 66.0, "choose"],
	["barracks", "PLAN_BARRACKS", Vector2(405, 260), 66.0, "choose"],
	["storehouse", "PLAN_STOREHOUSE", Vector2(555, 260), 66.0, "choose"],
	["workshop", "PLAN_WORKSHOP", Vector2(705, 260), 66.0, "choose"],
	["foreman_hut", "PLAN_FOREMAN_HUT", Vector2(855, 260), 66.0, "choose"],
	["to_0", "TOUCH_TO_ZENEK", Vector2(405, 400), 52.0, "choose"],
	["to_1", "TOUCH_TO_MIETEK", Vector2(530, 400), 52.0, "choose"],
	["work_truck", "PLAN_WORK_TRUCK", Vector2(660, 400), 54.0, "choose"],
	["bulldozer", "PLAN_BULLDOZER", Vector2(790, 400), 54.0, "choose"],
	["crane", "PLAN_CRANE", Vector2(920, 400), 54.0, "choose"],
	["remove", "TOUCH_REMOVE", Vector2(255, 260), 56.0, "choose"],
	["cancel", "TOUCH_BACK", Vector2(105, 270), 56.0, "choose draw"],
	["accept", "TOUCH_ACCEPT", Vector2(105, 120), 74.0, "draw"],
	["undo", "TOUCH_UNDO", Vector2(255, 78), 52.0, "draw"],
	["turn", "TOUCH_TURN", Vector2(375, 72), 52.0, "draw"],
	["view", "TOUCH_VIEW", Vector2(60, -60), 46.0, "play"],
	["menu", "TOUCH_MENU", Vector2(170, -60), 46.0, ""],
]

var touch := OS.has_feature("mobile")
## x to the right, y forward.
var move := Vector2.ZERO
var trigger := false
## The button for work is held down.
var using := false
## "play", "choose" (what to build) or "draw" (where).
var mode := "play"
var can_remove := false
## There is a gun that can be pushed somewhere else.
var has_gun := false
## People in the two squads, and buildings of which there are enough already.
var squads := [0, 0]
var closed: Array = []
## Machines that can be ordered.
var on_offer: Array = []
## Whether there is something to shoot (or to grab) with, and what the button says.
var has_trigger := true
var fire_text := "TOUCH_FIRE"
## There are ghosts to accept or take back, and one of them has a front.
var has_ghosts := false
var can_turn := false
## Radians to turn the view by since the last take_look().
var _look := Vector2.ZERO
## Where the player aims on the screen; without a finger there it is Vector2.INF.
var aim_at := Vector2.INF
## Set by the game: which view, what the buttons say, what can be entered.
var from_above := true
var can_use := false
var use_text := "TOUCH_ENTER"
var tool_text := "TOUCH_SHOVEL"
var has_tools := true
## Sights: the place on the screen, how ready the weapon is, and where the slow turret points now (or INF).
var sight := Vector2.INF
var ready_share := 1.0
var gun_sight := Vector2.INF
## The line of fire on the screen: from the muzzle to what would be hit (or INF).
var line_from := Vector2.INF
var line_to := Vector2.INF
## Insets of the screen (notches): left, top, right, bottom.
var insets := Vector4.ZERO

var _stick_finger := -1
var _stick_from := Vector2.ZERO
var _stick_now := Vector2.ZERO
var _aim_finger := -1
## Finger -> name of the button it holds.
var _held := {}
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	Input.emulate_touch_from_mouse = false


func _exit_tree() -> void:
	Input.emulate_touch_from_mouse = ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if touch:
		if not from_above and mode == "play" and not get_tree().paused and Game.gyro():
			_look += by_tilt(Input.get_gyroscope(), delta)
		var by := (_stick_now - _stick_from) / STICK_SIZE if _stick_finger >= 0 else Vector2.ZERO
		move = Vector2(by.x, -by.y).limit_length() if by.length() > 0.15 else Vector2.ZERO
		trigger = mode == "play" and (_held.values().has("fire") or _held.values().has("fire_left"))
		using = _held.values().has("use")
	else:
		move = Vector2(_key(KEY_D, KEY_RIGHT) - _key(KEY_A, KEY_LEFT), _key(KEY_W, KEY_UP) - _key(KEY_S, KEY_DOWN)).limit_length()
		trigger = mode == "play" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _aim_finger == 0
		using = mode == "play" and _key(KEY_F, KEY_E) > 0.0
		aim_at = get_viewport().get_mouse_position() if from_above else Vector2.INF
	var catch := Input.MOUSE_MODE_VISIBLE
	if not touch and not get_tree().paused:
		catch = Input.MOUSE_MODE_HIDDEN if from_above else Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode != catch:
		Input.mouse_mode = catch
	queue_redraw()


## How far to look when the phone turns this fast (radians a second around its right, upper and front side).
## The view turns exactly as much as the phone; a resting hand (or a worn sensor) does not move it.
static func by_tilt(turning: Vector3, delta: float) -> Vector2:
	var by := Vector2(turning.y, turning.x)
	return -by * smoothstep(0.01, 0.05, by.length()) * delta


static func _key(one: Key, other: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(one) or Input.is_physical_key_pressed(other) else 0.0


func take_look() -> Vector2:
	var out := _look
	_look = Vector2.ZERO
	return out


## Lets go of everything (a pause, a lost window).
func release() -> void:
	_stick_finger = -1
	_aim_finger = -1
	_held.clear()
	_look = Vector2.ZERO
	move = Vector2.ZERO
	trigger = false
	using = false
	aim_at = Vector2.INF


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if not touch:
			release()
			touch = true
		_on_touch(event)
	elif event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif event is InputEventMouseButton:
		_back_to_mouse()
		var click := event as InputEventMouseButton
		if click.button_index == MOUSE_BUTTON_LEFT:
			_aim_finger = 0 if click.pressed and mode == "play" else -1  # only clicks that no panel took
			if mode == "draw":
				drawn.emit("down" if click.pressed else "up", click.position)
		elif click.button_index == MOUSE_BUTTON_RIGHT and click.pressed and mode != "play":
			pressed.emit("cancel")
		elif click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			pressed.emit("closer" if click.button_index == MOUSE_BUTTON_WHEEL_UP else "farther")
	elif event is InputEventMouseMotion:
		if mode == "draw" and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			drawn.emit("move", (event as InputEventMouseMotion).position)
		if not touch and not from_above:
			_look += (event as InputEventMouseMotion).screen_relative * LOOK_BY_MOUSE
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		_back_to_mouse()
		match (event as InputEventKey).physical_keycode:
			KEY_F, KEY_E:
				pressed.emit("use")
			KEY_V:
				pressed.emit("view")
			KEY_Q:
				pressed.emit("tool")
			KEY_1:
				pressed.emit("rifle" if mode == "play" else "sandbags")
			KEY_2:
				pressed.emit("shovel" if mode == "play" else "wire")
			KEY_3:
				pressed.emit("trench")
			KEY_4:
				pressed.emit("gun")
			KEY_5:
				pressed.emit("barracks")
			KEY_6:
				pressed.emit("storehouse")
			KEY_7:
				pressed.emit("workshop")
			KEY_8:
				pressed.emit("foreman_hut")
			KEY_9:
				pressed.emit("work_truck")
			KEY_0:
				pressed.emit("bulldozer")
			KEY_MINUS:
				pressed.emit("crane")
			KEY_N:
				pressed.emit("to_0")
			KEY_M:
				pressed.emit("to_1")
			KEY_X:
				pressed.emit("remove")
			KEY_R:
				pressed.emit("turn")
			KEY_Z, KEY_BACKSPACE:
				pressed.emit("undo")
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				pressed.emit("accept")
			KEY_B:
				pressed.emit("build" if mode == "play" else "cancel")
			KEY_G:
				pressed.emit("ready")
			KEY_H:
				pressed.emit("order_0")
			KEY_J:
				pressed.emit("order_1")


func _back_to_mouse() -> void:
	if touch:
		release()
		touch = false


func _on_touch(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _stick_finger:
			_stick_now = drag.position
			# the stick follows a thumb that wanders off
			if _stick_now.distance_to(_stick_from) > STICK_SIZE * 1.3:
				_stick_from = _stick_now - (_stick_now - _stick_from).limit_length(STICK_SIZE * 1.3)
		elif drag.index == _aim_finger and from_above:
			aim_at = drag.position
			if mode == "draw":
				drawn.emit("move", drag.position)
		elif drag.index == _aim_finger or str(_held.get(drag.index, "")).begins_with("fire"):
			_look += drag.relative * LOOK_BY_TOUCH  # one can aim with the finger that shoots
		return
	var tap := event as InputEventScreenTouch
	if not tap.pressed:
		_held.erase(tap.index)
		if tap.index == _stick_finger:
			_stick_finger = -1
		if tap.index == _aim_finger:
			if mode == "draw":
				drawn.emit("up", tap.position)
			_aim_finger = -1
			aim_at = Vector2.INF
		return
	for button in BUTTONS:
		if _shown(button[0]) and tap.position.distance_to(_place(button)) < float(button[3]) * 1.12:
			_held[tap.index] = button[0]
			if not str(button[0]).begins_with("fire"):
				pressed.emit(button[0])
			return
	var for_stick := tap.position.x < size.x * 0.38 and tap.position.y > size.y * 0.30
	if mode == "draw":  # nearly the whole screen is for drawing
		for_stick = tap.position.distance_to(_stick_home()) < STICK_SIZE * 1.5
	if _stick_finger < 0 and for_stick:
		_stick_finger = tap.index
		_stick_from = tap.position
		_stick_now = tap.position
	elif _aim_finger < 0:
		_aim_finger = tap.index
		if from_above:
			aim_at = tap.position
		if mode == "draw":
			drawn.emit("down", tap.position)


func _shown(button: String) -> bool:
	for one in BUTTONS:
		if one[0] == button and one[4] != "" and not mode in (one[4] as String).split(" "):
			return false
	if button in closed:
		return false
	match button:
		"to_0":
			return int(squads[1]) > 0
		"to_1":
			return int(squads[0]) > 0
		"work_truck", "bulldozer", "crane":
			return button in on_offer
		"fire", "fire_left":
			return has_trigger
		"use":
			return can_use
		"remove":
			return can_remove
		"gun":
			return has_gun
		"accept", "undo":
			return has_ghosts
		"turn":
			return can_turn
		"tool", "build", "order_0", "order_1":
			return has_tools
	return true


func _stick_home() -> Vector2:
	return Vector2(insets.x + 150.0, size.y - insets.w - 150.0)


func _place(button: Array) -> Vector2:
	var from: Vector2 = button[2]
	return Vector2(size.x - insets.z - from.x if from.x > 0.0 else insets.x - from.x, size.y - insets.w - from.y if from.y > 0.0 else insets.y - from.y)


# --- drawing ---

func _draw() -> void:
	if touch:
		_draw_touch()
	_draw_line_of_fire()
	if gun_sight != Vector2.INF:
		draw_arc(gun_sight, 9.0, 0, TAU, 20, Color(CREAM, 0.9), 3.0, true)
	if sight == Vector2.INF:
		return
	var color := CREAM if ready_share >= 1.0 else Color(CREAM, 0.55)
	draw_arc(sight, 17.0, 0, TAU, 32, Color(0, 0, 0, 0.35), 6.0, true)
	draw_arc(sight, 17.0, -PI / 2, -PI / 2 + TAU * ready_share, 32, GOLD if ready_share < 1.0 else color, 3.0, true)
	draw_circle(sight, 2.5, color, true, -1.0, true)


func _draw_line_of_fire() -> void:
	if line_from == Vector2.INF or line_to == Vector2.INF or line_from.distance_to(line_to) < 12.0:
		return
	var ends := PackedVector2Array([line_from, line_to])
	var color := GOLD if ready_share >= 1.0 else CREAM
	draw_polyline_colors(ends, PackedColorArray([Color(0, 0, 0, 0.05), Color(0, 0, 0, 0.35)]), 6.0, true)
	draw_polyline_colors(ends, PackedColorArray([Color(color, 0.25), Color(color, 0.9)]), 2.5, true)
	draw_circle(line_to, 5.0, Color(color, 0.95), true, -1.0, true)


func _draw_touch() -> void:
	var from := _stick_from if _stick_finger >= 0 else _stick_home()
	var now := (_stick_now - _stick_from).limit_length(STICK_SIZE) if _stick_finger >= 0 else Vector2.ZERO
	draw_circle(from, STICK_SIZE, Color(GREEN, 0.40), true, -1.0, true)
	draw_arc(from, STICK_SIZE, 0, TAU, 48, Color(CREAM, 0.45), 3.0, true)
	draw_circle(from + now, 36.0, Color(CREAM, 0.65), true, -1.0, true)
	for button in BUTTONS:
		if not _shown(button[0]):
			continue
		var at := _place(button)
		var radius: float = button[3]
		var down: bool = _held.values().has(button[0])
		draw_circle(at, radius, Color(GOLD, 0.55) if down else GREEN, true, -1.0, true)
		draw_arc(at, radius, 0, TAU, 48, GOLD if button[0] == "use" else Color(CREAM, 0.7), 3.0, true)
		var words := tr(button[1])
		if button[0] == "use":
			words = tr(use_text)
		elif tool_text == "TOUCH_RIFLE" and has_tools and str(button[0]).begins_with("fire"):
			words = tr("TOUCH_DIG")
		elif str(button[0]).begins_with("fire"):
			words = tr(fire_text)
		elif button[0] == "tool":
			words = tr(tool_text)
		elif button[0] == "cancel" and has_ghosts:
			words = tr("TOUCH_CANCEL")
		var letters := 22
		while letters > 13 and _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > radius * 1.75:
			letters -= 1
		var wide := _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
		draw_string(_font, at + Vector2(-wide * 0.5, letters * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, CREAM)
