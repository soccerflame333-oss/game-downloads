{
// the newest list lives with the game files, so an update never needs a new upload of this site. The copy next to this page is the backup
let BASE = 'https://raw.githubusercontent.com/soccerflame333-oss/game-downloads/main/'
const FILES = 'https://github.com/soccerflame333-oss/game-downloads/releases/download/'
const el = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids); return e }
const list = (tag, items) => el(tag, {}, ...items.map(t => el('li', { textContent: t })))
const size = b => b > 0 ? `${Math.round(b / 1e6)} MB` : ''
const day = d => { const p = /^(\d+)-(\d+)-(\d+)$/.exec(d || ''); return p ? new Date(+p[1], p[2] - 1, +p[3]).toLocaleDateString(undefined, { month: 'long', day: 'numeric', year: 'numeric' }) : '' }
const img = (g, i, first) => { const e = el('img', { alt: (g.alts || [])[i] || '', loading: first ? 'eager' : 'lazy', decoding: 'async' }); if (BASE !== './') e.addEventListener('error', () => { e.src = './' + g.pics[i] }, { once: true }); e.src = BASE + g.pics[i]; return e }

// "play" is a folder of this site, or a full https address. "url" is a zip in the GitHub releases. Neither one: coming soon
const plays = g => typeof g.play === 'string' && /^(play\/[a-z0-9-]+\/|https:\/\/.+)$/.test(g.play)
const zips = g => typeof g.url === 'string' && g.url.startsWith(FILES)
const button = g => plays(g) ? el('a', { className: 'btn', href: g.play, textContent: 'Play now' }) : zips(g) ? el('a', { className: 'btn', href: g.url, textContent: 'Download, try early' }) : el('span', { className: 'btn off', textContent: 'Coming soon' })

function pc(g, n) {
  const facts = [g.players, plays(g) || 'play' in g ? 'Runs in your browser' : 'Windows', zips(g) && size(g.bytes), zips(g) && g.version && `version ${g.version}`, zips(g) && day(g.date) && `updated ${day(g.date)}`].filter(Boolean).join(', ')
  const hero = el('div', { className: g.pics?.length ? 'hero' : 'hero bare' })
  if (g.pics?.length) hero.append(img(g, 0, n === 0))
  hero.append(el('div', { className: 'words' }, el('h3', { textContent: g.title }), ...(g.by ? [el('p', { className: 'by', textContent: g.by })] : []), el('p', { textContent: g.line }), el('div', { className: 'get' }, button(g), el('span', { textContent: facts }))))
  const more = el('div', { className: 'more' })
  if (g.pics?.length > 1) more.append(el('div', { className: 'shots' }, ...g.pics.slice(1).map((_, i) => img(g, i + 1))))
  if (g.more) more.append(el('p', { className: 'about', textContent: g.more }))
  const steps = [...(g.run ? ['Download the zip and unzip the whole folder.', `Open ${g.run}.`] : []), ...(g.join || [])], how = el('div', { className: 'how' })
  if (steps.length) how.append(el('div', {}, el('h4', { textContent: 'Get playing' }), list('ol', steps)))
  if (g.controls?.length) how.append(el('div', {}, el('h4', { textContent: 'Controls' }), el('dl', {}, ...g.controls.flatMap(([k, v]) => [el('dt', { textContent: k }), el('dd', { textContent: v })]))))
  if (g.tips?.length) how.append(el('div', {}, el('h4', { textContent: 'Good to know' }), list('ul', g.tips)))
  if (how.children.length) more.append(el('details', {}, el('summary', { textContent: 'How to play' }), how))
  if (g.note) more.append(el('p', { className: 'note', textContent: g.note }))
  return el('article', { id: g.id }, hero, more)
}
const phone = g => el('article', { id: g.id, className: 'card' }, ...(g.pics?.length ? [img(g, 0)] : []), el('div', {}, el('h3', { textContent: g.title }), el('p', { textContent: g.line }), el('p', { className: 'who', textContent: g.players || '' }), button(g)))

function build(games) {
  const on = games.filter(g => g.on === 'phone'), off = games.filter(g => g.on !== 'phone')
  return [
    el('section', { id: 'pc' }, el('div', { className: 'kind' }, el('h2', { textContent: 'PC games' })), ...off.map(pc)),
    el('section', { id: 'phone' }, el('div', { className: 'kind' }, el('h2', { textContent: 'Phone games' }), el('p', { textContent: on.length ? 'Nothing to install. They open in your browser, and they work on a computer too.' : 'Coming soon.' })), el('div', { className: 'cards' }, ...on.map(phone)))
  ]
}

const load = () => fetch(BASE + 'games.json', { cache: 'no-cache', signal: AbortSignal.timeout(8000) }).then(r => { if (!r.ok) throw Error(r.status); return r.json() })
load().catch(() => { BASE = './'; return load() })
  .then(d => { document.getElementById('games').replaceChildren(...build(d.games)); if (location.hash.length > 1) document.getElementById(location.hash.slice(1))?.scrollIntoView() })
  .catch(() => { document.getElementById('wait').textContent = "The game list didn't load. Refresh the page in a minute." })
}
