# Join codes for any of the games

Two Godot scripts (4.7 or newer, GDScript only). Copy them as they are.

- `room.gd` (`GameRoom`) finds a game by its join code and passes the offer, answer and candidates between host and guests, in order.
- `link.gd` (`GameLink`) reads `games.json`, gets the STUN/TURN list, and can hide a server's home address.

```gdscript
var link := GameLink.new(); add_child(link); link.look("my-game-id")      # when the menu opens
await link.again(); await link.ready_ice()                                 # before every host or join
var room := GameRoom.new(); add_child(room)
room.service = link.signaling(); room.prefix = "mygame1-"   # change the prefix when versions can't play together

# host                                        # guest
room.host()                                   room.join("AB2CD")
room.host("PLAYTEST", secret)  # fixed code   # on opened: create the offer, then room.send("", "offer", {...})
# on note(from, kind, data): from is the guest

pc.initialize(link.ice)                       # {"iceServers": [{urls, username, credential}]}
```

`failed(why)` carries a sentence you can show the player. `waiting(why)` is the host retrying by itself.
A fixed code needs a secret: any long text kept on that machine. With it the server gets its code back after a restart, and nobody else can open that code while it's off, for 60 days after it was last opened. So back the secret up: without it the code is locked for that long.
A host that stays up for hours should call `link.ready_ice()` now and then. It only fetches when the access is over 6 hours old.

**Always-on worlds:** set `link.hide_home = true`, and don't open the world while `link.has_relay` is false. Then pass everything through:
send `link.out(sdp)` and `link.out(candidate)`; skip candidates where `link.may_send(c)` is false; use `link.take(sdp)` on what arrives, and skip arriving candidates where `link.may_take(c)` is false.

A game that stays open for hours should call `link.look(id)` every ten minutes or so, then `room.move(link.signaling())`. If the service has moved, a waiting host follows it with the same code.

For tests, `TT_LIST_URL`, `TT_RELAY_URL` and `TT_SIGNAL_URL` point at test copies. Run the service from `codes/` with `npx wrangler dev --port 9000`, then `room_test.gd` with `TT_SIGNAL_URL=ws://127.0.0.1:9000`. Local runs remember who owns a code in `.wrangler/state`.
