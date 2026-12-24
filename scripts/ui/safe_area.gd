class_name SafeArea
extends MarginContainer
## Keeps the content away from phone notches and rounded corners (on mobile only), plus a fixed margin.

const MARGIN := 24

## Left, top, right and bottom of the screen that notches cover, in viewport units.
var insets := Vector4.ZERO


func _ready() -> void:
	get_viewport().size_changed.connect(_update)
	_update()


func _update() -> void:
	insets = Vector4.ZERO
	var screen := Vector2(DisplayServer.screen_get_size())
	if OS.has_feature("mobile") and screen.x > 0 and screen.y > 0:
		var safe := Rect2(DisplayServer.get_display_safe_area())
		var to_view := get_viewport_rect().size / screen
		insets = Vector4(safe.position.x * to_view.x, safe.position.y * to_view.y,
			(screen.x - safe.end.x) * to_view.x, (screen.y - safe.end.y) * to_view.y)
	add_theme_constant_override("margin_left", MARGIN + int(insets.x))
	add_theme_constant_override("margin_top", MARGIN + int(insets.y))
	add_theme_constant_override("margin_right", MARGIN + int(insets.z))
	add_theme_constant_override("margin_bottom", MARGIN + int(insets.w))
