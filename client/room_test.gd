extends SceneTree
# godot --headless -s res://tests/room_test.gd , with a PeerJS service at TT_SIGNAL_URL
const Room := preload("res://scripts/room.gd")
var bad := 0
func ck(n: String, ok: bool) -> void: print("[bot] ", "ok   " if ok else "FAIL ", n); bad += int(not ok)
func mk() -> Node: var r = Room.new(); r.service = OS.get_environment("TT_SIGNAL_URL") + "/peerjs?key=peerjs"; r.prefix = "rt-"; root.add_child(r); return r
func until(f: Callable, s := 8.0) -> bool:
	var t := Time.get_ticks_msec() + s * 1000
	while not f.call() and Time.get_ticks_msec() < t: await process_frame
	return f.call()
func _initialize() -> void: go()
func go() -> void:
	await process_frame
	var log := []; var h = mk(); h.opened.connect(func(c): log.append("host " + c)); h.note.connect(func(f, k, d): log.append([f, k, d.i]); h.send(f, "answer", {"i": d.i}))
	h.host("play-test 1", "s3cret"); ck("fixed code", await until(func(): return "host PLAYTEST1" in log))
	var got := []; var gs := [mk(), mk()]
	for g in gs: g.note.connect(func(_f, k, d): got.append([g, k, int(d.i)])); g.opened.connect(func(_c): for i in 20: g.send("", "offer" if i == 0 else "candidate", {"i": i})); g.join("playtest1")
	ck("both guests hear back", await until(func(): return got.size() == 40))
	for g in gs: ck("in order", got.filter(func(x): return x[0] == g).map(func(x): return x[2])  == Array(range(20)))
	var ids := {}; for l in log: if l is Array: ids[l[0]] = 1
	ck("host tells guests apart", ids.size() == 2)
	var h2 = mk(); var o := []; h2.opened.connect(func(c): o.append(c)); h2.waiting.connect(func(w): o.append(w)); h2.host("PLAYTEST1", "wrong")
	await until(func(): return o.size() > 0); ck("another machine can't take a code in use: %s" % [o], o.size() and not "PLAYTEST1" in o); h2.close()
	h.queue_free(); await create_timer(.3).timeout; var h3 = mk(); var o3 := []; h3.opened.connect(func(c): o3.append(c)); h3.host("PLAYTEST1", "s3cret"); ck("same code after a restart", await until(func(): return o3 == ["PLAYTEST1"]))
	var r = mk(); var o4 := []; r.opened.connect(func(c): o4.append(c)); r.host(); ck("random code", await until(func(): return o4.size() == 1 and o4[0].length() == 5))
	var f := []; var g3 = mk(); g3.failed.connect(func(w): f.append(w)); g3.join("no!"); ck("bad code: %s" % [f], f.size() == 1)
	var g4 = mk(); g4.failed.connect(func(w): f.append(w)); g4.opened.connect(func(_c): g4.send("", "offer", {"i": 0})); g4.join("NOBODY"); ck("nobody there: %s" % [f], await until(func(): return f.size() == 2, 20.0))
	print("[bot] RESULT room ", "PASS" if bad == 0 else "FAIL(%d)" % bad); quit(bad)
