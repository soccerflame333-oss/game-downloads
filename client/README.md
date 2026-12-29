# Join codes for any of the games

Two Godot scripts (4.7 or newer, GDScript only). Copy them as they are.

- `room.gd` (`GameRoom`) finds a game by its join code and passes the offer, answer and candidates between host and guests, in order.
- `link.gd` (`GameLink`) reads `games.json`, gets the STUN/TURN list, and can hide a server's home address.

```gdscript
var link := GameLink.new(); add_child(link); link.look("my-game-id")      # when the menu opens
await link.ready_ice()                                                     # before every host or join
var room := GameRoom.new(); add_child(room)
room.service = link.signaling(GameRoom.PEERJS); room.prefix = "mygame1-"   # change the prefix when versions can't play together

# host                                        # guest
room.host()                                   room.join("AB2CD")
room.host("PLAYTEST", secret)  # fixed code   # on opened: create the offer, then room.send("", "offer", {"sdp": sdp})
# on note(from, kind, data): from is the guest

pc.initialize(link.ice)                       # {"iceServers": [{urls, username, credential}]}
```

Notes have a fixed shape, because the public service drops anything that isn't real WebRTC:
`"offer"` and `"answer"` carry `{"sdp": text}`, `"candidate"` carries `{"candidate": text, "mid": text, "index": number}`. An offer can also carry `"extra": {...}`, for example the game's version.

`failed(why)` carries a sentence you can show the player. `waiting(why)` is the host retrying by itself.
A fixed code needs a secret: any long text kept on that machine. With it the server takes its code back after a restart. The code isn't reserved while the server is off.
A host that stays up for hours should call `link.ready_ice()` now and then. It only fetches when the access is over 6 hours old.

**Always-on worlds:** set `link.hide_home = true`, and don't open the world while `link.has_relay` is false. Then pass everything through:
send `link.out(sdp)` and `link.out(candidate)`; skip candidates where `link.may_send(c)` is false; use `link.take(sdp)` on what arrives, and skip arriving candidates where `link.may_take(c)` is false.

`TT_LIST_URL`, `TT_RELAY_URL` point both at test copies. `room_test.gd` checks the room against a PeerJS service at `TT_SIGNAL_URL`. Run it against the real `wss://0.peerjs.com` as well as a stand-in: a stand-in passes on anything.
