extends "res://tests/test_base.gd"
## Main menu: every button does its job, windows open and close, the update bar follows the Updater,
## and the diorama in the background runs a whole cycle.

var _menu: Control


func run() -> void:
	game.set_language("pl")
	change_scene_to_file(game.MAIN_MENU)
	await wait_frames(3)
	_menu = current_scene
	for button: String in ["%Play", "%Beach", "%Range", "%BattleTest"]:
		check(_menu.get_node(button).pressed.get_connections().size() > 0, "%s does something" % button)
	await _check_window("%Options")
	await _check_window("%Changelog")
	await _check_window("%Roadmap")
	await _check_options()
	_check_update_bar()
	_check_diorama()


func _check_window(button: String) -> void:
	_menu.get_node(button).pressed.emit()
	await wait_frames(2)
	var window: Control = _menu._overlay
	check(is_instance_valid(window) and not _menu.get_node("%SafeArea").visible, "%s opens a window" % button)
	window.go_back()
	await wait_frames(2)
	check(not is_instance_valid(window) and _menu.get_node("%SafeArea").visible, "%s: back returns to the menu" % button)


func _check_options() -> void:
	_menu.get_node("%Options").pressed.emit()
	await wait_frames(2)
	var options: Control = _menu._overlay
	options.get_node("%Language").item_selected.emit(1)
	options.get_node("%Quality").item_selected.emit(0)
	check(game.language() == "en" and game.quality() == "low", "language and quality changed")
	check(not _menu.get_node("Diorama")._sun.shadow_enabled, "low quality turns the shadows off at once")
	options.get_node("%Volume").value = 0.0
	check(AudioServer.is_bus_mute(0), "volume at zero mutes the game")
	options.get_node("%Volume").value = 0.5
	check(not AudioServer.is_bus_mute(0) and absf(AudioServer.get_bus_volume_db(0) + 6.0) < 0.1, "volume follows the slider")
	options.get_node("%Gyro").button_pressed = false
	check(not game.gyro(), "aiming by turning the phone can be switched off")
	game.save_settings()
	game.load_settings()
	check(is_equal_approx(game.volume(), 0.5), "volume survives a restart")
	check(game.language() == "en" and game.quality() == "low", "settings survive a restart")
	check(not game.gyro(), "also the one about turning")
	game.set_gyro(true)
	options.go_back()
	await wait_frames(2)
	check(_menu.get_node("%Version").text.begins_with("Version"), "menu follows the new language")
	check(not _menu.get_node("%Medal").visible, "no record before the first beaten wave")
	game.beat_waves(6)
	_menu._refresh_texts()
	check(_menu.get_node("%Medal").visible and _menu.get_node("%Record").text.contains("6"), "then the menu shows it")
	game.settings.set_value("progress", "waves", 0)
	_menu._refresh_texts()
	DirAccess.remove_absolute(game.settings_path)


func _check_update_bar() -> void:
	var bar: Control = _menu.get_node("%UpdateBar")
	var button: Button = _menu.get_node("%UpdateButton")
	check(not bar.visible, "no update bar in the editor")
	updater.enabled = true
	var expected := {"available": "UPDATE_DOWNLOAD", "ready": "UPDATE_RESTART", "need_full": "UPDATE_GET_FULL",
		"error": "UPDATE_RETRY"}
	for state: String in expected:
		updater._set_state(state)
		check(bar.visible and button.visible and button.text == expected[state], "update bar: %s" % state)
	updater._set_state("downloading")
	check(bar.visible and not button.visible, "update bar: no button while downloading")
	updater._set_state("up_to_date")
	check(not bar.visible, "update bar hidden when up to date")
	updater.enabled = false


func _check_diorama() -> void:
	var diorama: Node3D = _menu.get_node("Diorama")
	var shots := 10
	for i in roundi(diorama.CYCLE * shots / 0.05):
		diorama._process(0.05)
	check(diorama._effects.cases.size() == shots, "every shot leaves a case (%d)" % diorama._effects.cases.size())
	var first: Dictionary = diorama._effects.cases[0]
	check(first["speed"] == Vector3.ZERO and absf(first["node"].position.y) < 0.5, "cases land and lie still")
	diorama._house.flush()
	check(diorama._house.integrity() < 1.0, "shells break the house (%.2f left)" % diorama._house.integrity())
