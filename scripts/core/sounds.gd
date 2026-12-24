class_name Sounds
extends RefCounted
## Plays the clips from assets/sounds. Every call makes its own player, which leaves when the clip ends.

const FOLDER := "res://assets/sounds/%s.ogg"


## A sound in the world: quieter with distance and a little different each time.
static func at(parent: Node, clip: String, position: Vector3, volume_db := 0.0) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = load(FOLDER % clip)
	player.position = position
	player.volume_db = volume_db
	player.unit_size = 12.0
	player.pitch_scale = randf_range(0.94, 1.06)
	player.finished.connect(player.queue_free)
	parent.add_child(player)
	player.play()
	return player


## A sound heard the same everywhere: the menu, or endless background when loop is on.
static func flat(parent: Node, clip: String, volume_db := 0.0, loop := false) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	var stream: AudioStreamOggVorbis = load(FOLDER % clip)
	if loop:
		stream = stream.duplicate()
		stream.loop = true
	else:
		player.finished.connect(player.queue_free)
	player.stream = stream
	player.volume_db = volume_db
	parent.add_child(player)
	player.play()
	return player
