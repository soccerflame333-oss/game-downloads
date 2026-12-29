class_name GameLink extends Node
## Finds out what's new and gets short-lived access to the relay. Shared by all our games: copy this file as it is.
## The list is public, so it never holds keys. The relay service gives each player access that runs out by itself.
signal looked            # the list arrived, or didn't
const LIST := "https://raw.githubusercontent.com/soccerflame333-oss/game-downloads/main/games.json"
const STUN := {"iceServers": [{"urls": ["stun:stun.l.google.com:19302"]}, {"urls": ["stun:stun.cloudflare.com:3478"]}]}
const FRESH := 6 * 3600.0
var info := {}           # this game's row in the list
var net := {}            # {"signal": address, "relay": address} and maybe {"ice": [...], "nets": [...]}
var ice: Dictionary = STUN
var has_relay := false
var nets: Array = []     # where relay addresses live
var hide_home := false   # for always-on worlds: connect only through the relay, so nobody learns the home address
var got_at := -1e9
var busy := false
var id := ""
var list_done := false
var listed_at := -1e9
## start looking. Call it once, when the menu opens
func look(game_id: String) -> void:
	id = game_id; var d = null
	for i in 3:   # a slow PC can spend the whole first try loading the menu
		d = await _load(_env("TT_LIST_URL", LIST), 6.0); if d is Dictionary: break
		await get_tree().create_timer(1.0).timeout
	if d is Dictionary:
		if d.get("net") is Dictionary:
			if str(d.net.get("ice")) != str(net.get("ice")) or str(d.net.get("nets")) != str(net.get("nets")): got_at = -1e9; has_relay = false   # the relay moved, so don't hold on to the old one
			net = d.net
		if d.get("games") is Array:
			for g in d.games: if g is Dictionary and g.get("id") == id: info = g
	if d is Dictionary: listed_at = _now()
	list_done = true; looked.emit()
## call before every host and join, and now and then while hosting: reads the list again if ours is over ten minutes old
func again() -> void: if id != "" and list_done and _now() - listed_at > 600.0: await look(id)
## true when a newer build than ours is out
func newer(build: int) -> bool: return _num(info.get("build")) > build and link() != ""
func link() -> String: var u := str(info.get("page", "")); return u if u.begins_with("https://") else ""
## the newest build made for always-on machines
func server_build() -> int: var s = info.get("server"); return _num(s.get("build")) if s is Dictionary else 0
## the code of the always-on world, or ""
func playtest() -> String:
	var p = info.get("playtest"); return str(p.get("code", "")) if p is Dictionary else ""
## where join codes are looked up. Everybody has to use the same one, so it comes from the list
func signaling(or_else := "") -> String: var u := _env("TT_SIGNAL_URL", str(net.get("signal", ""))); return u if u.begins_with("wss://") or OS.has_environment("TT_SIGNAL_URL") else or_else
## make sure the addresses for connecting are fresh. Never fails: without the relay it's a direct connection only
func ready_ice() -> void:
	while busy: await get_tree().process_frame
	if _now() - got_at < FRESH: return
	busy = true
	var till := _now() + 6.0
	while id != "" and not list_done and _now() < till: await get_tree().process_frame
	var u := _env("TT_RELAY_URL", str(net.get("relay", "")))
	if u.begins_with("https://") or OS.has_environment("TT_RELAY_URL"):
		var d = await _load(u, 6.0)
		if d is Dictionary and d.get("iceServers") is Array and d.iceServers.size():
			ice = {"iceServers": _clean(d.iceServers)}; has_relay = bool(d.get("relay", false)); if d.get("nets") is Array: nets = d.nets
			if has_relay: got_at = _now()
	if not has_relay and net.get("ice") is Array and net.ice.size():   # a relay with a fixed password comes straight from the list
		ice = {"iceServers": _clean(net.ice)}; has_relay = ice.iceServers.any(func(x): return x.has("credential")); if net.get("nets") is Array: nets = net.nets
		if has_relay: got_at = _now()
	if has_relay: await _pin()
	if not has_relay or _now() - got_at >= FRESH: got_at = _now() - FRESH + 300.0   # look again in five minutes
	busy = false
## Pass every candidate and description through these four, both ways. With hide_home off they change nothing.
## Hiding needs both ways: ours must not name the house, and we must not knock on a player's own address either
func may_send(cand: String) -> bool: return not hide_home or " typ relay" in cand
func may_take(cand: String) -> bool:
	if not hide_home: return true
	var w := cand.strip_edges().split(" ", false); return w.size() > 7 and w[7] == "relay" and in_nets(w[4])
func out(text: String) -> String:   # a relay candidate also carries the address behind it
	if not hide_home: return text
	var r := RegEx.create_from_string(" raddr \\S+ rport \\d+"); return r.sub(_strip(text, may_send), "", true)
func take(sdp: String) -> String: return _strip(sdp, may_take) if hide_home else sdp
func _strip(t: String, ok: Callable) -> String:
	return "\n".join(Array(t.split("\n")).filter(func(l): return not l.begins_with("a=candidate:") or ok.call(l)))
func in_nets(ip: String) -> bool:
	if not ip.is_valid_ip_address() or ":" in ip: return false
	for n in nets:
		var a := str(n).split("/"); if a.size() != 2: continue
		var k := 32 - clampi(int(a[1]), 8, 32); if _ip(ip) >> k == _ip(a[0]) >> k: return true
	return false
static func _ip(t: String) -> int:
	var v := 0
	for x in t.split("."): v = v * 256 + int(x)
	return v
## A relay's name can stand for several servers, and two players on different ones may not meet. So everybody takes the lowest address,
## and all of that name's addresses count as the relay's own
func _pin() -> void:
	for x in ice.iceServers:
		if not x.has("credential"): continue
		for i in x.urls.size():
			var u: String = x.urls[i]; var h := u.trim_prefix("turn:").get_slice("?", 0).get_slice(":", 0)
			if h.is_valid_ip_address(): continue
			var q := IP.resolve_hostname_queue_item(h, IP.TYPE_IPV4); var till := _now() + 4.0
			while IP.get_resolve_item_status(q) == IP.RESOLVER_STATUS_WAITING and _now() < till: await get_tree().process_frame
			var a := Array(IP.get_resolve_item_addresses(q)) if IP.get_resolve_item_status(q) == IP.RESOLVER_STATUS_DONE else []; IP.erase_resolve_item(q)
			a = a.filter(func(t): return t.is_valid_ip_address() and not ":" in t); a.sort()
			if a.is_empty(): continue
			x.urls[i] = u.replace(h, a[0])
			for t in a: if not in_nets(t): nets = nets + [t + "/32"]
## the connection add-on only speaks plain UDP to a relay, and port 53 is blocked by many home networks
static func _clean(a: Array) -> Array:
	var out := []
	for s in a:
		if not s is Dictionary: continue
		var u = s.get("urls", []); if u is String: u = [u]
		var keep := []; for x in u: if (str(x).begins_with("stun:") or str(x).begins_with("turn:")) and not "transport=tcp" in str(x) and not str(x).get_slice("?", 0).ends_with(":53"): keep.append(str(x))
		if keep.is_empty(): continue
		var r := {"urls": keep}
		for k in ["username", "credential"]: if s.get(k) is String: r[k] = s[k]
		out.append(r)
	return out
func _load(url: String, wait: float) -> Variant:
	var h := HTTPRequest.new(); add_child(h); h.timeout = wait; h.body_size_limit = 1 << 20
	if h.request(url) != OK: h.queue_free(); return null
	var r: Array = await h.request_completed; h.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200: return null
	return JSON.parse_string(r[3].get_string_from_utf8())
static func _now() -> float: return Time.get_ticks_msec() / 1000.0
static func _env(n: String, or_else: String) -> String: return OS.get_environment(n) if OS.has_environment(n) else or_else
static func _num(v: Variant) -> int: return int(v) if v is float or v is int else 0
