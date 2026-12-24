extends "res://tests/test_base.gd"
## Updates without the whole app (Updater): a mini HTTP server in the test plays the GitHub release
## (version.json and game-<platform>.pck made with PCKPacker). Checks: no new version, a newer base level,
## a bad SHA-256, download, loading the pack (a file from the pack visible as res://), removing an old pack.
## Needs the argument: godot --headless --path . -s res://tests/test_updater.gd -- --with-updates

const DIR := "user://test_update"
const SRV := "user://test_update_srv"
const PROBE := "res://updater_probe.txt"
const FINAL_STATES := ["up_to_date", "available", "error", "need_full"]

var _server := TCPServer.new()
var _files: Dictionary = {}  # path -> bytes
var _peers: Array = []  # [peer, received text]


func _process(_delta: float) -> bool:
	_serve()
	return false


## The simplest HTTP server: one request per connection, answer and close; never blocks a frame.
func _serve() -> void:
	while _server.is_listening() and _server.is_connection_available():
		_peers.append([_server.take_connection(), ""])
	for entry in _peers.duplicate():
		var peer: StreamPeerTCP = entry[0]
		peer.poll()
		if peer.get_available_bytes() > 0:
			entry[1] += peer.get_utf8_string(peer.get_available_bytes())
		if not entry[1].contains("\r\n\r\n"):
			continue
		var path: String = entry[1].get_slice(" ", 1).get_slice("?", 0)
		var body: PackedByteArray = _files.get(path, PackedByteArray())
		var status := "200 OK" if _files.has(path) else "404 Not Found"
		var head := "HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [status, body.size()]
		peer.put_data(head.to_utf8_buffer())
		peer.put_data(body)
		peer.disconnect_from_host()
		_peers.erase(entry)


func _wait_state(states: Array) -> void:
	for i in 600:
		if updater.state in states:
			return
		await process_frame


func _publish(build: int, base: int, sha_ok := true, with_pack := true) -> void:
	DirAccess.make_dir_recursive_absolute(SRV)
	var src := SRV + "/probe.txt"
	var f := FileAccess.open(src, FileAccess.WRITE)
	f.store_string("build %d" % build)
	f.close()
	var pck_path := SRV + "/game.pck"
	var packer := PCKPacker.new()
	packer.pck_start(pck_path)
	packer.add_file(PROBE, src)
	packer.flush()
	var pck := FileAccess.get_file_as_bytes(pck_path)
	var platform: String = updater.platform()
	_files["/game-%s.pck" % platform] = pck
	var packs := {}
	if with_pack:
		packs[platform] = {"size": pck.size(), "sha256": FileAccess.get_sha256(pck_path) if sha_ok else "bad"}
	_files["/version.json"] = JSON.stringify({"build": build, "base": base, "commit": "c%d" % build,
		"packs": packs}).to_utf8_buffer()


func _check_now() -> void:
	updater.check()
	await _wait_state(FINAL_STATES)


func run() -> void:
	check(updater.enabled, "updates enabled by --with-updates")
	check(_server.listen(0, "127.0.0.1") == OK, "mini server listens")
	updater.base_url = "http://127.0.0.1:%d/" % _server.get_local_port()
	updater.dir = DIR
	remove_tree(DIR)
	updater.build = 5

	_publish(5, updater.BASE_LEVEL)
	await _check_now()
	check(updater.state == "up_to_date", "same build: no update (%s)" % updater.state)

	_publish(7, updater.BASE_LEVEL + 1)
	await _check_now()
	check(updater.state == "need_full", "newer base level: full download needed (%s)" % updater.state)

	_publish(7, updater.BASE_LEVEL, true, false)
	await _check_now()
	check(updater.state == "error", "no pack for this platform: error (%s)" % updater.state)

	_publish(7, updater.BASE_LEVEL, false)
	await _check_now()
	updater.download()
	await _wait_state(["ready", "error"])
	check(updater.state == "error" and not FileAccess.file_exists(DIR + "/game.pck"), "bad SHA-256: pack refused")
	check(not FileAccess.file_exists(DIR + "/game.pck.part"), "refused download removed")

	_publish(8, updater.BASE_LEVEL)
	await _check_now()
	check(updater.state == "available", "new build available (%s)" % updater.state)
	updater.download()
	await _wait_state(["ready", "error"])
	check(updater.state == "ready" and FileAccess.file_exists(DIR + "/game.pck"), "pack downloaded and verified (%s)" % updater.state)
	check(is_equal_approx(updater.progress(), 1.0), "progress at 100%")
	var info: Dictionary = updater.read_json(DIR + "/info.json")
	check(int(info.get("build", 0)) == 8 and info.get("commit") == "c8", "pack build and commit saved")

	# loading at start: the install has build 5, the pack 8
	updater.base_build = 5
	check(not FileAccess.file_exists(PROBE), "before loading, the pack file is not there")
	updater._load_pack()
	check(updater.pack_loaded and updater.build == 8, "pack loaded, build 8 runs")
	check(FileAccess.get_file_as_string(PROBE) == "build 8", "file from the pack visible in the game")

	# a newer install than the pack: the pack is removed
	updater.pack_loaded = false
	updater.base_build = 9
	updater._load_pack()
	check(not updater.pack_loaded and not FileAccess.file_exists(DIR + "/game.pck"), "old pack removed after a newer install")

	_server.stop()
	remove_tree(DIR)
	remove_tree(SRV)
