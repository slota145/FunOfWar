class_name UiKit
extends RefCounted
## The look of the interface: painted plates with rivets, icons and letters with a dark line.
## Pictures: assets/ui (made by tools/ui/make_ui.py). References: docs/references/ui_*.jpg.

const DARK := Color("26261c")
const CREAM := Color("f6ecd0")
const GOLD := Color("ffc94d")
const OLIVE := Color("5c6245")
const DEEP := Color("3d4030")
const GREY := Color("5b5a50")
const RED := Color("d9482f")
const GREEN := Color("6fb23f")
## One colour for each squad; further ones start again.
const SQUADS: Array[Color] = [Color("c9432f"), Color("3f74bd"), Color("418f4c"), Color("c98f2b"), Color("7350b0"), Color("2a919f")]

static var _icons := {}
static var _flats := {}
static var _fonts := {}
static var _shade: GradientTexture2D


static func icon(named: String) -> Texture2D:
	if not _icons.has(named):
		_icons[named] = load("res://assets/ui/%s.png" % named)
	return _icons[named]


## Letters: 800 for titles and numbers, 600 for longer texts.
static func font(weight := 800) -> Font:
	if not _fonts.has(weight):
		_fonts[weight] = load("res://ui/fonts/baloo2_%d.ttf" % weight)
	return _fonts[weight]


static func squad_color(number: int) -> Color:
	return SQUADS[number % SQUADS.size()]


static func _flat(color: Color, corner: int, cut: bool) -> StyleBoxFlat:
	var key := [color, corner, cut]
	if not _flats.has(key):
		var one := StyleBoxFlat.new()
		one.bg_color = color
		one.set_corner_radius_all(corner)
		one.corner_detail = 1 if cut else 8
		_flats[key] = one
	return _flats[key]


## A painted plate: a dark line, a rim, the paint (lighter at the top) and rivets in the corners.
static func plate(item: RID, rect: Rect2, paint := OLIVE, rim := Color.TRANSPARENT, corner := 9, rivets := true, thick := 2.0) -> void:
	if rect.size.x < 4.0 or rect.size.y < 4.0:
		return
	if rim == Color.TRANSPARENT:
		rim = paint.lightened(0.22)
	_flat(Color(0, 0, 0, 0.28), corner, rivets).draw(item, Rect2(rect.position + Vector2(0, 3), rect.size))
	_flat(DARK, corner, rivets).draw(item, rect)
	_flat(rim, corner - 1, rivets).draw(item, rect.grow(-2))
	if thick > 2.5:
		_flat(DARK, corner - 2, rivets).draw(item, rect.grow(-1.5 - thick))
		thick += 1.0
	var face := rect.grow(-2.0 - thick)
	_flat(paint, corner - 3, rivets).draw(item, face)
	if _shade == null:
		var steps := Gradient.new()
		steps.colors = PackedColorArray([Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.0), Color(0, 0, 0, 0.17)])
		steps.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		_shade = GradientTexture2D.new()
		_shade.gradient = steps
		_shade.width = 4
		_shade.height = 64
		_shade.fill_to = Vector2(0, 1)
	RenderingServer.canvas_item_add_texture_rect(item, face.grow(-1.5), _shade.get_rid())
	if rivets and minf(rect.size.x, rect.size.y) > 34.0:
		var from := 7.0 + corner * 0.45
		for at: Vector2 in [Vector2(from, from), Vector2(rect.size.x - from, from), Vector2(from, rect.size.y - from), rect.size - Vector2(from, from)]:
			RenderingServer.canvas_item_add_texture_rect(item, Rect2(rect.position + at - Vector2(4.5, 4.5), Vector2(9, 9)),
				icon("rivet").get_rid(), false, paint.lightened(0.25))


## A place sunk into a plate, for bars and numbers.
static func hollow(item: RID, rect: Rect2, color := Color("2b2d21"), corner := 7) -> void:
	_flat(DARK, corner, false).draw(item, rect)
	_flat(color, corner - 1, false).draw(item, rect.grow(-1.5))


static func bar(item: RID, rect: Rect2, share: float, color: Color) -> void:
	hollow(item, rect, Color("23241b"), 8)
	var full := Rect2(rect.position, Vector2(rect.size.x * clampf(share, 0.0, 1.0), rect.size.y)).grow(-3)
	if full.size.x < 6.0:
		return
	_flat(color.darkened(0.18), 5, false).draw(item, full)
	_flat(color, 5, false).draw(item, Rect2(full.position, Vector2(full.size.x, full.size.y * 0.55)))


## An icon in the middle of a place, with its own proportions.
static func put(on: CanvasItem, named: String, middle: Vector2, side: float, color := Color.WHITE) -> void:
	var one := icon(named)
	var room := one.get_size() * (side / maxf(one.get_width(), one.get_height()))
	on.draw_texture_rect(one, Rect2(middle - room * 0.5, room), false, color)


## A face, cut off by the edges of its frame.
static func portrait(on: CanvasItem, look: String, rect: Rect2, color := Color.WHITE) -> void:
	var one := icon("face_" + look)
	var k := one.get_height() / rect.size.y
	var wide := minf(rect.size.x * k, one.get_width())
	var room := Vector2(wide / k, rect.size.y)
	# the head is in the middle of the picture, or left of a pack that sticks out
	var from := clampf(one.get_height() * 0.52 - wide * 0.5, 0.0, one.get_width() - wide)
	on.draw_texture_rect_region(one, Rect2(rect.position + Vector2((rect.size.x - room.x) * 0.5, 0), room),
		Rect2(from, 0, wide, one.get_height()), color)


## Letters around a point, as large as they fit; returns how wide they are. Side: -1 starts there, 0 middle, 1 ends there.
static func write(on: CanvasItem, text: String, at: Vector2, letters: int, room := 0.0, color := CREAM, side := 0, line := 5) -> float:
	var one := font()
	var wide := one.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	while room > 0.0 and wide > room and letters > 11:
		letters -= 1
		wide = one.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	var from := at + Vector2(-wide * 0.5 * (side + 1), letters * 0.32)
	if line > 0:
		on.draw_string_outline(one, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, line, DARK)
	on.draw_string(one, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, color)
	return wide


## A round button with an icon.
static func round_button(on: CanvasItem, at: Vector2, radius: float, paint: String, named: String, down := false, alpha := 1.0) -> void:
	on.draw_circle(at + Vector2(0, 4), radius, Color(0, 0, 0, 0.25 * alpha), true, -1.0, true)
	var side := Vector2(radius, radius)
	on.draw_texture_rect(icon("round_%s%s" % [paint, "_down" if down else ""]), Rect2(at - side, side * 2.0), false, Color(1, 1, 1, alpha))
	put(on, named, at + Vector2(0, 2 if down else 0), radius * (1.12 if radius < 70.0 else 1.05), Color(1, 1, 1, alpha))
