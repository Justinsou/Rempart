// Maquettes Immerseal : Nimbus, icônes, barre d'état et onglets, posés au chargement.
// Nimbus reprend la géométrie de Sources/Rempart/Mascot/NimbusArt.swift (espace 104 × 104).

const LOBES = [[52,53,22],[27,57,15],[37,40,16],[56,35,19],[73,44,15],[78,60,14],[66,68,14],[47,69,15],[31,68,13]];
const PEARL = {
  calm: ['#E9D5FF','#FF9CF3','#6FC3FF','#9DFCE0'],
  pause: ['#FFF1B8','#FF9E7A','#FF6FAE','#FFD25E'],
  waiting: ['#D6FFF2','#5EE7D0','#5A9DFF','#C4A5FF'],
  blocked: ['#FFD6E8','#FF5D9E','#8E5BFF','#FF9A7A'],
  broken: ['#E6E6EE','#A9A9C0','#7C829C','#C9BFD0'],
};
const SPOTS = [[30,34],[76,36],[70,78],[26,74]];
let uid = 0;

function pill(cx, cy, w, h, deg = 0) {
  return `<rect x="${cx - w/2}" y="${cy - h/2}" width="${w}" height="${h}" rx="${Math.min(w,h)/2}" transform="rotate(${deg} ${cx} ${cy})"/>`;
}
function face(mood) {
  switch (mood) {
    case 'pause': return `<g fill="none" stroke="#14103A" stroke-width="3.8" stroke-linecap="round"><path d="M36 57Q41.5 49 47 57"/><path d="M58 57Q63.5 49 69 57"/></g>`;
    case 'waiting': return `<g fill="#14103A">${pill(42,53,8,17)}${pill(63,53,8,17)}</g>`;
    case 'blocked': return `<g fill="#14103A">${pill(42,56,8,13,-62)}${pill(63,56,8,13,62)}</g>`;
    case 'broken': return `<g fill="#14103A">${pill(41,52,9,18)}<circle cx="64" cy="56" r="4"/></g>`;
    default: return `<g stroke="#14103A" stroke-width="3.6" stroke-linecap="round"><path d="M36 55H47"/><path d="M58 55H69"/></g>`;
  }
}
function nimbus(mood = 'calm', faceless = false) {
  const id = 'n' + (++uid), c = PEARL[mood] || PEARL.calm;
  const circles = LOBES.map(([x,y,r]) => `<circle cx="${x}" cy="${y}" r="${r}"/>`).join('');
  const grads = [40, 24].flatMap((r, k) => SPOTS.map(([x,y], i) =>
    `<radialGradient id="${id}g${k}${i}" cx="${x}" cy="${y}" r="${r}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="${c[i]}"/><stop offset="1" stop-color="${c[i]}" stop-opacity="0"/></radialGradient>`)).join('');
  const fills = [0,1].flatMap(k => SPOTS.map((_, i) => `<rect x="-30" y="-30" width="164" height="164" fill="url(#${id}g${k}${i})"/>`)).join('');
  return `<svg viewBox="0 0 104 104" aria-hidden="true"><defs>${grads}
    <radialGradient id="${id}h" cx="42" cy="30" r="20" gradientUnits="userSpaceOnUse" gradientTransform="translate(0 30) scale(1 .55) translate(0 -30)"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>
    <clipPath id="${id}c">${circles}</clipPath>
    <filter id="${id}f" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="4.5"/></filter></defs>
    <g fill="${c[1]}" opacity=".7" filter="url(#${id}f)">${circles}</g>
    <g clip-path="url(#${id}c)"><rect x="-30" y="-30" width="164" height="164" fill="${mood === 'broken' ? '#55566E' : '#3A2870'}"/>${fills}<rect x="0" y="0" width="104" height="104" fill="url(#${id}h)"/></g>
    ${faceless ? '' : face(mood)}</svg>`;
}

// Icônes au trait, dans l'esprit des SF Symbols.
const P = (d, extra = '') => `<path d="${d}" ${extra}/>`;
const ICONS = {
  cloud: P('M7 18h10a4 4 0 0 0 .6-7.96A6 6 0 0 0 6.1 9.5 4.3 4.3 0 0 0 7 18z', 'fill="currentColor" stroke="none"'),
  lock: '<rect x="5" y="10.5" width="14" height="10" rx="2.5" fill="currentColor" stroke="none"/>' + P('M8 10.5V8a4 4 0 0 1 8 0v2.5'),
  unlock: '<rect x="5" y="10.5" width="14" height="10" rx="2.5" fill="currentColor" stroke="none"/>' + P('M8 10.5V8a4 4 0 0 1 7.6-1.7'),
  hourglass: P('M7 3h10M7 21h10M8 3c0 5 8 5 8 9s-8 4-8 9M16 3c0 5-8 5-8 9s8 4 8 9'),
  people: '<circle cx="9" cy="8" r="3.2" fill="currentColor" stroke="none"/><circle cx="16.5" cy="9" r="2.6" fill="currentColor" stroke="none"/>' + P('M3.5 19c.6-3.6 3-5.4 5.5-5.4s4.9 1.8 5.5 5.4z', 'fill="currentColor" stroke="none"') + P('M15 13.6c2.6-.3 4.8 1.2 5.4 4.4h-4.6', 'fill="currentColor" stroke="none"'),
  gear: '<circle cx="12" cy="12" r="3"/>' + P('M12 2.8v2.4M12 18.8v2.4M2.8 12h2.4M18.8 12h2.4M5.5 5.5l1.7 1.7M16.8 16.8l1.7 1.7M5.5 18.5l1.7-1.7M16.8 7.2l1.7-1.7'),
  heart: P('M12 20s-7.5-4.4-7.5-10A4.3 4.3 0 0 1 12 7.4 4.3 4.3 0 0 1 19.5 10c0 5.6-7.5 10-7.5 10z', 'fill="currentColor" stroke="none"'),
  chevron: P('M9 5l7 7-7 7'),
  back: P('M15 5l-7 7 7 7'),
  down: P('M6 9l6 6 6-6'),
  plus: P('M12 5v14M5 12h14'),
  close: P('M6 6l12 12M18 6L6 18'),
  check: P('M5 12.5l4.5 4.5L19 7.5'),
  apple: P('M16.4 12.6c0-2.4 2-3.5 2-3.6-1.1-1.6-2.8-1.8-3.4-1.8-1.4-.2-2.8.8-3.5.8-.7 0-1.8-.8-3-.8-1.5 0-3 .9-3.8 2.3-1.6 2.8-.4 7 1.2 9.3.8 1.1 1.7 2.4 2.9 2.3 1.2 0 1.6-.7 3-.7s1.8.7 3 .7c1.2 0 2-1.1 2.8-2.3.9-1.3 1.2-2.5 1.2-2.6 0 0-2.4-.9-2.4-3.6zM14.1 5.6c.6-.8 1.1-1.9 1-3-.9 0-2.1.6-2.7 1.4-.6.7-1.1 1.8-1 2.9 1 .1 2.1-.5 2.7-1.3z', 'fill="currentColor" stroke="none"'),
  google: '<path d="M21.6 12.2c0-.7-.1-1.4-.2-2H12v3.8h5.4a4.6 4.6 0 0 1-2 3v2.5h3.2c1.9-1.7 3-4.3 3-7.3z" fill="#4285F4" stroke="none"/><path d="M12 22c2.7 0 5-.9 6.6-2.4l-3.2-2.5c-.9.6-2 1-3.4 1-2.6 0-4.8-1.8-5.6-4.1H3.1v2.6A10 10 0 0 0 12 22z" fill="#34A853" stroke="none"/><path d="M6.4 14a6 6 0 0 1 0-3.9V7.5H3.1a10 10 0 0 0 0 9z" fill="#FBBC05" stroke="none"/><path d="M12 5.9c1.5 0 2.8.5 3.8 1.5l2.9-2.8A10 10 0 0 0 3.1 7.5l3.3 2.6C7.2 7.7 9.4 5.9 12 5.9z" fill="#EA4335" stroke="none"/>',
  mail: '<rect x="3" y="5.5" width="18" height="13" rx="2.5"/>' + P('M4 7l8 6 8-6'),
  shield: P('M12 3l7 3v5.5c0 4.5-3 8-7 9.5-4-1.5-7-5-7-9.5V6z', 'fill="currentColor" stroke="none"'),
  shieldok: P('M12 3l7 3v5.5c0 4.5-3 8-7 9.5-4-1.5-7-5-7-9.5V6z') + P('M8.5 12l2.4 2.4 4.6-4.8'),
  bell: P('M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 1.5h-15zM10 20.5a2 2 0 0 0 4 0'),
  laptop: '<rect x="4.5" y="5" width="15" height="10.5" rx="1.5"/>' + P('M2.5 19h19'),
  phone: '<rect x="7" y="2.5" width="10" height="19" rx="2.5"/>' + P('M11 18.5h2'),
  person: '<circle cx="12" cy="8.5" r="3.6" fill="currentColor" stroke="none"/>' + P('M5 20c.8-4 3.6-6 7-6s6.2 2 7 6z', 'fill="currentColor" stroke="none"'),
  share: P('M12 3v12M7.5 7.5L12 3l4.5 4.5M6 11H5v9.5h14V11h-1'),
  send: P('M4 12l16-8-6 17-3-7z', 'fill="currentColor" stroke="none"'),
  search: '<circle cx="10.5" cy="10.5" r="6"/>' + P('M15 15l5 5'),
  info: '<circle cx="12" cy="12" r="9"/>' + P('M12 11v6M12 7.5v.5'),
  question: '<circle cx="12" cy="12" r="9"/>' + P('M9.6 9.5a2.5 2.5 0 0 1 4.8.9c0 1.7-2.4 2-2.4 3.6M12 17v.4'),
  doc: P('M7 3h7l4 4v14H7zM14 3v4h4'),
  qr: '<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/>' + P('M14 14h2v2h-2zM18 18h2v2h-2zM14 18v2M18 14h2'),
  camera: P('M4 8h3l2-2.5h6L17 8h3v11H4z') + '<circle cx="12" cy="13" r="3.5"/>',
  sparkle: P('M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z', 'fill="currentColor" stroke="none"'),
  clock: '<circle cx="12" cy="12" r="9"/>' + P('M12 7v5l3 2'),
  grip: P('M5 9h14M5 15h14'),
  eye: P('M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z') + '<circle cx="12" cy="12" r="3"/>',
  globe: '<circle cx="12" cy="12" r="9"/>' + P('M3 12h18M12 3c2.5 2.5 3.5 5.5 3.5 9s-1 6.5-3.5 9c-2.5-2.5-3.5-5.5-3.5-9s1-6.5 3.5-9z'),
  grid: '<rect x="4" y="4" width="7" height="7" rx="2"/><rect x="13" y="4" width="7" height="7" rx="2"/><rect x="4" y="13" width="7" height="7" rx="2"/><rect x="13" y="13" width="7" height="7" rx="2"/>',
  leaf: P('M5 19C5 10 10 5 20 4c0 10-5 15-14 15zM5 19l8-8'),
  wifi: P('M2 9a15 15 0 0 1 20 0M5.5 12.5a10 10 0 0 1 13 0M9 16a5 5 0 0 1 6 0') + '<circle cx="12" cy="19" r="1" fill="currentColor"/>',
  battery: '<rect x="2.5" y="7" width="18" height="10" rx="3"/><rect x="4.5" y="9" width="13" height="6" rx="1.5" fill="currentColor" stroke="none"/>' + P('M22 10.5v3'),
  signal: P('M4 18v-2M8.5 18v-5M13 18v-8M17.5 18V7', 'stroke-width="2.6"'),
  logout: P('M14 4H6v16h8M10 12h10M16.5 8.5L20 12l-3.5 3.5'),
  trash: P('M4 7h16M9 7V4.5h6V7M6.5 7l1 13h9l1-13'),
  calendar: '<rect x="3.5" y="5" width="17" height="15" rx="2.5"/>' + P('M3.5 10h17M8 3v4M16 3v4'),
  star: P('M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8L12 16.9l-5.2 2.7 1-5.8-4.3-4.1 5.9-.9z', 'fill="currentColor" stroke="none"'),
  bolt: P('M13 3L5 13.5h6L10 21l8-10.5h-6z', 'fill="currentColor" stroke="none"'),
  hand: P('M8 13V6.5a1.5 1.5 0 0 1 3 0V12M11 11V5a1.5 1.5 0 0 1 3 0v6M14 11V6.5a1.5 1.5 0 0 1 3 0V14c0 4-2.5 7-6 7-2.5 0-4-1.2-5.5-3.6L3.8 14a1.5 1.5 0 0 1 2.5-1.6L8 15'),
  pencil: P('M4 20l1-4L16 5l3 3L8 19zM14 7l3 3'),
};

// Icônes de réglages, au trait de Lucide (licence ISC). Dans l'app : les SF Symbols équivalents.
Object.assign(ICONS, {
  bell2: P('M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9') + P('M10.3 21a1.94 1.94 0 0 0 3.4 0'),
  users: '<circle cx="9" cy="7" r="4"/>' + P('M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75'),
  shieldcheck: P('M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z') + P('M9 12l2 2 4-4'),
  laptop2: P('M20 16V7a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v9m16 0H4m16 0 1.28 2.55a1 1 0 0 1-.9 1.45H3.62a1 1 0 0 1-.9-1.45L4 16'),
  devices: P('M18 8V6a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2v7a2 2 0 0 0 2 2h8M10 19v-4M7 19h5') + '<rect x="16" y="12" width="6" height="10" rx="2"/>',
  help: '<circle cx="12" cy="12" r="10"/>' + P('M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3M12 17h.01'),
  lock2: '<rect x="3" y="11" width="18" height="11" rx="2"/>' + P('M7 11V7a5 5 0 0 1 10 0v4'),
  heart2: P('M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7z'),
  link: P('M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71'),
  logout2: P('M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9'),
  hourglass2: P('M5 22h14M5 2h14M17 22v-4.17a2 2 0 0 0-.59-1.42L12 12l-4.41 4.41A2 2 0 0 0 7 17.83V22M7 2v4.17a2 2 0 0 0 .59 1.42L12 12l4.41-4.41A2 2 0 0 0 17 6.17V2'),
  x: P('M18 6L6 18M6 6l12 12'),
});


function icon(name, size = 22, sw = 1.8) {
  return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${sw}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[name] || ''}</svg>`;
}

const TABS = [['home','Accueil','cloud'],['blocks','Blocages','lock'],['pause','Pauses','hourglass'],['circle','Proches','people']];

function paint(root = document) {
  root.querySelectorAll('.phone').forEach(ph => {
    if (!ph.querySelector('.sb')) {
      const sb = document.createElement('div');
      sb.className = 'sb';
      sb.innerHTML = `<span>${ph.dataset.time || '9:41'}</span><span class="r">${icon('signal',17,1)}${icon('wifi',17,2)}${icon('battery',24,1.4)}</span>`;
      ph.prepend(sb);
    }
    if (!ph.querySelector('.home-ind')) ph.insertAdjacentHTML('beforeend', '<div class="home-ind"></div>');
  });
  root.querySelectorAll('[data-tabs]').forEach(t => {
    const on = t.dataset.tabs;
    const list = t.dataset.set === 'profil' ? [...TABS.slice(0,3), ['moi','Moi','person']]
      : t.dataset.set === 'cinq' ? [...TABS, ['moi','Moi','person']] : TABS;
    t.innerHTML = list.map(([k, l, i]) => `<span class="${k === on ? 'on' : ''}">${icon(i, 25)}${l}</span>`).join('');
  });
  root.querySelectorAll('i[data-ico]').forEach(el => {
    el.innerHTML = icon(el.dataset.ico, +(el.dataset.s || 22), +(el.dataset.w || 1.8));
  });
  root.querySelectorAll('.nimbus').forEach(el => {
    const s = el.dataset.s || 160;
    el.style.width = el.style.height = s + 'px';
    el.innerHTML = nimbus(el.dataset.mood || 'calm', 'faceless' in el.dataset);
  });
}
document.addEventListener('DOMContentLoaded', () => paint());
