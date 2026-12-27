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
## Name, icon, place from the bottom right corner (a negative x: from the left, a negative y: from the top), radius,
## the mode in which it is there ("" = always), and the colour of the button.
const BUTTONS: Array[Array] = [
	["fire", "crosshair", Vector2(122, 122), 84.0, "play", "red"],
	["fire_left", "crosshair", Vector2(-290, 268), 50.0, "play", "red"],
	["tool", "shovel", Vector2(284, 200), 50.0, "play", "brown"],
	["grenade", "grenade", Vector2(262, 78), 44.0, "play", "olive"],
	["build", "hammer", Vector2(206, 292), 52.0, "play", "gold"],
	["use", "hand", Vector2(82, 296), 56.0, "play", "blue"],
	["cancel", "cancel", Vector2(96, 296), 52.0, "draw", "red"],
	["accept", "accept", Vector2(122, 122), 84.0, "draw", "green"],
	["undo", "undo", Vector2(284, 92), 50.0, "draw", "gold"],
	["turn", "turn", Vector2(284, 210), 50.0, "draw", "blue"],
	["menu", "pause", Vector2(62, -62), 38.0, "", "olive"],
	["view", "camera", Vector2(62, -146), 38.0, "play", "olive"],
]
## Icons of what one can do with one's hands.
const USE_ICONS := {"TOUCH_ENTER": "wheel", "TOUCH_LEAVE": "door", "TOUCH_LEAVE_GUN": "door", "TOUCH_MAN_GUN": "gun", "USE_BUILD": "hammer",
	"USE_ARM_SMG": "smg", "USE_ARM_LAUNCHER": "launcher", "USE_ARM_GRENADES": "grenade", "USE_TAKE_AMMO": "ammo",
	"USE_RUMMAGE": "scrap", "USE_SCOOP": "scrap", "USE_PUMP": "fuel", "USE_REFUEL": "fuel", "USE_STOW": "fuel"}

var touch := OS.has_feature("mobile")
## x to the right, y forward.
var move := Vector2.ZERO
var trigger := false
## The button for work is held down.
var using := false
## "play", "choose" (what to build) or "draw" (where).
var mode := "play"
## Panels over the field; they get fingers and clicks first.
var hud: BattleHud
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
## What the button for tools takes next, and the grenades of the player.
var tool_icon := "shovel"
var has_grenades := false
var grenades := 0
## Sights: the place on the screen, how ready the weapon is, and where the slow turret points now (or INF).
var sight := Vector2.INF
var ready_share := 1.0
var gun_sight := Vector2.INF
## The line of fire on the screen: from the muzzle to what would be hit (or INF).
var line_from := Vector2.INF
var line_to := Vector2.INF
## The flag that the player put on the map: where it is on the screen (INF: none), which way to go if it is not in view
## (else ZERO), and how far it is in metres.
var flag_at := Vector2.INF
var flag_way := Vector2.ZERO
var flag_far := 0.0
## Insets of the screen (notches): left, top, right, bottom.
var insets := Vector4.ZERO

var _stick_finger := -1
var _stick_from := Vector2.ZERO
var _stick_now := Vector2.ZERO
var _aim_finger := -1
## Finger -> name of the button it holds.
var _held := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
		var points := mode in ["choose", "map"] or hud != null and hud.wants_mouse()
		catch = Input.MOUSE_MODE_VISIBLE if points else Input.MOUSE_MODE_HIDDEN if from_above else Input.MOUSE_MODE_CAPTURED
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
		if click.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and _on_panel(click.pressed, click.position):
			_aim_finger = -1
		elif click.button_index == MOUSE_BUTTON_LEFT:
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
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				_look += (event as InputEventMouseMotion).screen_relative * LOOK_BY_MOUSE
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		_back_to_mouse()
		match (event as InputEventKey).physical_keycode:
			KEY_F, KEY_E:
				pressed.emit("use")
			KEY_C:
				pressed.emit("grenade")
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
			KEY_COMMA:
				pressed.emit("to_1")
			KEY_M:
				pressed.emit("map" if mode != "map" else "cancel")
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
			KEY_U:
				pressed.emit("unstick")
			KEY_T:
				pressed.emit("squads")


## Whether a panel took this press.
func _on_panel(down: bool, at: Vector2) -> bool:
	if hud == null:
		return false
	if not down:
		hud.hold("")
		return false
	var what := hud.hit(at)
	if what == "none":
		return false
	hud.pressed_at = at
	hud.hold(what)
	hud.press(what)
	return true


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
		if str(_held.get(tap.index, "")) == "panel":
			_on_panel(false, tap.position)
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
	if _on_panel(true, tap.position):
		_held[tap.index] = "panel"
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
	match button:
		"fire":
			return has_trigger
		"fire_left":
			return has_trigger and not (hud and hud.card >= 0)
		"use":
			return can_use
		"accept", "undo":
			return has_ghosts
		"turn":
			return can_turn
		"tool", "build":
			return has_tools
		"grenade":
			return has_grenades
	return true


func _stick_home() -> Vector2:
	var off := 116.0 if mode == "choose" else 152.0  # the build panel needs room
	return Vector2(insets.x + off, size.y - insets.w - off)


func _place(button: Array) -> Vector2:
	var from: Vector2 = button[2]
	return Vector2(size.x - insets.z - from.x if from.x > 0.0 else insets.x - from.x, size.y - insets.w - from.y if from.y > 0.0 else insets.y - from.y)


# --- drawing ---

func _draw() -> void:
	if touch:
		_draw_touch()
	if mode == "map":
		return
	_draw_flag()
	_draw_line_of_fire()
	if gun_sight != Vector2.INF:
		draw_arc(gun_sight, 9.0, 0, TAU, 20, Color(UiKit.CREAM, 0.9), 3.0, true)
	if sight == Vector2.INF:
		return
	var color := UiKit.CREAM if ready_share >= 1.0 else Color(UiKit.CREAM, 0.55)
	draw_arc(sight, 17.0, 0, TAU, 32, Color(0, 0, 0, 0.35), 6.0, true)
	draw_arc(sight, 17.0, -PI / 2, -PI / 2 + TAU * ready_share, 32, UiKit.GOLD if ready_share < 1.0 else color, 3.0, true)
	draw_circle(sight, 2.5, color, true, -1.0, true)


func _draw_line_of_fire() -> void:
	if line_from == Vector2.INF or line_to == Vector2.INF or line_from.distance_to(line_to) < 12.0:
		return
	var ends := PackedVector2Array([line_from, line_to])
	var color := UiKit.GOLD if ready_share >= 1.0 else UiKit.CREAM
	draw_polyline_colors(ends, PackedColorArray([Color(0, 0, 0, 0.05), Color(0, 0, 0, 0.35)]), 6.0, true)
	draw_polyline_colors(ends, PackedColorArray([Color(color, 0.25), Color(color, 0.9)]), 2.5, true)
	draw_circle(line_to, 5.0, Color(color, 0.95), true, -1.0, true)


## Shows the way to the flag from the map.
func _draw_flag() -> void:
	if flag_at == Vector2.INF:
		return
	if flag_way != Vector2.ZERO:
		var side := flag_way.orthogonal()
		for grow: float in [4.0, 0.0]:
			draw_colored_polygon(PackedVector2Array([flag_at + flag_way * (54.0 + grow * 1.8), flag_at + side * (10.0 + grow) + flag_way * (26.0 - grow * 0.6),
				flag_at - side * (10.0 + grow) + flag_way * (26.0 - grow * 0.6)]), UiKit.DARK if grow > 0.0 else UiKit.GOLD)
	MapView.draw_flag(self, flag_at + Vector2(-6, 13), 27.0)
	UiKit.write(self, tr("MAP_FAR") % roundi(flag_far), flag_at + Vector2(0, 28), 17)


func _draw_touch() -> void:
	if mode != "map":
		_draw_stick()
	for button in BUTTONS:
		if not _shown(button[0]):
			continue
		var at := _place(button)
		var radius: float = button[3]
		UiKit.round_button(self, at, radius, button[5], _icon_of(button), _held.values().has(button[0]), 0.96)
		if button[0] == "grenade":
			UiKit.write(self, str(grenades), at + Vector2(28, 28), 24)
		if button[0] == "use":
			_draw_words(tr(use_text), at - Vector2(0, radius + 17))


func _icon_of(button: Array) -> String:
	match button[0]:
		"fire", "fire_left":
			return "grab" if fire_text != "TOUCH_FIRE" else "shovel" if tool_text == "TOUCH_RIFLE" and has_tools else "crosshair"
		"tool":
			return tool_icon
		"use":
			return USE_ICONS.get(use_text, "hand")
	return button[1]


## A small plate with words that stays on the screen.
func _draw_words(words: String, at: Vector2) -> void:
	var wide := UiKit.font().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 24.0
	at.x = minf(at.x, size.x - insets.z - 10.0 - wide * 0.5)
	UiKit.plate(get_canvas_item(), Rect2(at - Vector2(wide * 0.5, 16), Vector2(wide, 32)), UiKit.DEEP, UiKit.CREAM.darkened(0.2), 8, false)
	UiKit.write(self, words, at, 18, 0.0, UiKit.CREAM, 0, 0)


func _draw_stick() -> void:
	var from := _stick_from if _stick_finger >= 0 else _stick_home()
	var now := (_stick_now - _stick_from).limit_length(STICK_SIZE) if _stick_finger >= 0 else Vector2.ZERO
	var wide := STICK_SIZE + (0.0 if mode == "choose" else 14.0)
	draw_circle(from, wide, Color(UiKit.DEEP, 0.45), true, -1.0, true)
	draw_arc(from, wide, 0, TAU, 64, Color(UiKit.DARK, 0.7), 7.0, true)
	draw_arc(from, wide, 0, TAU, 64, Color(UiKit.CREAM, 0.75), 3.5, true)
	for k in 4:
		var out := Vector2.RIGHT.rotated(k * PI / 2)
		var tip := from + out * (wide - 14.0)
		var side := out.orthogonal() * 11.0
		draw_colored_polygon(PackedVector2Array([tip, tip - out * 14.0 + side, tip - out * 14.0 - side]), Color(UiKit.CREAM, 0.7))
	draw_circle(from + now, 43.0, Color(UiKit.DARK, 0.8), true, -1.0, true)
	draw_circle(from + now, 40.0, Color(UiKit.OLIVE.lightened(0.12), 0.95), true, -1.0, true)
	draw_arc(from + now, 33.0, 0, TAU, 48, Color(UiKit.CREAM, 0.35), 2.5, true)
