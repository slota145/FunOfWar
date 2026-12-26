extends Node
## Game-wide state (autoload "Game"): settings, language, version.

signal quality_changed

const MAIN_MENU := "res://scenes/main_menu.tscn"
const OPTIONS := "res://scenes/options.tscn"
const RANGE := "res://scenes/training_range.tscn"
const BRIDGE := "res://scenes/bridge.tscn"
const BEACH := "res://scenes/beach.tscn"
const BATTLE_TEST := "res://scenes/battle_test.tscn"
const INFO := "res://scenes/info_screen.tscn"

## Documents shown in the "What's new" and "Roadmap" windows (packed into exports, see export_presets.cfg).
const CHANGELOG_PATH := "res://docs/CHANGELOG.md"
const ROADMAP_PATH := "res://docs/ROADMAP.md"

## Languages in Options (code: name in that language, deliberately not translated).
const LANGUAGES := {"pl": "Polski", "en": "English"}
## Graphics quality presets (Options).
const QUALITY := {
	"low": {"shadows": false, "msaa": Viewport.MSAA_DISABLED},
	"medium": {"shadows": true, "msaa": Viewport.MSAA_DISABLED},
	"high": {"shadows": true, "msaa": Viewport.MSAA_4X},
}

var settings_path := "user://settings.cfg"
var settings := ConfigFile.new()


func _ready() -> void:
	if Updater.pack_loaded:
		reload_translations()
		# the engine has taken the theme of the installed build
		get_tree().root.theme = ResourceLoader.load("res://ui/theme.tres", "", ResourceLoader.CACHE_MODE_REPLACE_DEEP) as Theme
	load_settings()
	get_tree().node_added.connect(_on_node_added)


## Every button in the game clicks.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).pressed.connect(func() -> void: Sounds.flat(self, "ui_click", -8.0))


## Loads the translations again, from the downloaded update pack: the engine loads them at start, before the
## Updater mounts the pack, so texts added after the installed build would show as raw keys.
func reload_translations() -> void:
	var fresh: Array[Translation] = []
	for path: String in ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray()):
		var t := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Translation
		if t:
			fresh.append(t)
	if fresh.is_empty():
		return
	TranslationServer.clear()
	for t in fresh:
		TranslationServer.add_translation(t)


func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## "Version 0.1.0 (build 42)" in the current language.
func version_label() -> String:
	if Updater.build > 0:
		return tr("VERSION_BUILD") % [version(), Updater.build]
	return tr("VERSION") % version()


func load_settings() -> void:
	settings = ConfigFile.new()
	settings.load(settings_path)  # a missing file just means defaults
	set_language(str(settings.get_value("game", "language", default_language())))
	set_quality(quality())
	set_volume(volume())
	if fullscreen():
		set_fullscreen(true)


func save_settings() -> void:
	settings.save(settings_path)


func language() -> String:
	return TranslationServer.get_locale().substr(0, 2)


func set_language(code: String) -> void:
	if not LANGUAGES.has(code):
		code = default_language()
	TranslationServer.set_locale(code)
	settings.set_value("game", "language", code)


## The system language if the game has it, otherwise English.
static func default_language() -> String:
	var system := OS.get_locale_language()
	return system if LANGUAGES.has(system) else "en"


func quality() -> String:
	var q := str(settings.get_value("graphics", "quality", default_quality()))
	return q if QUALITY.has(q) else default_quality()


func set_quality(q: String) -> void:
	settings.set_value("graphics", "quality", q if QUALITY.has(q) else default_quality())
	get_tree().root.msaa_3d = QUALITY[quality()]["msaa"]
	quality_changed.emit()


func shadows() -> bool:
	return QUALITY[quality()]["shadows"]


## Phones start with the light preset.
static func default_quality() -> String:
	return "low" if OS.has_feature("mobile") else "high"


## Loudness of the whole game, 0..1.
func volume() -> float:
	return clampf(float(settings.get_value("sound", "volume", 0.8)), 0.0, 1.0)


func set_volume(value: float) -> void:
	settings.set_value("sound", "volume", clampf(value, 0.0, 1.0))
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume(), 0.001)))
	AudioServer.set_bus_mute(0, volume() <= 0.0)


## Phones only: whether turning the phone turns the view (from behind, from the eyes, at a gun and in a tank).
func gyro() -> bool:
	return bool(settings.get_value("controls", "gyro", true))


func set_gyro(on: bool) -> void:
	settings.set_value("controls", "gyro", on)


## For testing: whatever is planned is built at once and for nothing. Not saved, so a new start of the game is a fair one.
var build_at_once := false


## The most waves ever beaten in one defence of the bridge.
func best_waves() -> int:
	return int(settings.get_value("progress", "waves", 0))


## Remembers it at once if it is a record: a phone may close the game at any time.
func beat_waves(count: int) -> void:
	if count > best_waves():
		settings.set_value("progress", "waves", count)
		save_settings()


func fullscreen() -> bool:
	return bool(settings.get_value("graphics", "fullscreen", false))


## PC only: a phone game always fills the screen.
func set_fullscreen(on: bool) -> void:
	settings.set_value("graphics", "fullscreen", on)
	if not OS.has_feature("mobile"):
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


## The longest time for which the beach was held, in seconds.
func best_beach() -> int:
	return int(settings.get_value("progress", "beach", 0))


## Called all the time: a phone may close the game at any moment, so a new record is saved every few seconds
## ([param now]: at once, at the end).
func hold_beach(seconds: int, now := false) -> void:
	if seconds >= best_beach() + (1 if now else 5):
		settings.set_value("progress", "beach", seconds)
		save_settings()
