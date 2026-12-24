extends Node
## Game updates without downloading the whole app (autoload "Updater", FIRST in the autoload list).
## Ported from voxel-rpg: separate packs for Android and PC, files
## published by CI as assets of the GitHub release "nightly" (see .github/workflows/ci.yml, tools/build.sh).
##
## An installed game = Godot engine (big, changes rarely) + the game itself (scripts, scenes, data: a few MB).
## CI also exports the game alone as game-<platform>.pck and writes version.json next to it:
## {"build": N, "commit": "...", "version": "0.1.0", "base": BASE_LEVEL,
##  "packs": {"android": {"size": ..., "sha256": "..."}, "desktop": {...}}}
## - At start (_init, before other autoloads and the main scene load) a pack downloaded earlier
##   (user://update/game.pck) replaces the game files of the install, if it is newer and fits its base level.
## - The menu calls check(); download() fetches the pack on the player's request; the new version runs
##   after the game is restarted.
## Works only in an exported game (in the editor and tests: with the --with-updates argument).
## A pack carries scripts (also new class_name classes), scenes, data and images. It does NOT carry changes
## of project.godot (settings, autoload list, input actions), export_presets.cfg (permissions, icon),
## this file or the Godot version: bump BASE_LEVEL then, and the game will ask for a full download.
## CI refuses to publish when one of those files changed and BASE_LEVEL did not.

signal state_changed(state: String)

## Base level of the install: bump on every change a pack cannot carry (see above).
const BASE_LEVEL := 1
const RELEASE_URL := "https://github.com/slota145/FunOfWar/releases/download/nightly/"
## Page with full downloads (APK, Windows and Linux builds), opened when a pack is not enough.
const FULL_DOWNLOAD_URL := "https://github.com/slota145/FunOfWar/releases/tag/nightly"
const APK_URL := RELEASE_URL + "FunOfWar.apk"
## Build number written at export (tools/build.sh); not in the repository.
const BUILD_INFO := "res://build_info.json"

## idle, checking, up_to_date, available, downloading, ready, need_full, error
var state := "idle"
## Where the update files live (tests point it to a local server).
var base_url := RELEASE_URL
## Folder with the downloaded pack (tests use their own).
var dir := "user://update"
var enabled := false
## Build of the install and the build that runs (install or loaded pack).
var base_build := 0
var build := 0
var commit := ""
var pack_loaded := false
## Contents of version.json from the server.
var remote: Dictionary = {}
var _http: HTTPRequest
var _step := ""


func _init() -> void:
	enabled = OS.has_feature("template") or "--with-updates" in OS.get_cmdline_user_args()
	var info := read_json(BUILD_INFO)
	base_build = int(info.get("build", 0))
	commit = str(info.get("commit", ""))
	build = base_build
	if enabled:
		_load_pack()


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 60.0
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)


## Pack name for this platform in version.json ("android" or "desktop").
static func platform() -> String:
	return "android" if OS.has_feature("android") else "desktop"


## Where the player gets the full game when a pack is not enough.
static func full_download_url() -> String:
	return APK_URL if platform() == "android" else FULL_DOWNLOAD_URL


## Loads the downloaded pack if it is newer than the install and made for its base level;
## an outdated pack is removed.
func _load_pack() -> void:
	if not FileAccess.file_exists(_pack()):
		return
	var info := read_json(_info())
	if int(info.get("base", -1)) != BASE_LEVEL or int(info.get("build", 0)) <= base_build:
		DirAccess.remove_absolute(_pack())  # a newer install, or a pack for another base level
		return
	if ProjectSettings.load_resource_pack(_pack(), true):
		pack_loaded = true
		build = int(info.get("build", 0))
		commit = str(info.get("commit", commit))


## Asks the server for the newest build (without downloading the pack).
func check() -> void:
	if not enabled or state in ["checking", "downloading"]:
		return
	_step = "check"
	_set_state("checking")
	# the t parameter skips server caches
	if _http.request(base_url + "version.json?t=%d" % Time.get_unix_time_from_system()) != OK:
		_set_state("error")


## Downloads the new pack (after check() ended with "available").
func download() -> void:
	if state != "available":
		return
	DirAccess.make_dir_recursive_absolute(dir)
	_step = "download"
	_http.download_file = _pack() + ".part"
	_set_state("downloading")
	if _http.request(base_url + "game-%s.pck?b=%d" % [platform(), int(remote.get("build", 0))]) != OK:
		_set_state("error")


## Download progress 0..1.
func progress() -> float:
	var total := int(_remote_pack().get("size", 0))
	return clampf(float(_http.get_downloaded_bytes()) / total, 0.0, 1.0) if total > 0 else 0.0


## The PC game starts itself again after an update; a phone app has to be opened by hand.
static func can_restart() -> bool:
	return OS.has_feature("pc")


## Quits so the downloaded pack loads on the next start.
func quit_for_update() -> void:
	if can_restart():
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


func _remote_pack() -> Dictionary:
	var packs: Variant = remote.get("packs", {})
	if not packs is Dictionary:
		return {}
	var pack: Variant = packs.get(platform(), {})
	return pack if pack is Dictionary else {}


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var step := _step
	_http.download_file = ""
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if step == "download":
			DirAccess.remove_absolute(_pack() + ".part")
		_set_state("error")
		return
	if step == "check":
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if not data is Dictionary:
			_set_state("error")
			return
		remote = data
		if int(remote.get("build", 0)) <= build:
			_set_state("up_to_date")
		elif int(remote.get("base", 0)) > BASE_LEVEL:
			_set_state("need_full")
		elif _remote_pack().is_empty():
			_set_state("error")
		else:
			_set_state("available")
	elif step == "download":
		var part := _pack() + ".part"
		if FileAccess.get_sha256(part) != str(_remote_pack().get("sha256", "")):
			DirAccess.remove_absolute(part)
			_set_state("error")
			return
		DirAccess.rename_absolute(part, _pack())
		var f := FileAccess.open(_info(), FileAccess.WRITE)
		f.store_string(JSON.stringify({
			"build": int(remote.get("build", 0)),
			"base": int(remote.get("base", 0)),
			"commit": str(remote.get("commit", "")),
		}))
		f.close()
		_set_state("ready")


func _pack() -> String:
	return dir + "/game.pck"


func _info() -> String:
	return dir + "/info.json"


func _set_state(s: String) -> void:
	state = s
	state_changed.emit(s)


static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}
