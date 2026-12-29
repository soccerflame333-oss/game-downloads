extends SceneTree
# godot --headless -s res://tests/room_test.gd , with the code service at TT_SIGNAL_URL (ws://host:port or wss://...)
const Room := preload("res://scripts/room.gd")
var bad := 0
var C := "T" + str(randi() % 900000 + 100000)   # random, so runs don't get in each other's way
func ck(n: String, ok: bool) -> void: print("[bot] ", "ok   " if ok else "FAIL ", n); bad += int(not ok)
func mk() -> Node: var r = Room.new(); r.service = OS.get_environment("TT_SIGNAL_URL"); r.prefix = "test-"; root.add_child(r); return r
func until(f: Callable, s := 8.0) -> bool:
	var t := Time.get_ticks_msec() + s * 1000
	while not f.call() and Time.get_ticks_msec() < t: await process_frame
	return f.call()
func _initialize() -> void: go()
func go() -> void:
	await process_frame
	var log := []; var h = mk(); h.opened.connect(func(c): log.append("host " + c)); h.note.connect(func(f, k, d): log.append([f, k, d.i]); h.send(f, "answer", {"i": d.i}))
	h.host(C.left(3) + "-" + C.substr(3).to_lower() + " ", "s3cret"); ck("fixed code", await until(func(): return "host " + C in log))
	var got := []; var gs := [mk(), mk()]
	for g in gs: g.note.connect(func(_f, k, d): got.append([g, k, int(d.i)])); g.opened.connect(func(_c): for i in 20: g.send("", "offer" if i == 0 else "candidate", {"i": i})); g.join(C.to_lower())
	ck("both guests hear back", await until(func(): return got.size() == 40))
	for g in gs: ck("in order", got.filter(func(x): return x[0] == g).map(func(x): return x[2]) == Array(range(20)))
	var ids := {}; for l in log: if l is Array: ids[l[0]] = 1
	ck("host tells guests apart", ids.size() == 2)
	var o := []; var h2 = mk(); h2.opened.connect(func(c): o.append(c)); h2.waiting.connect(func(w): o.append(w)); h2.host(C, "wrong"); await until(func(): return o.size() > 0); ck("a code in use is safe: %s" % [o], o.size() and o[0].begins_with("That join")); h2.close()
	h.queue_free(); await create_timer(.5).timeout; o.clear(); h2.host(C, "wrong"); await until(func(): return o.size() > 0); ck("also while its owner is off", o.size() and o[0].begins_with("That join")); h2.close()
	var f := []; var g5 = mk(); g5.failed.connect(func(w): f.append(w)); g5.join(C); ck("owner is off: %s" % [f], await until(func(): return f.size() == 1 and f[0].begins_with("Nobody")))
	var h3 = mk(); var o3 := []; h3.opened.connect(func(c): o3.append(c)); h3.host(C, "s3cret"); ck("same code after a restart", await until(func(): return o3 == [C]))
	var h4 = mk(); h3.failed.connect(func(w): o3.append(w)); var o5 := []; h4.opened.connect(func(c): o5.append(c)); h4.host(C, "s3cret"); ck("the owner can take over a line that hangs", await until(func(): return o5 == [C] and o3.size() == 2))
	var r = mk(); var o4 := []; r.opened.connect(func(c): o4.append(c)); r.host(); ck("random code", await until(func(): return o4.size() == 1 and o4[0].length() == 5))
	f.clear(); var o6 := []; h4.opened.connect(func(c): o6.append(c)); h4.move(OS.get_environment("TT_SIGNAL_URL").replace("127.0.0.1", "localhost")); ck("moves to a new address, same code", await until(func(): return o6 == [C]))
	f.clear(); g5.join("no!"); ck("bad code: %s" % [f], f.size() == 1)
	f.clear(); g5.join("N" + C); ck("nobody there: %s" % [f], await until(func(): return f.size() == 1 and f[0].begins_with("Nobody")))
	g5.service = "ws://127.0.0.1:1"; f.clear(); g5.join(C); ck("service down: %s" % [f], await until(func(): return f.size() == 1, 15))
	print("[bot] RESULT room ", "PASS" if bad == 0 else "FAIL(%d)" % bad); quit(bad)
