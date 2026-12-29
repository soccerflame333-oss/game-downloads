extends SceneTree
# godot --headless -s res://tests/room_test.gd , with a PeerJS service at TT_SIGNAL_URL (ws://host:port).
# Run it against the real wss://0.peerjs.com too: a stand-in passes on anything, the real one drops whatever isn't genuine WebRTC.
# It uses real descriptions made by the WebRTC add-on, and a random code so runs don't get in each other's way.
const Room := preload("res://scripts/room.gd")
var bad := 0
var N := 6
var C := "T" + str(randi() % 900000 + 100000)
func ck(n: String, ok: bool) -> void: print("[bot] ", "ok   " if ok else "FAIL ", n); bad += int(not ok)
func mk() -> Node: var r = Room.new(); r.service = OS.get_environment("TT_SIGNAL_URL") + "/peerjs?key=peerjs"; r.prefix = "rt-"; root.add_child(r); return r
func until(f: Callable, s := 8.0) -> bool:
	var t := Time.get_ticks_msec() + s * 1000
	while not f.call() and Time.get_ticks_msec() < t: await process_frame
	return f.call()
func _initialize() -> void: go()
func go() -> void:
	await process_frame
	var pc := WebRTCPeerConnection.new(); pc.initialize(); pc.create_data_channel("x"); var made := [""]; pc.session_description_created.connect(func(_t, d): made[0] = d); pc.create_offer(); await until(func(): pc.poll(); return made[0] != ""); var sdp: String = made[0]; ck("a real description", sdp.begins_with("v=0"))
	var log := []; var h = mk(); h.opened.connect(func(c): log.append("host " + c)); h.note.connect(func(f, k, d): log.append([f, k, d]); h.send(f, "answer" if k == "offer" else "candidate", d))
	h.host(C.left(3) + "-" + C.substr(3).to_lower() + " ", "s3cret"); ck("fixed code", await until(func(): return "host " + C in log))
	var got := []; var gs := [mk(), mk()]
	for g in gs: g.note.connect(func(_f, k, d): got.append([g, k, d])); g.opened.connect(func(_c): g.send("", "offer", {"sdp": sdp, "extra": {"v": "7"}}); for i in range(1, N): g.send("", "candidate", {"candidate": "candidate:1 1 UDP 2114977791 192.0.2.2 %d typ host" % (5000 + i), "mid": "0", "index": 0})); g.join(C.to_lower())
	ck("both guests hear back", await until(func(): return got.size() == N * 2))
	for g in gs:
		var l := got.filter(func(x): return x[0] == g); ck("in order, unchanged", l.size() == N and l[0][1] == "answer" and l[0][2].sdp == sdp and range(1, N).all(func(i): return l[i][2].candidate.contains(" %d typ" % (5000 + i))))
	ck("the offer brings its extra", log.any(func(l): return l is Array and l[1] == "offer" and l[2].get("extra", {}).get("v") == "7"))
	var ids := {}; for l in log: if l is Array: ids[l[0]] = 1
	ck("host tells guests apart", ids.size() == 2)
	var h2 = mk(); var o := []; h2.opened.connect(func(c): o.append(c)); h2.waiting.connect(func(w): o.append(w)); h2.host(C, "wrong")
	await until(func(): return o.size() > 0); ck("another machine can't take a code in use: %s" % [o], o.size() and not C in o); h2.close()
	h.queue_free(); await create_timer(.3).timeout; var h3 = mk(); var o3 := []; h3.opened.connect(func(c): o3.append(c)); h3.host(C, "s3cret"); ck("same code after a restart", await until(func(): return o3 == [C]))
	var r = mk(); var o4 := []; r.opened.connect(func(c): o4.append(c)); r.host(); ck("random code", await until(func(): return o4.size() == 1 and o4[0].length() == 5))
	var f := []; var g3 = mk(); g3.failed.connect(func(w): f.append(w)); g3.join("no!"); ck("bad code: %s" % [f], f.size() == 1)
	var g4 = mk(); g4.failed.connect(func(w): f.append(w)); g4.opened.connect(func(_c): g4.send("", "offer", {"sdp": sdp})); g4.join("N" + C); ck("nobody there: %s" % [f], await until(func(): return f.size() == 2, 20.0))
	print("[bot] RESULT room ", "PASS" if bad == 0 else "FAIL(%d)" % bad); quit(bad)
