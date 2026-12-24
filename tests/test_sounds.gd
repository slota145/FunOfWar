extends "res://tests/test_base.gd"
## Every clip loads and has a sensible length, and players leave when they are done.

const CLIPS := "res://assets/sounds/"


func run() -> void:
	var sounds: GDScript = load("res://scripts/core/sounds.gd")
	var count := 0
	for file in DirAccess.get_files_at(CLIPS):
		if file.ends_with(".ogg"):
			count += 1
			var stream: AudioStream = load(CLIPS + file)
			if stream == null or stream.get_length() < 0.05 or stream.get_length() > 20.0:
				check(false, "%s: broken or of a strange length" % file)
	check(count >= 31, "all clips are there (%d)" % count)
	var once: AudioStreamPlayer = sounds.flat(root, "ui_click")
	var loop: AudioStreamPlayer = sounds.flat(root, "amb_front", 0.0, true)
	check((loop.stream as AudioStreamOggVorbis).loop, "background sound loops")
	check(not (once.stream as AudioStreamOggVorbis).loop, "a click does not")
	once.finished.emit()
	await wait_frames(2)
	check(not is_instance_valid(once), "a finished player leaves")
