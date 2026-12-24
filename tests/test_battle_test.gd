extends "res://tests/test_base.gd"
## The "Big battle test" from the menu, run through quickly with small battles.


func run() -> void:
	game.set_language("pl")
	change_scene_to_file(game.MAIN_MENU)
	await wait_frames(3)
	current_scene.get_node("%BattleTest").pressed.emit()
	await wait_frames(5)
	var bench := _shorten()
	check(bench.name == "BattleTest" and bench.stage == "intro", "the menu opens the test")
	bench.start()
	await _until_done(bench)
	check(bench.results.size() == 3 and bench.results[2]["men_count"] == 40, "every battle measured")
	check(bench.fighters.size() == 40 and bench.tanks.size() == 2, "the armies grow (%d men, %d tanks)" % [
		bench.fighters.size(), bench.tanks.size()])
	check(bench.results.all(func(r: Dictionary) -> bool: return r["fps"] > 0.0 and r["low"] <= r["fps"] and r["men"] > 0.0),
		"numbers make sense")
	check(bench.variants.size() == bench.VARIANTS.size() and not bench.house.is_empty(), "every variant and the house measured")
	check(bench.variants["statues"]["men"] == 0.0 and bench.fighters[0].body.visible, "variants change one thing and put it back")
	check(is_equal_approx(root.scaling_3d_scale, 1.0) and bench._sun.shadow_enabled == game.shadows(), "picture settings restored")
	check(bench._collapsing.integrity() < 1.0, "the house takes a beating")
	var moved: int = bench.fighters.filter(func(f: RefCounted) -> bool: return f.body.position.y > -3.0).size()
	check(moved == 40, "nobody falls through the ground")

	var report: String = bench.report()
	print(report)
	var lines := report.split("\n")
	check(lines.size() == 6 + 3 + bench.VARIANTS.size() + 1 and report.length() < 4000, "the report has every measurement")
	check(lines[6].begins_with("10/0 | ") and lines[-1].begins_with("house | "), "in order")
	check(not "%" in report.replace("1% low", "") and not "user" in report, "and nothing else")
	check(bench.get_node("%Done").visible and bench.get_node("%Table").get_child_count() == 4 * 4, "a table for the player")
	bench.get_node("%Copy").pressed.emit()
	check(bench.get_node("%Copy").text == "BENCH_COPIED", "the button says that it copied")
	bench.results.assign([{"men_count": 10, "fps": 60.0}, {"men_count": 20, "fps": 40.0}, {"men_count": 40, "fps": 20.0}])
	check(bench.largest(50.0) == 10 and bench.largest(30.0) == 20 and bench.largest(100.0) == 0, "the verdict picks the right battles")

	bench.get_node("%Again").pressed.emit()
	await wait_frames(4)
	bench = _shorten()
	bench.start()
	while bench.results.is_empty():
		await process_frame
	bench.go_back()
	check(bench.stage == "done" and bench.report().contains("10/0"), "stopping early keeps the results so far")
	bench.go_back()
	await wait_frames(3)
	check(current_scene.name == "MainMenu", "back to the menu")


func _shorten() -> Control:
	var bench: Control = current_scene
	bench.sizes.assign([10, 20, 40])
	bench.settle = 0.1
	bench.measure = 0.8
	bench.measure_variant = 0.4
	return bench


func _until_done(bench: Control) -> void:
	var limit := Time.get_ticks_msec() + 60000
	while bench.stage != "done" and Time.get_ticks_msec() < limit:
		await process_frame
	check(bench.stage == "done", "the test comes to its end")
