class_name Screen
extends Control
## Base of every menu screen: the Android back button and Escape call go_back().


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()


## Overridden by screens: close an open panel or return to the previous screen.
func go_back() -> void:
	pass
