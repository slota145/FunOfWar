extends Screen
## Main menu over a living 3D diorama (MenuDiorama). Options, "What's new" and "Roadmap" open on top of it.
## The update bar appears only in an exported game (Updater.enabled): the menu checks for a new build
## by itself, and the button downloads the game pack (a few MB instead of the whole app).

@onready var _content: Control = %SafeArea
@onready var _version: Label = %Version
@onready var _update_bar: Control = %UpdateBar
@onready var _update_note: Label = %UpdateNote
@onready var _update_button: Button = %UpdateButton

var _overlay: Screen


func _ready() -> void:
	%Play.pressed.connect(_go.bind(%Play, Game.BRIDGE))
	%Beach.pressed.connect(_go.bind(%Beach, Game.BEACH))
	%Range.pressed.connect(_go.bind(%Range, Game.RANGE))
	%BattleTest.pressed.connect(_go.bind(%BattleTest, Game.BATTLE_TEST))
	%Options.pressed.connect(_open_options)
	%Changelog.pressed.connect(_open_info.bind(false))
	%Roadmap.pressed.connect(_open_info.bind(true))
	%Quit.pressed.connect(get_tree().quit)
	_update_button.pressed.connect(_on_update_pressed)
	Updater.state_changed.connect(_on_update_state)
	_refresh_texts()
	if Updater.enabled and Updater.state == "idle":
		Updater.check()
	%Play.grab_focus.call_deferred()


func _process(_delta: float) -> void:
	if Updater.state == "downloading":
		_update_note.text = tr("UPDATE_DOWNLOADING") % roundi(Updater.progress() * 100.0)


## Escape / Android back: closes what is open. In the bare menu only the phone button quits.
func go_back() -> void:
	if is_instance_valid(_overlay) and not _overlay.is_queued_for_deletion():
		return  # the overlay gets the same event and closes itself
	if OS.has_feature("mobile"):
		get_tree().quit()


func _go(button: Button, scene: String) -> void:
	button.text = "LOADING"
	button.disabled = true
	await get_tree().process_frame
	await get_tree().process_frame  # so that the note is on the screen before the long part
	get_tree().change_scene_to_file(scene)


func _open_options() -> void:
	var options: OptionsScreen = load(Game.OPTIONS).instantiate()
	options.closed.connect(_on_overlay_closed.bind(%Options))
	_open(options)


func _open_info(roadmap: bool) -> void:
	var info: InfoScreen = load(Game.INFO).instantiate()
	info.roadmap = roadmap
	info.closed.connect(_on_overlay_closed.bind(%Roadmap if roadmap else %Changelog))
	_open(info)


func _open(screen: Screen) -> void:
	_overlay = screen
	_content.hide()
	add_child(screen)


func _on_overlay_closed(button: Button) -> void:
	_content.show()
	_refresh_texts()  # the language may have changed
	button.grab_focus()


func _refresh_texts() -> void:
	_version.text = Game.version_label()
	var waves := Game.best_waves()
	var beach := BeachBattle.clock_text(Game.best_beach())
	%Medal.visible = waves > 0 or Game.best_beach() > 0
	%Record.text = tr("MENU_RECORD") % waves if Game.best_beach() == 0 else tr("MENU_BEACH_RECORD") % beach if waves == 0 else tr("MENU_RECORDS") % [waves, beach]
	_on_update_state(Updater.state)


func _on_update_pressed() -> void:
	match Updater.state:
		"available":
			Updater.download()
		"ready":
			Updater.quit_for_update()
		"need_full":
			OS.shell_open(Updater.full_download_url())
		"error":
			Updater.check()


func _on_update_state(state: String) -> void:
	_update_bar.visible = Updater.enabled and state not in ["idle", "up_to_date"]
	_update_button.visible = state not in ["checking", "downloading"]
	match state:
		"checking":
			_update_note.text = tr("UPDATE_CHECKING")
		"available":
			_update_note.text = tr("UPDATE_AVAILABLE") % int(Updater.remote.get("build", 0))
			_update_button.text = "UPDATE_DOWNLOAD"
		"ready":
			_update_note.text = tr("UPDATE_READY_RESTART" if Updater.can_restart() else "UPDATE_READY")
			_update_button.text = "UPDATE_RESTART" if Updater.can_restart() else "UPDATE_CLOSE_GAME"
		"need_full":
			_update_note.text = tr("UPDATE_NEED_FULL")
			_update_button.text = "UPDATE_GET_FULL"
		"error":
			_update_note.text = tr("UPDATE_ERROR")
			_update_button.text = "UPDATE_RETRY"
