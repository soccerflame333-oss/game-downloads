import { DurableObject } from "cloudflare:workers";

// Introduces a guest to a host by join code. It passes their small connection notes along and never sees the game itself.
// One object per code. Everything is kept on the sockets, so a waiting host costs nothing while it's quiet.
const MAX_NOTE = 16 * 1024, MAX_NOTES = 120, MAX_GUESTS = 10, KEEP_DAYS = 60;
const hash = async (t) => [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(t)))].map((b) => b.toString(16).padStart(2, "0")).join("");
const say = (ws, m) => { try { ws.send(JSON.stringify(m)); } catch { /* already gone */ } };
const no = (ws, why) => { say(ws, { t: "no", why }); try { ws.close(1000, why); } catch { /* already gone */ } };

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }
  all(role) { return this.ctx.getWebSockets().filter((w) => w.readyState === 1 && w.deserializeAttachment()?.role === role); }

  async fetch() {
    if (this.ctx.getWebSockets().length >= MAX_GUESTS + 4) return new Response("Full.", { status: 503 });
    const [mine, theirs] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(theirs); theirs.serializeAttachment({ role: "new" });
    return new Response(null, { status: 101, webSocket: mine });
  }

  async webSocketMessage(ws, text) {
    const me = ws.deserializeAttachment();
    if (typeof text !== "string" || text.length > MAX_NOTE) return no(ws, "bad");
    let m; try { m = JSON.parse(text); } catch { return no(ws, "bad"); }
    if (me.role === "new" && m?.t === "host") return this.host(ws, typeof m.secret === "string" ? m.secret.slice(0, 200) : "");
    if (me.role === "new" && m?.t === "join") return this.join(ws);
    if (me.role === "new" || m?.t !== "note" || typeof m.k !== "string" || m.k.length > 20) return no(ws, "bad");
    if (me.role === "host") {
      const to = this.all("guest").find((w) => w.deserializeAttachment().id === m.to);
      if (to) say(to, { t: "note", k: m.k, d: m.d });
      return;
    }
    if (++me.n > MAX_NOTES) return no(ws, "bad");
    ws.serializeAttachment(me);
    const [host] = this.all("host");
    if (host) say(host, { t: "note", from: me.id, k: m.k, d: m.d }); else no(ws, "nobody");
  }

  // a host with a secret owns its code: only that secret can open it again, until it hasn't been used for KEEP_DAYS
  async host(ws, secret) {
    const kept = await this.ctx.storage.get("owner"), mine = secret ? await hash(secret) : "";
    if (kept && kept !== mine) return no(ws, "taken");
    const old = this.all("host");
    if (old.length && !kept) return no(ws, "taken");
    ws.serializeAttachment({ role: "host" });
    for (const w of old) no(w, "replaced");
    if (mine) { await this.ctx.storage.put("owner", mine); await this.ctx.storage.setAlarm(Date.now() + KEEP_DAYS * 864e5); }
    say(ws, { t: "open" });
  }
  join(ws) {
    if (!this.all("host").length) return no(ws, "nobody");
    if (this.all("guest").length >= MAX_GUESTS) return no(ws, "full");
    ws.serializeAttachment({ role: "guest", id: crypto.randomUUID().slice(0, 12), n: 0 });
    say(ws, { t: "open" });
  }
  async alarm() { if (this.all("host").length) await this.ctx.storage.setAlarm(Date.now() + KEEP_DAYS * 864e5); else await this.ctx.storage.deleteAll(); }

  webSocketClose(ws) { this.gone(ws); }
  webSocketError(ws) { this.gone(ws); }
  gone(ws) {
    const was = ws.deserializeAttachment()?.role;
    ws.serializeAttachment({ role: "gone" });
    try { ws.close(1000); } catch { /* already closed */ }
    if (was === "host" && !this.all("host").length) for (const w of this.all("guest")) no(w, "nobody");
  }
}

export default {
  async fetch(req, env) {
    const m = /^\/room\/([A-Za-z0-9-]{4,60})$/.exec(new URL(req.url).pathname);
    if (!m) return new Response("Join codes for our games. Nothing to see here.\n", { status: m === null && new URL(req.url).pathname === "/" ? 200 : 404 });
    if (req.headers.get("upgrade") !== "websocket") return new Response("Games only.\n", { status: 426 });
    return env.ROOM.get(env.ROOM.idFromName(m[1])).fetch(req);
  },
};
