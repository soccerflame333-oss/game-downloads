class_name GameRoom extends Node
## Finds a friend's game by its join code and passes small notes between host and guests until they're connected.
## Shared by all our games: copy this file and link.gd as they are. The notes travel over the public PeerJS service.
## Host:  room.host()  or  room.host("MYCODE", secret)  -> opened(code), then note(from, kind, data) from each guest
## Guest: room.join("MYCODE")  -> opened(code), then send("", "offer", {...}). Only the guest sends the first offer
## Notes arrive in the order they were sent. The service only passes on real WebRTC notes, so data has a fixed shape:
##   "offer", "answer":  {"sdp": text}. An offer may also carry {"extra": {...}}, such as the game's version
##   "candidate":        {"candidate": text, "mid": text, "index": number}   (name, media and index in ice_candidate_created)
signal opened(code: String)
signal note(from: String, kind: String, data: Dictionary)   # from is the guest's id for a host, "" for a guest
signal failed(why: String)   # plain words, fit to show a player. The room is closed by then
signal waiting(why: String)  # the host lost the service and keeps trying. Friends already in the game don't notice
const PEERJS := "wss://0.peerjs.com/peerjs?key=peerjs"
const ALPHA := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
var service := PEERJS    # set it to link.signaling(GameRoom.PEERJS)
var prefix := ""         # keeps games apart on the shared service, such as "mygame1-". Change it when versions can't mix
var code := ""
var _ws: WebSocketPeer
var _hosting := false
var _fixed := false
var _open := false
var _was := false        # open at least once
var _me := ""
var _token := ""
var _cid := ""
var _cids := {}          # guest -> the connection they opened
var _beat := 0.0
var _retry := 0.0
var _left := 0.0
## With a code and a secret the room keeps the same code after a restart. Without them the code is random.
## The secret is any long text that stays the same on that machine: whoever has it can take the code back at once
func host(want := "", secret := "") -> void:
	close(); _hosting = true; _fixed = want != ""; code = tidy(want) if _fixed else _rand(5)
	if _fixed and not good(code): _fail("Join codes are 4 to 10 letters and numbers."); return
	_me = prefix + code; _token = secret.sha256_text().left(24) if secret != "" else _rand(16); _dial()
func join(want: String) -> void:
	close(); code = tidy(want)
	if not good(code): _fail("Join codes are 4 to 10 letters and numbers."); return
	_me = prefix + "p" + _rand(12); _token = _rand(16); _left = 12.0; _dial()
## to is the guest's id when hosting, and "" for a guest
func send(to: String, kind: String, data: Dictionary) -> void:
	if not _open: return
	var dst := to if _hosting else prefix + code
	if not _hosting and kind == "offer": _cid = "dc_" + _rand(10).to_lower()
	var p := {"type": "data", "connectionId": _cids.get(to, "") if _hosting else _cid}
	match kind:
		"offer": p.merge({"sdp": {"type": kind, "sdp": str(data.get("sdp", ""))}, "label": p.connectionId, "reliable": true, "serialization": "binary"}); if data.has("extra"): p.metadata = data.extra
		"answer": p.sdp = {"type": kind, "sdp": str(data.get("sdp", ""))}
		"candidate": p.candidate = {"candidate": str(data.get("candidate", "")), "sdpMid": str(data.get("mid", "0")), "sdpMLineIndex": int(data.get("index", 0))}
		_: push_error("room.gd can't send a note called " + kind); return
	_ws.send_text(JSON.stringify({"type": kind.to_upper(), "dst": dst, "payload": p}))
## a host stays open for more friends. A guest closes this once the game connection is up
func close() -> void:
	if _ws: _ws.close()
	_ws = null; _open = false; _was = false; _hosting = false; _retry = 0; _left = 0; code = ""; _cids.clear()
static func tidy(t: String) -> String: return t.to_upper().replace(" ", "").replace("-", "")
static func good(t: String) -> bool:
	if t.length() < 4 or t.length() > 10: return false
	for c in t: if not (c >= "A" and c <= "Z" or c >= "0" and c <= "9"): return false
	return true
static func _rand(n: int) -> String:
	var s := ""
	for i in n: s += ALPHA[randi() % ALPHA.length()]
	return s
func _dial() -> void:
	_ws = WebSocketPeer.new(); _open = false; _beat = 0
	_ws.connect_to_url("%s&id=%s&token=%s&version=1.5.4" % [service, _me, _token])
func _fail(why: String) -> void: close(); failed.emit(why)
func _process(dt: float) -> void:
	if _left > 0:
		_left -= dt
		if _left <= 0: _fail("Couldn't reach the join code service."); return
	if _ws == null:
		if _retry > 0:
			_retry -= dt
			if _retry <= 0: _dial()
		return
	_ws.poll()
	while _ws and _ws.get_available_packet_count():
		var m = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		if m is Dictionary: _got(m)
	if _ws == null: return
	if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_ws = null; _open = false
		if _hosting:
			if not _was and not _fixed: code = _rand(5); _me = prefix + code   # perhaps somebody has that code already
			_retry = 4.0; waiting.emit("Can't open the join code yet. Trying again...")
		else: _fail("Couldn't reach the join code service.")
		return
	_beat += dt
	if _open and _beat > 5: _beat = 0; _ws.send_text('{"type":"HEARTBEAT"}')
func _got(m: Dictionary) -> void:
	match str(m.get("type", "")):
		"OPEN": _open = true; _was = true; _left = 0; opened.emit(code)
		"ID-TAKEN":
			_ws = null; _open = false; _retry = 5.0 if _fixed else .1
			if _fixed: waiting.emit("That join code is still in use. Trying again...")
			else: code = _rand(5); _me = prefix + code
		"EXPIRE", "LEAVE": if not _hosting and str(m.get("src", prefix + code)) == prefix + code: _fail("Nobody is hosting with that code right now.")
		"OFFER", "ANSWER", "CANDIDATE":
			var src := str(m.get("src", "")); var p = m.get("payload")
			if not p is Dictionary: return
			var d := {}; var k := str(m.type).to_lower(); var x = p.get("candidate" if k == "candidate" else "sdp")
			if not x is Dictionary: return
			if k == "candidate": d = {"candidate": str(x.get("candidate", "")), "mid": str(x.get("sdpMid", "0")), "index": int(x.get("sdpMLineIndex", 0))}
			else: d = {"sdp": str(x.get("sdp", ""))}; if p.get("metadata") is Dictionary: d.extra = p.metadata
			if _hosting:
				if k == "offer": _cids[src] = str(p.get("connectionId", ""))
				note.emit(src, k, d)
			elif src == prefix + code: note.emit("", k, d)
