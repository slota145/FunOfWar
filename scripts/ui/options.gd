class_name OptionsScreen
extends Screen
## Options over the main menu: language, graphics quality, volume, full screen (PC) and updates.

signal closed

@onready var _language: OptionButton = %Language
@onready var _quality: OptionButton = %Quality
@onready var _volume: HSlider = %Volume
@onready var _fullscreen: CheckButton = %Fullscreen
@onready var _update_note: Label = %UpdateNote
@onready var _check: Button = %CheckUpdates
@onready var _version: Label = %Version
@onready var _back: Button = %Back


func _ready() -> void:
	for code: String in Game.LANGUAGES:
		_language.add_item(Game.LANGUAGES[code])
		_language.set_item_metadata(-1, code)
		if code == Game.language():
			_language.select(_language.item_count - 1)
	_language.item_selected.connect(_on_language_selected)
	for preset: String in Game.QUALITY:
		_quality.add_item("QUALITY_" + preset.to_upper())
		_quality.set_item_metadata(-1, preset)
		if preset == Game.quality():
			_quality.select(_quality.item_count - 1)
	_quality.item_selected.connect(_on_quality_selected)
	_volume.value = Game.volume()
	_volume.value_changed.connect(Game.set_volume)
	_volume.drag_ended.connect(_on_volume_drag_ended)
	_fullscreen.button_pressed = Game.fullscreen()
	_fullscreen.toggled.connect(_on_fullscreen_toggled)
	_fullscreen.visible = not OS.has_feature("mobile")
	%FullscreenLabel.visible = _fullscreen.visible
	%Gyro.button_pressed = Game.gyro()
	%Gyro.toggled.connect(_on_gyro_toggled)
	%Gyro.visible = OS.has_feature("mobile")
	%GyroLabel.visible = %Gyro.visible
	_check.pressed.connect(Updater.check)
	_back.pressed.connect(go_back)
	Updater.state_changed.connect(_refresh.unbind(1))
	_refresh()
	_back.grab_focus.call_deferred()


func go_back() -> void:
	Game.save_settings()  # the volume may have been changed with keys
	closed.emit()
	queue_free()


func _on_language_selected(index: int) -> void:
	Game.set_language(_language.get_item_metadata(index))
	Game.save_settings()
	_refresh()


func _on_quality_selected(index: int) -> void:
	Game.set_quality(_quality.get_item_metadata(index))
	Game.save_settings()


## A click to hear how loud it is now.
func _on_volume_drag_ended(_changed: bool) -> void:
	Sounds.flat(Game, "ui_click", -8.0)


func _on_fullscreen_toggled(on: bool) -> void:
	Game.set_fullscreen(on)
	Game.save_settings()


func _on_gyro_toggled(on: bool) -> void:
	Game.set_gyro(on)
	Game.save_settings()


func _refresh() -> void:
	_version.text = Game.version_label()
	_check.disabled = not Updater.enabled or Updater.state in ["checking", "downloading", "ready"]
	if not Updater.enabled:
		_update_note.text = tr("UPDATE_ONLY_EXPORTED")
		return
	match Updater.state:
		"checking":
			_update_note.text = tr("UPDATE_CHECKING")
		"up_to_date":
			_update_note.text = tr("UPDATE_UP_TO_DATE")
		"available", "downloading", "ready", "need_full":
			_update_note.text = tr("UPDATE_SEE_MENU")
		"error":
			_update_note.text = tr("UPDATE_ERROR")
		_:
			_update_note.text = ""
