class_name Sounds
extends RefCounted
## Plays the clips from assets/sounds. Every call makes its own player, which leaves when the clip ends.

## More sounds at once only make noise and cost time: a new one cuts the oldest off.
const MOST := 32
const FOLDER := "res://assets/sounds/%s.ogg"


static var _playing: Array[AudioStreamPlayer3D] = []


## A sound in the world: quieter with distance and a little different each time.
## [param keep]: it lasts until its owner ends it (an engine), and nothing cuts it off.
static func at(parent: Node, clip: String, position: Vector3, volume_db := 0.0, keep := false) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = load(FOLDER % clip)
	player.position = position
	player.volume_db = volume_db
	player.unit_size = 12.0
	player.pitch_scale = randf_range(0.94, 1.06)
	player.finished.connect(player.queue_free)
	parent.add_child(player)
	player.play()
	if not keep:
		if _playing.size() >= MOST:
			_playing[0].queue_free()
			_playing.remove_at(0)
		_playing.append(player)
		player.tree_exiting.connect(_forget.bind(player))
	return player


static func _forget(player: AudioStreamPlayer3D) -> void:
	_playing.erase(player)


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
