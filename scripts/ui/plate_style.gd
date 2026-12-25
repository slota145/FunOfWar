class_name PlateStyle
extends StyleBox
## A painted plate (UiKit.plate) for buttons and panels of the theme.

const Kit := preload("res://scripts/ui/ui_kit.gd")  # the theme may be loaded before the engine knows class names

@export var paint := Color("5c6245")
@export var rim := Color.TRANSPARENT
@export var corner := 9
@export var rivets := true
@export var thick := 2.0


func _draw(item: RID, rect: Rect2) -> void:
	Kit.plate(item, rect, paint, rim, corner, rivets, thick)
