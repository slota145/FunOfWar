class_name MapView
extends Control
## A piece of the paper map (tools/maps) with signs on it. North, where the enemy comes from, is always up.

const PAPER := Color("d9c79f")
const INK := Color("33261a")

var paper: Texture2D
## From the middle of the place to its edge, metres.
var reach := 80.0
var middle := Vector2.ZERO
## Points of the screen for one metre.
var zoom := 1.7
## {"kind": "line", "house", "icon", "man", "foe", "foe_tank", "flag" or "me", "at": Vector2 in metres, ...}; "edge": it waits
## at the edge when it is farther away.
var signs: Array[Dictionary] = []
var large := false


func _ready() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func on_paper(at: Vector2) -> Vector2:
	return (at - middle) * zoom + size * 0.5


func on_ground(point: Vector2) -> Vector2:
	return (point - size * 0.5) / zoom + middle


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER.darkened(0.45))
	if paper:
		var side := reach * 2.0 * zoom
		draw_texture_rect(paper, Rect2(on_paper(Vector2(-reach, -reach)), Vector2(side, side)), false)
	for one in signs:
		var at := on_paper(one["at"])
		if one.get("edge", false):
			at = at.clamp(Vector2(11, 11), size - Vector2(11, 11))
		elif one["kind"] != "line" and not Rect2(Vector2.ZERO, size).grow(60.0).has_point(at):
			continue
		_draw_sign(one, at)


func _draw_sign(one: Dictionary, at: Vector2) -> void:
	var k := 1.5 if large else 1.0
	match one["kind"]:
		"line":
			var to := on_paper(one["to"])
			var wide := maxf(float(one["wide"]) * zoom, 2.5 * k)
			if one["dashed"]:
				draw_dashed_line(at, to, one["color"], wide * 0.8, 3.0 * k, true, true)
			else:
				draw_line(at, to, Color(INK, (one["color"] as Color).a), wide + 1.5 * k, true)
				draw_line(at, to, one["color"], wide, true)
		"house":
			var half: Vector2 = (one["half"] as Vector2) * zoom
			var corners := PackedVector2Array()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				corners.append(at + (corner * half).rotated(-float(one["yaw"])))
			draw_colored_polygon(corners, Color(one["color"], 0.25 if one["ruin"] else 1.0))
			corners.append(corners[0])
			draw_polyline(corners, INK, 1.2 * k, true)
			if one["ruin"]:
				draw_line(corners[0], corners[2], INK, k, true)
				draw_line(corners[1], corners[3], INK, k, true)
		"icon":
			var side := (30.0 if large else 15.0) * float(one["size"])
			draw_circle(at, side * 0.62, Color(PAPER.lightened(0.35), 0.85), true, -1.0, true)
			draw_arc(at, side * 0.62, 0, TAU, 28, INK, 1.2 * k, true)
			UiKit.put(self, one["icon"], at, side)
			if large and one["name"] != "":
				_write(tr(one["name"]), at + Vector2(0, (side * 0.62 + 10.0) * (-1.0 if one["icon"] == "tent" else 1.0)))
		"man":
			draw_circle(at, 3.6 * k, INK, true, -1.0, true)
			draw_circle(at, 2.5 * k, one["color"], true, -1.0, true)
		"foe", "foe_tank":
			var side := (4.6 if one["kind"] == "foe" else 9.0) * k
			for grow: float in [1.4 * k, 0.0]:
				var s := side + grow
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s), at + Vector2(s, 0), at + Vector2(0, s), at + Vector2(-s, 0)]),
					INK if grow > 0.0 else one["color"] as Color)
			if one["kind"] == "foe_tank":
				UiKit.put(self, "tank", at, side * 1.25)
		"flag":
			draw_flag(self, at, 19.0 * k)
		"me":
			for grow: float in [2.2 * k, 0.0]:
				var s := 8.0 * k + grow
				var points := PackedVector2Array()
				for p: Vector2 in [Vector2(0, -1), Vector2(0.72, 0.8), Vector2(0, 0.42), Vector2(-0.72, 0.8)]:
					points.append(at + (p * s).rotated(one["yaw"]))
				draw_colored_polygon(points, INK if grow > 0.0 else UiKit.GOLD)


func _write(words: String, at: Vector2) -> void:
	var font := UiKit.font()
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var from := at + Vector2(-wide * 0.5, 5)
	draw_string_outline(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(PAPER.lightened(0.4), 0.9))
	draw_string(font, from, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)


## A pennant whose pole stands at this point.
static func draw_flag(on: CanvasItem, at: Vector2, high: float) -> void:
	var top := at - Vector2(0, high)
	on.draw_line(at, top, INK, high * 0.2, true)
	on.draw_line(at, top, UiKit.CREAM, high * 0.09, true)
	var cloth := PackedVector2Array([top, top + Vector2(high * 0.75, high * 0.27), top + Vector2(0, high * 0.54)])
	on.draw_colored_polygon(cloth, UiKit.RED)
	cloth.append(top)
	on.draw_polyline(cloth, INK, maxf(1.0, high * 0.06), true)
	on.draw_circle(at, high * 0.12, INK, true, -1.0, true)
