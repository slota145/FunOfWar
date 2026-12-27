class_name BattleHud
extends Control
## What lies over the field besides the round buttons (BattleControls): the squads on the left with their cards,
## the state of the battle at the top, the piles on the right, and the build panel.
## The game fills the fields and calls refresh(); fingers and the mouse come in through hit() and press().
## Any number of squads fits: the strip shows six and turns pages, like the people on a card.

## For the game: "give:<squad or all>:<order>", "move:<helper>:<squad>", a kind to build, "remove", "cancel", "ready".
signal pressed(what: String)
## A place on the large map was touched: metres, and how near counts as the same place.
signal map_touched(at: Vector2, near: float)

const ORDER_ICONS := {"build": "hammer", "gather": "crate", "follow": "boot"}
const MOOD_ICONS := {"MOOD_IDLE": "sleep", "MOOD_SUPERVISE": "whistle", "MOOD_FOLLOW": "boot", "MOOD_BUILD": "hammer", "MOOD_DELIVER": "crate", "MOOD_STORE": "crate",
	"MOOD_TAKE": "crate", "MOOD_PICK": "crate", "MOOD_DROP": "crate", "MOOD_RUMMAGE": "scrap", "MOOD_PUMP": "fuel", "MOOD_REFUEL": "fuel", "MOOD_FOR_FUEL": "fuel", "MOOD_DRUMS": "fuel", "MOOD_FULL": "sleep", "MOOD_FIGHT": "rifle",
	"MOOD_DRIVE": "wheel", "MOOD_LOADED": "wheel", "MOOD_UNLOAD": "wheel", "MOOD_PUSH": "wheel", "MOOD_CRANE": "grab", "MOOD_TO_MACHINE": "wheel", "MOOD_LOAD": "scrap",
	"MOOD_HOSPITAL": "tent", "MOOD_SUPPLY": "ammo", "MOOD_ARM": "smg", "MOOD_DISARM": "smg",
	"MOOD_REPAIR": "hammer", "MOOD_GUN": "gun", "MOOD_TANK": "tank", "MOOD_TANK_FIGHT": "tank", "MOOD_TO_TANK": "tank"}
const GEAR := {"smg": "smg", "launcher": "launcher", "grenades": "grenade"}
const TABS: Array[Array] = [["wire", ["sandbags", "wire", "trench", "gun", "nest", "mortar"]],
	["shovel", ["pit_mg", "pit_mortar", "pit_gun", "pit_tank", "bunker", "gun_bunker"]],
	["foreman_hut", ["barracks", "storehouse", "workshop", "foreman_hut", "armoury", "factory"]],
	["truck", ["work_truck", "bulldozer", "crane"]], ["smg", ["make_ammo", "make_smg", "make_grenades", "make_launcher", "make_mg", "make_mortar"]],
	["tank", ["make_gun", "make_heavy_gun", "medium_tank", "heavy_tank"]]]
const KEYS := {"sandbags": "1", "wire": "2", "trench": "3", "gun": "4", "barracks": "5", "storehouse": "6", "workshop": "7",
	"foreman_hut": "8", "work_truck": "9", "bulldozer": "0", "crane": "-", "remove": "X"}
const BADGE := Vector2(110, 57)
const BADGES := 6
const PEOPLE := 12
## The small map: points along its side, and metres from its middle to its edge.
const SMALL := 118.0
const SMALL_SHOWS := 34.0
const LEGEND: Array[Array] = [["me", "MAP_YOU"], ["man", "MAP_OURS"], ["foe", "MAP_THEIRS"], ["flag", "MAP_FLAG"]]

## {"name", "face", "order", "count": with the foreman, "people": [{"name", "face", "mood", "number": in Yard's list of helpers}]};
## the first one of the people is the foreman himself.
var squads: Array[Dictionary] = []
var stock := {"scrap": 0, "fuel": 0}
var room := 20
## Kind -> key of the reason why it cannot be built now.
var closed := {}
## Nothing costs anything (a switch for testing).
var free := false
## What the player holds: {"icon", "count", "short"} or {}.
var hands := {}
## Free things on the rack: kind -> count, or {} without an armoury.
var rack := {}
## Order -> [how many are ready, how many are ordered].
var made := {}
var can_remove := false
## What the card for it says: a plan is given up, a bunker is taken down.
var remove_text := "TOUCH_REMOVE"
## {"wave" or "clock", "hq", "health": 0 to 1, "men", "tanks"} or {} where nobody attacks.
var battle := {}
var can_start := false
var news := ""
var mode := "play"
## Whether the keys are shown.
var keys := false
var insets := Vector4.ZERO
## The open card: the number of a squad, ALL, or -1.
var card := -1
const ALL := 1000
## The helper chosen on the card (his number), or -1.
var chosen := -1
var tab := 0
## The maps; without a paper there are none.
var small_map := MapView.new()
var large_map := MapView.new()
## Where the last press was.
var pressed_at := Vector2.ZERO
var _held := ""
var _page := 0
var _strip_page := 0
## What is on the screen: {"rect", "what": name when pressed ("" = only covers the field), "draw": Callable}.
var _parts: Array[Dictionary] = []
var _seen := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	large_map.large = true
	for map: MapView in [small_map, large_map]:
		map.hide()
		add_child(map)
	resized.connect(_lay_out)


## New signs for the map that is on the screen.
func show_signs(signs: Array[Dictionary], middle: Vector2) -> void:
	small_map.middle = middle
	for map: MapView in [small_map, large_map]:
		if map.visible:
			map.signs = signs
			map.queue_redraw()


## Draws again only if something changed.
func refresh() -> void:
	if card != ALL and card >= squads.size():
		card = -1
	var people: Array = []
	if card >= 0 and card != ALL:
		people = squads[card]["people"]
		if not people.any(func(p: Dictionary) -> bool: return p["number"] == chosen):
			chosen = -1
	var now := hash([squads.map(func(s: Dictionary) -> Array: return [s["name"], s["face"], s["order"], s["count"]]), people, stock, room, closed, free, hands, rack, made,
		can_remove, remove_text, battle, can_start, news, mode, keys, small_map.paper != null, insets, card, chosen, tab, _held, _page, _strip_page, size, TranslationServer.get_locale()])
	if now != _seen:
		_seen = now
		_lay_out()


## The name of what is there, "" on a panel, or "none" where the field is free.
func hit(at: Vector2) -> String:
	for i in range(_parts.size() - 1, -1, -1):
		if (_parts[i]["rect"] as Rect2).has_point(at):
			return _parts[i]["what"]
	return "none"


func shows(what: String) -> bool:
	return _parts.any(func(p: Dictionary) -> bool: return p["what"] == what)


## The middle of something, for tests and pictures.
func place_of(what: String) -> Vector2:
	for part in _parts:
		if part["what"] == what:
			return (part["rect"] as Rect2).get_center()
	return Vector2.INF


func hold(what: String) -> void:
	_held = what
	refresh()


## A card is open, so a mouse is needed.
func wants_mouse() -> bool:
	return card >= 0 or mode == "map"


func close_card() -> void:
	card = -1
	chosen = -1
	_page = 0
	refresh()


func press(what: String) -> void:
	var words := what.split(":")
	match words[0]:
		"":
			return
		_:
			Sounds.flat(self, "ui_click", -8.0)
	match words[0]:
		"squad":
			var number := ALL if words[1] == "all" else int(words[1])
			var same := card == number
			close_card()
			card = -1 if same else number
		"close":
			close_card()
		"man":
			chosen = -1 if chosen == int(words[1]) else int(words[1])
		"tab":
			tab = int(words[1])
		"page":
			_page += 1
		"strip":
			_strip_page += 1
		"map_paper":
			map_touched.emit(large_map.on_ground(pressed_at - large_map.position), 26.0 / large_map.zoom)
		_:
			pressed.emit(what)
	refresh()


# --- where everything is ---

func _add(what: String, rect: Rect2, paint: Callable) -> void:
	_parts.append({"what": what, "rect": rect, "draw": paint})


func _lay_out() -> void:
	_parts.clear()
	small_map.visible = small_map.paper != null and mode in ["play", "choose"]
	large_map.visible = large_map.paper != null and mode == "map"
	if large_map.visible:
		_add_large_map()
		queue_redraw()
		return
	if small_map.visible:
		_add_small_map()
	_add_piles()
	if not battle.is_empty():
		_add_battle()
	elif news != "":
		_add_news(24.0)
	if mode != "draw" and not squads.is_empty():
		_add_strip()
	if mode == "choose":
		_add_build_panel()
	if mode != "draw" and card >= 0:
		_add_card()
	queue_redraw()


func _draw() -> void:
	for part in _parts:
		(part["draw"] as Callable).call(part["rect"], _held != "" and part["what"] == _held)


## A page of a list: which entries, and whether there are more.
static func _slice(count: int, on_page: int, page: int) -> Array:
	if count <= on_page:
		return range(count)
	var each := on_page - 1
	var from := (page % ceili(count / float(each))) * each
	return range(from, mini(from + each, count))


func _add_strip() -> void:
	var numbers := _slice(squads.size(), BADGES, _strip_page)
	var more := numbers.size() < squads.size()
	var gap := 5.0
	var from := Vector2(insets.x + 22.0, insets.y + 22.0)
	var rows := numbers.size() + (1 if more else 0)
	_add("", Rect2(from, Vector2(BADGE.x + 20, rows * (BADGE.y + gap) + 66)), func(r: Rect2, _down: bool) -> void:
		UiKit.plate(get_canvas_item(), r, UiKit.DEEP, UiKit.CREAM.darkened(0.12), 14, false, 3.0))
	var at := from + Vector2(10, 10)
	for i: int in numbers:
		_add("squad:%d" % i, Rect2(at, BADGE), _draw_badge.bind(i))
		at.y += BADGE.y + gap
	if more:
		_add("strip", Rect2(at, BADGE), func(r: Rect2, down: bool) -> void:
			UiKit.plate(get_canvas_item(), r, UiKit.GREY if down else UiKit.OLIVE)
			UiKit.write(self, "...", r.get_center(), 30))
		at.y += BADGE.y + gap
	_add("squad:all", Rect2(at, Vector2(BADGE.x, 46)), func(r: Rect2, down: bool) -> void:
		var here := card == ALL
		UiKit.plate(get_canvas_item(), r, UiKit.OLIVE.lightened(0.12) if down or here else UiKit.OLIVE, UiKit.GOLD, 8, false, 3.0 if here else 2.0)
		UiKit.put(self, "people", r.position + Vector2(25, 22), 30)
		UiKit.write(self, tr("SQUAD_ALL"), r.position + Vector2(74, 23), 17, 62))


func _draw_badge(r: Rect2, down: bool, i: int) -> void:
	var squad := squads[i]
	var color := UiKit.squad_color(i)
	var here := card == i
	UiKit.plate(get_canvas_item(), r, color.darkened(0.15) if down else color, UiKit.GOLD if here else color.lightened(0.4), 8, false, 3.5 if here else 2.0)
	UiKit.portrait(self, squad["face"], Rect2(r.position + Vector2(5, 5), Vector2(50, r.size.y - 9)))
	UiKit.hollow(get_canvas_item(), Rect2(r.position + Vector2(56, 5), Vector2(49, 21)), color.darkened(0.45), 5)
	UiKit.put(self, "people", r.position + Vector2(69, 15.5), 18)
	UiKit.write(self, str(squad["count"]), r.position + Vector2(91, 15.5), 19, 22)
	UiKit.put(self, ORDER_ICONS[squad["order"]], r.position + Vector2(80, 40), 25)


func _add_card() -> void:
	var from := Vector2(insets.x + 160.0, insets.y + 22.0)
	var everybody := card == ALL
	var others := range(squads.size()).filter(func(i: int) -> bool: return i != card)
	var color := UiKit.OLIVE if everybody else UiKit.squad_color(card).darkened(0.22)
	var people: Array = [] if everybody else squads[card]["people"]
	var rows := 3 if people.size() == 1 else ceili(mini(people.size() - 1, PEOPLE) / 4.0)
	var gear := not rack.is_empty() and not everybody
	var under := 214.0 + rows * 55.0 + (58.0 if gear else 0.0)
	var high := 204.0 if everybody else under + (62.0 if others.size() > 0 else 6.0)
	var item := get_canvas_item()
	var panel := Rect2(from, Vector2(296, high))
	_add("", panel, func(r: Rect2, _down: bool) -> void:
		UiKit.plate(item, r, color, UiKit.CREAM, 16, false, 3.0)
		var tip := r.position + Vector2(3, 40 + 62 * clampi(card if not everybody else 0, 0, 5))
		if not everybody and squads.size() <= BADGES:
			draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -13), tip + Vector2(-15, 0), tip + Vector2(0, 13)]), UiKit.CREAM)
		if everybody:
			UiKit.put(self, "people", r.position + Vector2(52, 50), 62)
			UiKit.write(self, tr("SQUAD_ALL_TITLE"), r.position + Vector2(94, 38), 26, 150, UiKit.GOLD, -1)
		else:
			UiKit.portrait(self, squads[card]["face"], Rect2(r.position + Vector2(10, 8), Vector2(86, 80)))
			UiKit.write(self, tr(squads[card]["name"]), r.position + Vector2(104, 34), 28, 140, UiKit.GOLD, -1)
		var count := 0
		for i in squads.size():
			count += int(squads[i]["count"]) if everybody or i == card else 0
		UiKit.put(self, "people", r.position + Vector2(118, 67), 28)
		UiKit.write(self, str(count), r.position + Vector2(140, 68), 24, 0, UiKit.CREAM, -1))
	_add("close", Rect2(from + Vector2(264, -14), Vector2(46, 46)), func(r: Rect2, down: bool) -> void:
		UiKit.round_button(self, r.get_center(), 23, "olive", "cancel", down))
	var orders: Array = squads.map(func(s: Dictionary) -> String: return s["order"]) if everybody else [squads[card]["order"]]
	var x := 13.0
	for order: String in ORDER_ICONS:
		_add("give:%s:%s" % ["all" if everybody else str(card), order], Rect2(from + Vector2(x, 94), Vector2(86, 88 if everybody else 76)),
			func(r: Rect2, down: bool) -> void:
				var active := orders.all(func(o: String) -> bool: return o == order)
				UiKit.plate(item, r, UiKit.GOLD.darkened(0.12) if active else color.darkened(0.3) if down else color.lightened(0.08),
					UiKit.CREAM if active else color.lightened(0.3), 9, false, 3.0 if active else 2.0)
				UiKit.put(self, ORDER_ICONS[order], r.position + Vector2(43, 31), 42)
				UiKit.write(self, tr("ORDER_" + order.to_upper()), r.position + Vector2(43, r.size.y - 15), 17, 78))
		x += 92.0
	if everybody:
		return
	var told: Dictionary = people[0]
	for one: Dictionary in people:
		if one["number"] == chosen:
			told = one
	_add("", Rect2(from + Vector2(13, 176), Vector2(270, 32)), func(r: Rect2, _down: bool) -> void:
		UiKit.hollow(item, r, color.darkened(0.5), 6)
		UiKit.write(self, "%s: %s" % [tr(told["name"]), tr(told["mood"])], r.get_center(), 18, 256, UiKit.CREAM, 0, 0))
	var numbers := _slice(people.size() - 1, PEOPLE, _page)
	var spot := 0
	for i: int in numbers:
		var one: Dictionary = people[i + 1]
		_add("man:%d" % one["number"], _cell(from, spot), _draw_man.bind(one, color))
		spot += 1
	if numbers.size() < people.size() - 1:
		_add("page", _cell(from, spot), func(r: Rect2, down: bool) -> void:
			UiKit.plate(item, r, color.darkened(0.2) if down else color, UiKit.CREAM, 7, false)
			UiKit.write(self, "...", r.get_center(), 28))
	elif people.size() == 1:
		_add("", Rect2(from + Vector2(16, 216), Vector2(264, 150)), func(r: Rect2, _down: bool) -> void:
			var y := 40.0
			for line in tr("SQUAD_EMPTY").split("\n"):
				UiKit.write(self, line, r.position + Vector2(132, y), 19, 256)
				y += 27.0)
	if gear:
		_add_gear(from + Vector2(13, under - 57), told, color)
	if others.is_empty():
		return
	var ready := chosen >= 0
	_add("", Rect2(from + Vector2(10, under + 4), Vector2(276, 48)), func(r: Rect2, _down: bool) -> void:
		UiKit.hollow(item, r, color.darkened(0.45), 8)
		UiKit.put(self, "arrow", r.position + Vector2(24, 24), 28, Color(1, 1, 1, 1.0 if ready else 0.4))
		if not ready and people.size() > 1:
			UiKit.write(self, tr("SQUAD_MOVE"), r.position + Vector2(158, 24), 17, 220, UiKit.CREAM.darkened(0.15), 0, 0))
	if not ready:
		return
	var step := minf(52.0, 226.0 / others.size())
	for k in others.size():
		var number: int = others[k]
		_add("move:%d:%d" % [chosen, number], Rect2(from + Vector2(50 + k * step, under + 7), Vector2(step - 4, 42)), func(r: Rect2, down: bool) -> void:
			var paint := UiKit.squad_color(number)
			UiKit.plate(item, r, paint.darkened(0.2) if down else paint, paint.lightened(0.4), 7, false)
			UiKit.portrait(self, squads[number]["face"], r.grow(-4)))


## Guns for the one who is chosen (or the foreman): gold is what he has, the number is what lies on the rack.
func _add_gear(from: Vector2, told: Dictionary, color: Color) -> void:
	var x := 0.0
	for kind: String in GEAR:
		var state: String = told["gear"].get(kind, "")
		var some := int(rack[kind]) > 0 or state != ""
		_add("kit:%d:%s" % [told["number"], kind] if some else "", Rect2(from + Vector2(x, 0), Vector2(86, 51)), func(r: Rect2, down: bool) -> void:
			var has := state == "has"
			var paint := UiKit.GOLD.darkened(0.12) if has else color.darkened(0.3) if down or not some else color.lightened(0.08)
			UiKit.plate(get_canvas_item(), r, paint, UiKit.CREAM if state != "" else color.lightened(0.3), 8, false, 3.0 if state != "" else 2.0)
			UiKit.put(self, GEAR[kind], r.position + Vector2(33 if kind != "grenades" else 28, 25), 52 if kind != "grenades" else 40,
				Color.WHITE if some else Color(1, 1, 1, 0.4))
			if state in ["comes", "goes"]:
				UiKit.put(self, "boot", r.position + Vector2(70, 26), 24)
			elif state == "":
				UiKit.write(self, str(rack[kind]), r.position + Vector2(71, 27), 20, 26, UiKit.CREAM if some else UiKit.CREAM.darkened(0.4)))
		x += 92.0


static func _cell(from: Vector2, spot: int) -> Rect2:
	@warning_ignore("integer_division")
	return Rect2(from + Vector2(13 + (spot % 4) * 68.5, 214 + spot / 4 * 55), Vector2(64, 51))


func _draw_man(r: Rect2, down: bool, one: Dictionary, color: Color) -> void:
	var here: bool = one["number"] == chosen
	UiKit.plate(get_canvas_item(), r, color.lightened(0.18) if down or here else color.darkened(0.12), UiKit.GOLD if here else color.lightened(0.35), 7, false,
		3.0 if here else 2.0)
	UiKit.portrait(self, one["face"], Rect2(r.position + Vector2(4, 4), Vector2(42, r.size.y - 7)))
	UiKit.put(self, mood_icon(one["mood"]), r.position + Vector2(r.size.x - 15, r.size.y - 16), 25)


static func mood_icon(mood: String) -> String:
	return MOOD_ICONS.get(mood, "helmet")


func _add_piles() -> void:
	var y := insets.y + 24.0
	for kind: String in ["scrap", "fuel"]:
		_add("", Rect2(size.x - insets.z - 234, y, 118, 36), func(r: Rect2, _down: bool) -> void:
			var have: int = stock[kind]
			UiKit.plate(get_canvas_item(), r, UiKit.DEEP, UiKit.CREAM.darkened(0.12), 9, false)
			UiKit.put(self, kind, r.position + Vector2(16, 17), 42)
			UiKit.write(self, "%d/%d" % [have, room], r.position + Vector2(75, 18), 20, 76, UiKit.GOLD if have >= room else UiKit.CREAM))
		y += 44.0
	if hands.is_empty() or mode != "play":
		return
	_add("", Rect2(size.x - insets.z - 234, y, 118, 36), func(r: Rect2, _down: bool) -> void:
		UiKit.plate(get_canvas_item(), r, UiKit.DEEP, UiKit.CREAM.darkened(0.12), 9, false)
		UiKit.put(self, hands["icon"], r.position + Vector2(27, 17), 46)
		UiKit.write(self, str(hands["count"]), r.position + Vector2(83, 18), 20, 60, Color("ff7a5c") if hands["short"] else UiKit.CREAM))


## Under the piles, whether or not a third one is there.
func _add_small_map() -> void:
	var frame := Rect2(size.x - insets.z - 234, insets.y + 157, SMALL, SMALL)
	small_map.position = frame.position + Vector2(5, 5)
	small_map.size = frame.size - Vector2(10, 10)
	small_map.zoom = small_map.size.x * 0.5 / SMALL_SHOWS
	small_map.queue_redraw()
	_add("map", frame, func(r: Rect2, down: bool) -> void:
		UiKit.plate(get_canvas_item(), r, UiKit.GOLD if down else UiKit.DEEP, UiKit.CREAM.darkened(0.12), 9, false)
		if keys:
			UiKit.write(self, "M", r.position + Vector2(-13, 14), 20, 0, UiKit.GOLD))


func _add_large_map() -> void:
	var side := minf(size.y - insets.y - insets.w - 24.0, size.x - insets.x - insets.z - 240.0)
	var frame := Rect2((size.x - side) * 0.5, insets.y + (size.y - insets.y - insets.w - side) * 0.5, side, side)
	large_map.position = frame.position + Vector2(12, 12)
	large_map.size = frame.size - Vector2(24, 24)
	large_map.middle = Vector2.ZERO
	large_map.zoom = large_map.size.x * 0.5 / large_map.reach
	large_map.queue_redraw()
	_add("cancel", Rect2(Vector2.ZERO, size), func(r: Rect2, _down: bool) -> void:
		draw_rect(r, Color(0.08, 0.08, 0.05, 0.55)))
	_add("map_paper", frame, func(r: Rect2, _down: bool) -> void:
		UiKit.plate(get_canvas_item(), r, UiKit.OLIVE, Color.TRANSPARENT, 12, true, 3.0))
	var room := frame.position.x - insets.x - 28.0
	if room >= 190.0:
		var wide := minf(room, 270.0)
		_add("", Rect2(frame.position.x - 14 - wide, frame.position.y, wide, 252), _draw_legend)
	_add("cancel", Rect2(frame.end.x - 26, frame.position.y - 8, 56, 56), func(r: Rect2, down: bool) -> void:
		UiKit.round_button(self, r.get_center(), 28, "gold", "cancel", down))


func _draw_legend(r: Rect2, _down: bool) -> void:
	UiKit.plate(get_canvas_item(), r, UiKit.DEEP, UiKit.CREAM.darkened(0.12), 10, true)
	UiKit.write(self, tr("MAP_TITLE"), r.position + Vector2(r.size.x * 0.5, 24), 22, r.size.x - 50, UiKit.GOLD)
	for i in LEGEND.size():
		var at := r.position + Vector2(30, 60 + i * 33)
		match LEGEND[i][0]:
			"me":
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -11), at + Vector2(8, 9), at + Vector2(0, 5), at + Vector2(-8, 9)]), UiKit.GOLD)
			"man":
				draw_circle(at - Vector2(7, 0), 6.0, Lookout.OURS, true, -1.0, true)
				draw_circle(at + Vector2(8, 0), 6.0, UiKit.squad_color(1).lightened(0.5), true, -1.0, true)
			"foe":
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -9), at + Vector2(9, 0), at + Vector2(0, 9), at + Vector2(-9, 0)]), Lookout.THEIRS)
			"flag":
				MapView.draw_flag(self, at + Vector2(-5, 11), 22.0)
		UiKit.write(self, tr(LEGEND[i][1]), at + Vector2(24, 0), 17, r.size.x - 64, UiKit.CREAM, -1, 0)
	var lines := _wrapped(tr("MAP_HOW"), 14, r.size.x - 30.0)
	for i in lines.size():
		UiKit.write(self, lines[i], r.position + Vector2(15, 192 + i * 18), 14, r.size.x - 26, UiKit.CREAM.darkened(0.12), -1, 0)


## The middle of what lies at the top: a card pushes it aside on a narrow screen.
func _middle() -> float:
	return maxf(size.x * 0.5, insets.x + 666.0) if card >= 0 else size.x * 0.5


func _add_news(y: float) -> void:
	var lines := _wrapped(news, 18, 380.0)
	var high := 10.0 + lines.size() * 22.0
	var wide := 120.0
	for line in lines:
		wide = maxf(wide, UiKit.font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 28.0)
	_add("", Rect2(_middle() - wide * 0.5, y, wide, high), func(r: Rect2, _down: bool) -> void:
		UiKit.plate(get_canvas_item(), r, Color("34372a"), UiKit.CREAM.darkened(0.25), 9, false)
		for i in lines.size():
			UiKit.write(self, lines[i], r.position + Vector2(wide * 0.5, 16 + i * 22), 18, wide - 16.0, UiKit.CREAM, 0, 0))


static func _wrapped(text: String, letters: int, wide: float) -> PackedStringArray:
	var out := PackedStringArray()
	for paragraph in text.split("\n"):
		var line := ""
		for word in paragraph.split(" "):
			var longer := word if line == "" else line + " " + word
			if line != "" and UiKit.font().get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > wide:
				out.append(line)
				longer = word
			line = longer
		out.append(line)
	return out


func _add_battle() -> void:
	var item := get_canvas_item()
	var middle := _middle()
	var panel := Rect2(middle - 145, insets.y + 20, 290, 60)
	_add("", panel, func(r: Rect2, _down: bool) -> void:
		UiKit.plate(item, r, UiKit.DEEP, UiKit.CREAM.darkened(0.12), 10, false)
		UiKit.put(self, "tent", r.position + Vector2(20, 21), 25)
		UiKit.bar(item, Rect2(r.position + Vector2(36, 13), Vector2(176, 16)), battle["hq"], UiKit.RED if battle["hq"] < 0.35 else Color("e8a033"))
		UiKit.put(self, "helmet", r.position + Vector2(20, 43), 23)
		UiKit.bar(item, Rect2(r.position + Vector2(36, 35), Vector2(176, 16)), battle["health"], UiKit.RED if battle["health"] < 0.35 else UiKit.GREEN)
		var alone := int(battle["tanks"]) == 0
		UiKit.hollow(item, Rect2(r.position + Vector2(219, 8), Vector2(63, 45)), Color("4c2f28"), 6)
		UiKit.put(self, "rifle", r.position + Vector2(233, 30 if alone else 20), 19)
		UiKit.write(self, str(battle["men"]), r.position + Vector2(261, 30 if alone else 20), 19, 36)
		if not alone:
			UiKit.put(self, "tank", r.position + Vector2(233, 41), 20)
			UiKit.write(self, str(battle["tanks"]), r.position + Vector2(261, 41), 19, 36)
		var top := r.position + Vector2(145, 1)
		for side: float in [-1.0, 1.0]:
			for k in 3:
				var feather := PackedVector2Array([Vector2(13 * side, -9 + k * 5), Vector2((43 - k * 8) * side, -9 + k * 5),
					Vector2((40 - k * 8) * side, -5 + k * 5), Vector2(13 * side, -5 + k * 5)])
				var moved := PackedVector2Array()
				for p in feather:
					moved.append(p + top)
				draw_colored_polygon(moved, UiKit.CREAM.darkened(0.05 + 0.1 * k))
				moved.append(moved[0])
				draw_polyline(moved, UiKit.DARK, 1.5, true)
		if battle.has("clock"):  # how long we hold
			var plate := Rect2(top - Vector2(43, 14), Vector2(86, 29))
			UiKit.plate(item, plate, Color("5d6348"), UiKit.CREAM.darkened(0.12), 8, false)
			UiKit.put(self, "stopwatch", plate.position + Vector2(15, 14), 21)
			UiKit.write(self, str(battle["clock"]), plate.position + Vector2(53, 14), 20, 60)
			return
		UiKit.put(self, "shield", top + Vector2(0, 1), 38)
		UiKit.put(self, "shield", top + Vector2(0, 1), 31, Color("5d6348"))
		UiKit.write(self, str(battle["wave"]), top, 21, 27))
	if can_start and mode == "play":
		_add_ready()
	if news != "":
		_add_news(panel.end.y + 7.0)


## The whistle that starts a wave: in the corner with the pause, away from the thumbs and from the view.
func _add_ready() -> void:
	var at := Vector2(size.x - insets.z - 62, insets.y + 230)
	_add("ready", Rect2(at.x - 40, at.y - 40, 80, 94), func(_r: Rect2, down: bool) -> void:
		UiKit.round_button(self, at, 38, "gold", "whistle", down)
		UiKit.write(self, tr("READY_SHORT"), at + Vector2(0, 49), 16, 92))


func _add_build_panel() -> void:
	var left := insets.x + 212.0
	var wide := minf(size.x - insets.z - 24.0 - left, 1000.0)
	left += maxf(0.0, (size.x - insets.z - 24.0 - left - wide) * 0.5)
	var top := size.y - insets.w - 16.0 - 232.0
	var item := get_canvas_item()
	for i in TABS.size():
		var here := i == tab
		_add("tab:%d" % i, Rect2(left + 26 + i * 122, top - (56 if here else 48), 114, 66), func(r: Rect2, down: bool) -> void:
			UiKit.plate(item, r, UiKit.OLIVE.lightened(0.10) if here else UiKit.DEEP.lightened(0.08) if down else UiKit.DEEP,
				UiKit.GOLD if here else UiKit.OLIVE, 9, false, 3.0 if here else 2.0)
			UiKit.put(self, TABS[i][0], r.position + Vector2(57, 28 if here else 25), 46, Color.WHITE if here else Color(1, 1, 1, 0.75)))
	_add("", Rect2(left, top, wide, 232), func(r: Rect2, _down: bool) -> void:
		UiKit.plate(item, r, UiKit.OLIVE, Color.TRANSPARENT, 14, true, 3.0)
		UiKit.hollow(item, r.grow(-13), Color("33362a"), 8))
	var kinds: Array = (TABS[tab][1] as Array).duplicate()
	if can_remove:
		kinds.append("remove")
	var step := (wide - 38.0) / maxf(4.0, kinds.size())
	for i in kinds.size():
		var kind: String = kinds[i]
		_add(kind if not closed.has(kind) else "", Rect2(left + 22 + i * step, top + 21, step - 6, 190), _draw_kind.bind(kind))
	_add("cancel", Rect2(left + wide - 36, top - 30, 56, 56), func(r: Rect2, down: bool) -> void:
		UiKit.round_button(self, r.get_center(), 28, "gold", "cancel", down))


func _draw_kind(r: Rect2, down: bool, kind: String) -> void:
	var reason: String = closed.get(kind, "")
	var paint := Color("47473f") if reason != "" else UiKit.GOLD.darkened(0.2) if down else UiKit.OLIVE
	var faint := Color(0.55, 0.55, 0.55) if reason != "" else Color.WHITE
	UiKit.plate(get_canvas_item(), r, paint, UiKit.GOLD if down else Color.TRANSPARENT, 9, true)
	var middle := r.position.x + r.size.x * 0.5
	var one := "remove" if kind == "remove" else "trench" if kind == "trench" else "card_" + kind
	var picture := UiKit.icon(one)
	var k := minf(minf(r.size.x - 34.0, 150.0) / picture.get_width(), 98.0 / picture.get_height())
	UiKit.put(self, one, Vector2(middle, r.position.y + 93), k * maxf(picture.get_width(), picture.get_height()), faint)
	UiKit.write(self, tr(remove_text if kind == "remove" else "PLAN_" + kind.to_upper()), Vector2(middle, r.position.y + 24), 22, r.size.x - 40,
		UiKit.CREAM * faint)
	var low := Rect2(r.position + Vector2(8, r.size.y - 43), Vector2(r.size.x - 16, 35))
	if kind != "remove":
		UiKit.hollow(get_canvas_item(), low, Color("2b2d22"), 6)
	var data: Dictionary = Yard.PLANS.get(kind, {})
	if reason != "":
		UiKit.write(self, tr(reason), low.get_center(), 16, low.size.x - 10, Color("ff9d85"), 0, 0)
	elif int(data.get("need", 0)) > 0:
		# the cost of what is drawn as a line is the cost of one piece of it
		var item: String = data["item"]
		var need: int = data["need"]
		var line: bool = data["solid"] != ""
		var words := tr("COST_LINE") % need if line else str(need)
		UiKit.put(self, item, low.position + Vector2(low.size.x * 0.5 - (54 if line else 24), 17), 32)
		UiKit.write(self, words, low.get_center() + Vector2(20, 1), 22, low.size.x - 70, UiKit.CREAM if free or int(stock[item]) >= need else Color("ff7a5c"))
	elif Yard.is_dug(kind):
		UiKit.put(self, "shovel", low.get_center(), 30)
	elif kind == "gun":
		UiKit.put(self, "people", low.get_center(), 28)
	if made.has(kind):
		var count: Array = made[kind]
		UiKit.write(self, str(count[0]) + ("  +%d" % count[1] if count[1] > 0 else ""), Vector2(middle, r.position.y + 136), 20, r.size.x - 20,
			UiKit.GOLD if count[1] > 0 else UiKit.CREAM)
	if keys and KEYS.has(kind):
		UiKit.write(self, KEYS.get(kind, ""), r.position + Vector2(r.size.x - 24, 46), 18, 0, UiKit.GOLD)
