extends SceneTree
## Base of the headless tests: `extends "res://tests/test_base.gd"`, override run(), use check().
## Each test prints "OK   ..." / "FAIL ..." lines and quits with code 1 when anything failed.
## Run all: tests/run_tests.sh (Linux, CI) or tests/run_tests.ps1 (Windows).

var failed := 0
var passed := 0
## Autoloads (tests cannot name them directly: test scripts compile before autoloads exist).
var game: Node
var updater: Node


func _initialize() -> void:
	# tests never touch the player's real settings
	game = root.get_node("Game")
	updater = root.get_node("Updater")
	game.settings_path = "user://test_settings.cfg"
	_start.call_deferred()


func _start() -> void:
	await run()
	print("RESULT: %s" % ("all OK (%d)" % passed if failed == 0 else "%d failed" % failed))
	quit(1 if failed else 0)


## Overridden by tests.
func run() -> void:
	pass


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK   " if ok else "FAIL ") + what)


func wait_frames(count: int) -> void:
	for i in count:
		await process_frame


## Removes a folder with everything inside (test data only).
static func remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for dir in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(dir))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
