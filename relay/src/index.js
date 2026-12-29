import { DurableObject } from "cloudflare:workers";

// Hands a game short-lived access to the relay, so friends can connect from any home network.
// The relay key stays here as a secret. Games only ever get access that runs out by itself.
const DIRECT = [{ urls: ["stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"] }];
const HOURS = 12;
const PER_DAY = 300;   // all players together. Keeps a stranger from using up the free relay traffic
const PER_HOME = 40;   // one home address
// where relay addresses live, so an always-on world can refuse to talk to anything else
const NETS = ["104.16.0.0/12", "141.101.64.0/18", "162.158.0.0/15", "172.64.0.0/13", "188.114.96.0/20"];

const reply = (iceServers, relay, why) => Response.json(
  { format: 1, relay, ttl: relay ? HOURS * 3600 : 0, iceServers, ...(relay ? { nets: NETS } : {}), ...(why ? { why } : {}) },
  { headers: { "cache-control": "no-store" } });

export class Counter extends DurableObject {
  // true if this one is still allowed today. Yesterday's counts are thrown away
  async take(home) {
    const day = new Date().toISOString().slice(0, 10), kv = this.ctx.storage;
    if ((await kv.get("day")) !== day) { await kv.deleteAll(); await kv.put("day", day); }
    const all = (await kv.get("all")) ?? 0, mine = (await kv.get("h:" + home)) ?? 0;
    if (all >= PER_DAY || mine >= PER_HOME) return false;
    await kv.put({ all: all + 1, ["h:" + home]: mine + 1 });
    return true;
  }
}

export default {
  async fetch(req, env) {
    if (req.method !== "GET" || new URL(req.url).pathname !== "/relay") return new Response("Nothing here.", { status: 404 });
    if (!env.TURN_KEY_ID || !env.TURN_KEY_SECRET) return reply(DIRECT, false, "not set up yet");
    try {
      const home = req.headers.get("cf-connecting-ip") ?? "?";
      if (!await env.COUNTER.get(env.COUNTER.idFromName("all")).take(home)) return reply(DIRECT, false, "daily limit reached");
      const r = await fetch(`${env.TURN_API ?? "https://rtc.live.cloudflare.com"}/v1/turn/keys/${env.TURN_KEY_ID.trim()}/credentials/generate-ice-servers`, {
        method: "POST", headers: { authorization: `Bearer ${env.TURN_KEY_SECRET.trim()}`, "content-type": "application/json" },
        body: JSON.stringify({ ttl: HOURS * 3600 }), signal: AbortSignal.timeout(4000),
      });
      if (!r.ok) throw new Error(`relay answered ${r.status}`);
      return reply((await r.json()).iceServers, true);
    } catch (e) {
      console.error(String(e));
      return reply(DIRECT, false, "relay unavailable");
    }
  },
};
