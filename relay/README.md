# Relay access

A small Cloudflare Worker. `GET /relay` answers `{"format":1,"relay":true,"ttl":seconds,"iceServers":[...],"nets":[...]}`, or `"relay":false` with only STUN when it isn't set up, is over its daily limit, or Cloudflare doesn't answer. Never an error page, so games always have something to try.

It needs two secrets, `TURN_KEY_ID` and `TURN_KEY_SECRET`. They are set in Cloudflare and never go in this repository or `games.json`. Once it's up, its address goes in `net.relay` in `games.json`, and every game picks it up without an update.
