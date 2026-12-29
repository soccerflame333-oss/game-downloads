class_name GameRoom extends Node
## Finds a friend's game by its join code and passes small notes between host and guests until they're connected.
## Shared by all our games: copy this file and link.gd as they are. The notes go through our own code service (codes/ in game-downloads).
## Host:  room.host()  or  room.host("MYCODE", secret)  -> opened(code), then note(from, kind, data) from each guest
## Guest: room.join("MYCODE")  -> opened(code), then send("", "offer", {...}). Only the guest sends the first offer
## kind is a short word such as "offer", "answer" or "candidate". data is any small Dictionary. Notes arrive in the order they were sent.
signal opened(code: String)
signal note(from: String, kind: String, data: Dictionary)   # from is the guest's id for a host, "" for a guest
signal failed(why: String)   # plain words, fit to show a player. The room is closed by then
signal waiting(why: String)  # the host lost the service and keeps trying. Friends already in the game don't notice
const PEERJS := ""       # an older name some code still passes to link.signaling()
const ALPHA := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
const WHY := {"nobody": "Nobody is hosting with that code right now.", "full": "Too many people are joining that game at once. Try again in a moment.", "bad": "The join code service didn't understand this version of the game."}
var service := ""        # set it to link.signaling("")
var prefix := ""         # keeps games apart on the shared service, such as "mygame-1-". Letters, digits and dashes. Change it when versions can't mix
var code := ""
var _ws: WebSocketPeer
var _hosting := false
var _fixed := false
var _open := false
var _said := false
var _no := ""            # why the service turned us away
var _secret := ""
var _beat := 0.0
var _retry := 0.0
var _left := 0.0
## With a code and a secret the code stays ours, also while we're off: nobody else can open it without the secret.
## The secret is any long text kept on that machine. Without them the code is random
func host(want := "", secret := "") -> void:
	close(); _hosting = true; _fixed = want != ""; code = tidy(want) if _fixed else _rand(5); _secret = secret.sha256_text() if secret != "" else ""
	if not good(code): _fail("Join codes are 4 to 10 letters and numbers.")
	elif service == "": _fail("Join codes aren't available right now.")
	else: _dial()
func join(want: String) -> void:
	close(); code = tidy(want)
	if not good(code): _fail("Join codes are 4 to 10 letters and numbers.")
	elif service == "": _fail("Join codes aren't available right now.")
	else: _left = 12.0; _dial()
## to is the guest's id when hosting, and "" for a guest
func send(to: String, kind: String, data: Dictionary) -> void:
	if _open and _ws: _ws.send_text(JSON.stringify({"t": "note", "k": kind, "d": data} if not _hosting else {"t": "note", "to": to, "k": kind, "d": data}))
## the service has a new address: a waiting host moves there with the same code. Friends already in the game don't notice
func move(to: String) -> void:
	if to == "" or to == service: return
	service = to
	if _hosting: if _ws: _ws.close()
	if _hosting: _retry = 0; _dial()
## a host stays open for more friends. A guest closes this once the game connection is up
func close() -> void:
	if _ws: _ws.close()
	_ws = null; _open = false; _hosting = false; _retry = 0; _left = 0; _no = ""; code = ""
static func tidy(t: String) -> String: return t.to_upper().replace(" ", "").replace("-", "")
static func good(t: String) -> bool:
	if t.length() < 4 or t.length() > 10: return false
	for c in t: if not (c >= "A" and c <= "Z" or c >= "0" and c <= "9"): return false
	return true
static func _rand(n: int) -> String:
	var s := ""
	for i in n: s += ALPHA[randi() % ALPHA.length()]
	return s
func _dial() -> void: _ws = WebSocketPeer.new(); _open = false; _said = false; _no = ""; _beat = 0; _ws.connect_to_url("%s/room/%s%s" % [service, prefix, code])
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
	_ws.poll(); var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN and not _said: _said = true; _ws.send_text(JSON.stringify({"t": "host", "secret": _secret} if _hosting else {"t": "join"}))
	while _ws and _ws.get_available_packet_count():
		var t := _ws.get_packet().get_string_from_utf8(); if t == "pong": continue
		var m = JSON.parse_string(t); if m is Dictionary: _got(m)
	if _ws == null: return
	if st == WebSocketPeer.STATE_CLOSED:
		if _no == "": _no = _ws.get_close_reason()   # the last words can get lost when the line closes
		_ws = null; _open = false
		if not _hosting: _fail(WHY.get(_no, "Couldn't reach the join code service.")); return
		if _no == "replaced": _fail("This world was opened somewhere else."); return
		if _no == "taken" and not _fixed: code = _rand(5); _retry = .1; return
		_retry = 5.0; waiting.emit("That join code belongs to somebody else. Trying again..." if _no == "taken" else "The join code service is offline. Trying again..."); return
	_beat += dt
	if _open and _beat > 20: _beat = 0; _ws.send_text("ping")
func _got(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"open": _open = true; _left = 0; opened.emit(code)
		"no": _no = str(m.get("why", ""))
		"note": if m.get("d") is Dictionary: note.emit(str(m.get("from", "")), str(m.get("k", "")), m.d)
