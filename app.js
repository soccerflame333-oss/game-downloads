{
const BASE = './'
const FILES = 'https://github.com/soccerflame333-oss/game-downloads/releases/download/'
const el = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids); return e }
const list = (tag, items) => el(tag, {}, ...items.map(t => el('li', { textContent: t })))
const size = b => b > 0 ? `${Math.round(b / 1e6)} MB` : ''
const day = d => { const p = /^(\d+)-(\d+)-(\d+)$/.exec(d || ''); return p ? new Date(+p[1], p[2] - 1, +p[3]).toLocaleDateString(undefined, { month: 'long', day: 'numeric', year: 'numeric' }) : '' }
const img = (g, i, first) => el('img', { src: BASE + g.pics[i], alt: (g.alts || [])[i] || '', loading: first ? 'eager' : 'lazy', decoding: 'async' })

function show(g, n) {
  const ready = typeof g.url === 'string' && g.url.startsWith(FILES)
  const facts = [g.players, 'Windows', ready && size(g.bytes), ready && `version ${g.version}`, ready && day(g.date) && `updated ${day(g.date)}`].filter(Boolean).join(', ')
  const button = ready ? el('a', { className: 'btn', href: g.url, textContent: `Download ${g.title}` }) : el('span', { className: 'btn off', textContent: 'Coming soon' })
  const hero = el('div', { className: 'hero' })
  if (g.pics?.length) hero.append(img(g, 0, n === 0))
  hero.append(el('div', { className: 'words' }, el(n ? 'h2' : 'h1', { textContent: g.title }), el('p', { textContent: g.line }), el('div', { className: 'get' }, button, el('span', { textContent: facts }))))
  const more = el('div', { className: 'more' })
  if (g.pics?.length > 1) more.append(el('div', { className: 'shots' }, ...g.pics.slice(1).map((_, i) => img(g, i + 1))))
  const how = el('div', { className: 'how' })
  how.append(el('div', {}, el('h3', { textContent: 'Get playing' }), list('ol', ['Download the zip and unzip the whole folder.', `Open ${g.run}.`, ...(g.join || [])])))
  if (g.controls?.length) how.append(el('div', {}, el('h3', { textContent: 'Controls' }), el('dl', {}, ...g.controls.flatMap(([k, v]) => [el('dt', { textContent: k }), el('dd', { textContent: v })]))))
  how.append(el('div', {}, el('h3', { textContent: 'Good to know' }), ...(g.more ? [el('p', { textContent: g.more, style: 'margin-bottom:12px' })] : []), list('ul', g.tips || [])))
  more.append(how); if (g.note) more.append(el('p', { className: 'note', textContent: g.note }))
  document.getElementById('nav').append(el('a', { href: `#${g.id}`, textContent: g.title }))
  return el('section', { id: g.id }, hero, more)
}

fetch(BASE + 'games.json', { cache: 'no-cache' }).then(r => { if (!r.ok) throw Error(r.status); return r.json() })
  .then(d => { document.getElementById('top').replaceChildren(...d.games.map(show)); if (location.hash.length > 1) document.getElementById(location.hash.slice(1))?.scrollIntoView() })
  .catch(() => { document.getElementById('wait').textContent = "The game list didn't load. Refresh the page in a minute." })
}
