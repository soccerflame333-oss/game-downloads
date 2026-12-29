# Join code service

A small Cloudflare Worker that introduces a guest to a host by join code. The games then connect to each other, and nothing of the game passes through here. Its address goes in `net.signal` in `games.json`, as `wss://...`, and every game picks it up from there.

`npm i && npx wrangler deploy` puts it online. The free plan is enough, and it stops at its daily limit instead of billing.

A game opens a WebSocket to `/room/<prefix><code>` and sends JSON:

- `{"t":"host","secret":""}` or `{"t":"join"}` first. The answer is `{"t":"open"}`, or `{"t":"no","why":"taken|nobody|full|replaced|bad"}` and the line closes.
- `{"t":"note","k":"offer","d":{...}}` from a guest goes to the host with `"from"`. A host adds `"to"`.
- `ping` gets `pong`.
