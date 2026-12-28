extends RefCounted
## What phones talk to: a tiny web server that hands out the controller page
## (assets/phone/index.html), and beside it, on the next port, a WebSocket
## server the page plays through. It knows nothing about the game; phones.gd
## does. Call poll() every tick.
##
## It only listens while someone has the phones page (or a match from it) open,
## and anyone on the same network can reach it, so nothing a phone sends is
## trusted: sizes, counts and times are all limited here.

const Art = preload("res://scripts/view/art.gd")

const PAGE := "res://assets/phone/index.html"
const PORT := 24680 # TCP; the game's own UDP port of that number is separate
const PORT_TRIES := 10
const MAX_HTTP := 32 # page requests at once
const MAX_SOCKETS := 24 # phones connected at once, seated or not
const MAX_REQUEST := 8192 # bytes
const HTTP_MSEC := 10000 # to finish a page request
const HELLO_MSEC := 5000 # for a new socket to open
const LAST_WORD_MSEC := 100 # for the last message to get there before we hang up
const BYE_MSEC := 2000 # for a socket to finish closing
const MAX_PACKET := 1024 # bytes in one message from a phone
const MAX_PER_POLL := 64 # messages from one phone in one tick

var port := 0
var build := "" # changes with the page, so an old copy left open knows to reload

var _http := TCPServer.new()
var _ws := TCPServer.new()
var _requests: Array = [] # {"peer", "in", "out", "sent", "end"}
var _sockets := {} # id -> {"ws": WebSocketPeer, "born": msec, "open": bool, "bye": msec it was hung up on, or 0}
var _next_id := 1
var _files := {} # path -> [content type, bytes]


## Returns "" or what went wrong.
func start(first_port := PORT) -> String:
	if not FileAccess.file_exists(PAGE):
		return "This build is missing the phone controller page."
	for i in PORT_TRIES:
		var p := first_port + i * 2
		if _http.listen(p) == OK:
			if _ws.listen(p + 1) == OK:
				port = p
				_load_files()
				return ""
			_http.stop()
	return "Couldn't open a port for phones (tried %d to %d)." % [first_port, first_port + PORT_TRIES * 2 - 1]


func stop() -> void:
	_http.stop()
	_ws.stop()
	for r: Dictionary in _requests:
		r["peer"].disconnect_from_host()
	_requests.clear()
	for id: int in _sockets:
		_sockets[id]["ws"].close(1001)
		_sockets[id]["ws"].poll() # sends the goodbye
	_sockets.clear()


func _load_files() -> void:
	var html := FileAccess.get_file_as_string(PAGE)
	build = html.md5_text().left(12)
	html = html.replace("{{WS_PORT}}", str(port + 1)).replace("{{BUILD}}", build)
	_files["/"] = ["text/html; charset=utf-8", html.to_utf8_buffer()]
	for f: Array in [["/title.ttf", "LilitaOne-Regular"], ["/body.ttf", "Fredoka-Variable"]]:
		var font: FontFile = load("res://assets/fonts/%s.ttf" % f[1])
		_files[f[0]] = ["font/ttf", font.data]
	for team in 2:
		_files["/raygun%d.svg" % team] = ["image/svg+xml", Art.svg("raygun", team).to_utf8_buffer()]
		for s: String in ["saucer", "grey0", "grey1", "grey2"]:
			var name := "/%s%d.png" % [s, team]
			_files[name] = ["image/png", FileAccess.get_file_as_bytes("res://assets/phone" + name)]


## What has happened since the last poll:
##   ["open", id], ["text", id, String], ["bytes", id, PackedByteArray], ["close", id]
func poll() -> Array:
	_poll_http()
	return _poll_sockets()


func send(id: int, text: String) -> void:
	if _sockets.has(id) and _sockets[id]["open"]:
		_sockets[id]["ws"].send_text(text)


## Hang up on a phone. Nothing more comes from it, not even "close", but it
## gets a moment to say goodbye: cutting it off while it's still sending would
## lose the last thing it was told.
func drop(id: int) -> void:
	if _sockets.has(id):
		_sockets[id]["bye"] = Time.get_ticks_msec()


func _poll_sockets() -> Array:
	var now := Time.get_ticks_msec()
	var events := []
	while _ws.is_connection_available():
		var stream := _ws.take_connection()
		if _sockets.size() >= MAX_SOCKETS:
			stream.disconnect_from_host()
			continue
		stream.set_no_delay(true)
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 16384
		ws.max_queued_packets = 256
		if ws.accept_stream(stream) == OK:
			_sockets[_next_id] = {"ws": ws, "born": now, "open": false, "bye": 0}
			_next_id += 1
	for id: int in _sockets.keys():
		var s: Dictionary = _sockets[id]
		var ws: WebSocketPeer = s["ws"]
		ws.poll()
		var state := ws.get_ready_state()
		if s["bye"] > 0:
			while ws.get_available_packet_count() > 0:
				ws.get_packet()
			if state == WebSocketPeer.STATE_OPEN and now - s["bye"] > LAST_WORD_MSEC:
				ws.close()
			if state == WebSocketPeer.STATE_CLOSED or now - s["bye"] > BYE_MSEC:
				_sockets.erase(id)
			continue
		if state == WebSocketPeer.STATE_OPEN and not s["open"]:
			s["open"] = true
			events.append(["open", id])
		if s["open"]:
			for i in MAX_PER_POLL:
				if ws.get_available_packet_count() == 0:
					break
				var p := ws.get_packet()
				if p.size() <= MAX_PACKET:
					events.append(["text", id, p.get_string_from_utf8()] if ws.was_string_packet() else ["bytes", id, p])
		if state == WebSocketPeer.STATE_CLOSED:
			_sockets.erase(id)
			if s["open"]:
				events.append(["close", id])
		elif state == WebSocketPeer.STATE_CONNECTING and now - s["born"] > HELLO_MSEC:
			_sockets.erase(id)
	return events


func _poll_http() -> void:
	var now := Time.get_ticks_msec()
	while _http.is_connection_available():
		var peer := _http.take_connection()
		if _requests.size() >= MAX_HTTP:
			peer.disconnect_from_host()
			continue
		_requests.append({"peer": peer, "in": PackedByteArray(), "out": PackedByteArray(), "sent": 0, "end": now + HTTP_MSEC})
	for i in range(_requests.size() - 1, -1, -1):
		if not _serve(_requests[i]) or now > _requests[i]["end"]:
			_requests[i]["peer"].disconnect_from_host()
			_requests.remove_at(i)


## Get on with one page request, without ever waiting for the phone. Returns
## false when it's finished with.
func _serve(r: Dictionary) -> bool:
	var peer: StreamPeerTCP = r["peer"]
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	var waiting := peer.get_available_bytes()
	if waiting > 0:
		var got: Array = peer.get_partial_data(mini(waiting, MAX_REQUEST))
		if got[0] != OK:
			return false
		if r["out"].is_empty():
			r["in"].append_array(got[1])
	if r["out"].is_empty():
		var text: String = r["in"].get_string_from_ascii()
		if not text.contains("\r\n\r\n"):
			return r["in"].size() < MAX_REQUEST
		r["out"] = _response(text.get_slice("\r\n", 0))
	if r["sent"] < r["out"].size():
		var sent: Array = peer.put_partial_data(r["out"].slice(r["sent"], r["sent"] + 65536))
		if sent[0] != OK:
			return false
		r["sent"] += sent[1]
		if r["sent"] >= r["out"].size():
			# The phone hangs up once it has it all; give it a moment to.
			r["end"] = mini(r["end"], Time.get_ticks_msec() + 2000)
	return true


func _response(request: String) -> PackedByteArray:
	var parts := request.split(" ")
	var path := parts[1].get_slice("?", 0) if parts.size() == 3 else ""
	var status := "200 OK"
	var file: Array = _files.get(path, [])
	if parts[0] != "GET":
		status = "405 Method Not Allowed"
		file = []
	elif file.is_empty():
		status = "404 Not Found"
	if file.is_empty():
		file = ["text/plain", status.to_ascii_buffer()]
	var head := "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: %s\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n" % [
			status, file[0], file[1].size(), "max-age=86400" if path.ends_with(".ttf") else "no-store"]
	var out := head.to_ascii_buffer()
	out.append_array(file[1])
	return out
