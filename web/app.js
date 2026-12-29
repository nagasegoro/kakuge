const $ = (q, e = document) => e.querySelector(q)
const post = (name, data = {}) => typeof GetParentResourceName === 'function' && fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data) }).catch(() => {})
const game = $('#game'), call = $('#call'), menu = $('#menu'), guide = $('#guide')
const sides = [$('.side.left'), $('.side.right')], combos = [$('.combo.left'), $('.combo.right')]

// ---- 文(Config.Locale)
const TEXTS = {
  ja: { left: '左へ', right: '右へ', up: 'ジャンプ', down: 'しゃがむ', lp: '弱パンチ', hp: '強パンチ', lk: '弱キック', hk: '強キック', throw: '投げ', fwd: '前', back: '後ろ', or: 'か', arts: '必殺技', none: 'なし(使ってくる NPC に勝つと覚える)', leave: '観戦をやめる',
    move: '移動・後ろで防御', punch: 'パンチ 弱・強', kick: 'キック 弱・強', esc: '設定・降参', go: 'つづける', reset: 'キーを最初に戻す', quit: '降参して終わる', press: '新しいキーを押す', help: '↑↓ で選び、Enter で決定。この間も試合は進みます', wait: '通信を待っています…',
    cast: ['飛び道具', ''], upper: ['跳び頭突き', ''], flurry: ['連続蹴り', '(連打で伸びる)'], counter: ['当て身', '(攻撃を受けて返す)'], tackle: ['突進タックル', ''], slam: ['つかみ投げ', '(ガードを崩す)'], ground: ['地をはう衝撃波', '(しゃがみガードで防ぐ)'] },
  en: { left: 'Left', right: 'Right', up: 'Jump', down: 'Crouch', lp: 'Light punch', hp: 'Heavy punch', lk: 'Light kick', hk: 'Heavy kick', throw: 'Throw', fwd: 'forward', back: 'back', or: ' or ', arts: 'Special moves', none: 'None (beat an NPC who uses one to learn it)', leave: 'Stop watching',
    move: 'Move, back to block', punch: 'Punch light / heavy', kick: 'Kick light / heavy', esc: 'Settings / give up', go: 'Resume', reset: 'Reset keys', quit: 'Give up', press: 'Press a new key', help: 'Up / Down to choose, Enter to confirm. The match keeps running', wait: 'Waiting for the connection...',
    cast: ['Energy shot', ''], upper: ['Flying headbutt', ''], flurry: ['Flurry kicks', ' (mash to extend)'], counter: ['Counter', ' (turns a hit back)'], tackle: ['Rushing tackle', ''], slam: ['Command throw', ' (beats blocking)'], ground: ['Ground wave', ' (crouch to block)'] },
}
let T = TEXTS.ja
// ---- キー
const ACTIONS = [['left', 1], ['right', 2], ['up', 4], ['down', 8], ['lp', 16], ['hp', 32], ['lk', 64], ['hk', 128], ['throw', 80]]
const DEFAULTS = { left: 'KeyA', right: 'KeyD', up: 'KeyW', down: 'KeyS', lp: 'KeyU', hp: 'KeyI', lk: 'KeyJ', hk: 'KeyK', throw: 'KeyL' }
const EXTRA = { ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down', Space: 'up' }
let binds = { ...DEFAULTS }
try { const saved = JSON.parse(localStorage.getItem('kakuge') || '{}'); for (const a in DEFAULTS) if (saved[a]) binds[a] = saved[a] } catch {}
const SIGNS = { ArrowUp: '↑', ArrowDown: '↓', ArrowLeft: '←', ArrowRight: '→', Semicolon: ';', Quote: "'", Comma: ',', Period: '.', Slash: '/', Backslash: '\\', BracketLeft: '[', BracketRight: ']', Minus: '-', Equal: '=', Backquote: '`', ShiftLeft: '左Shift', ShiftRight: '右Shift', ControlLeft: '左Ctrl', ControlRight: '右Ctrl', AltLeft: '左Alt', AltRight: '右Alt', Numpad: 'テンキー' }
const label = c => SIGNS[c] || c.replace(/^Key|^Digit/, '').replace(/^Numpad/, 'Num ')
let playing = false, held = new Set(), sent = 0, cursor = 0, listening = false

const actionOf = code => Object.keys(binds).find(a => binds[a] === code) || (Object.values(binds).includes(code) ? null : EXTRA[code])
// ほかの動きで使っているボタンなら、入れ替える。入れ替えた相手の動きを返す
function assign(action, code) {
  const other = Object.keys(binds).find(a => a !== action && binds[a] === code)
  if (other) binds[other] = binds[action]
  binds[action] = code
  localStorage.setItem('kakuge', JSON.stringify(binds))
  return other
}
function resetBinds() { binds = { ...DEFAULTS }; localStorage.removeItem('kakuge') }
function push() {
  let bits = 0
  if (menu.hidden) for (const a of held) bits |= ACTIONS.find(x => x[0] === a)[1]
  if (bits !== sent) post('keys', { bits: sent = bits })
}
// 必殺技の出し方。「前」は相手のいるほう
let known = 127, watching = false
const result = (e, win, lose) => e.me === 0 ? (e.winner === 1 ? 'LEFT WINS' : 'RIGHT WINS') : e.winner === e.me ? win : lose
const ARTS = ['cast', 'upper', 'flurry', 'counter', 'tackle', 'slam', 'ground']
let inputs = {}
const arts = () => {
  const k = a => `<kbd>${label(binds[a])}</kbd>`, WORD = { down: () => k('down'), forward: () => `<kbd>${T.fwd}</kbd>`, back: () => `<kbd>${T.back}</kbd>`, punch: () => `${k('lp')}${T.or}${k('hp')}`, kick: () => `${k('lk')}${T.or}${k('hk')}`, throw: () => k('throw') }
  const list = ARTS.filter((a, i) => known & 1 << i && inputs[a]).map(a => `<span>${T[a][0]} ${inputs[a].map(w => WORD[w]()).join('→')}${T[a][1]}</span>`).join('')
  return `<b>${T.arts}</b>${list || `<span>${T.none}</span>`}`
}
function drawGuide() {
  if (watching) { guide.innerHTML = `<span><kbd>Esc</kbd>${T.leave}</span>`; return }
  const k = a => `<kbd>${label(binds[a])}</kbd>`
  guide.innerHTML = `<span>${k('left')}${k('right')}${T.move}</span><span>${k('up')}${T.up}</span><span>${k('down')}${T.down}</span><span>${k('lp')}${k('hp')}${T.punch}</span><span>${k('lk')}${k('hk')}${T.kick}</span><span>${k('throw')}${T.throw}</span><span><kbd>Esc</kbd>${T.esc}</span><div class="arts">${arts()}</div>`
}
function drawMenu() {
  const rows = [[T.go, ''], ...ACTIONS.map(a => [T[a[0]], label(binds[a[0]])]), [T.reset, ''], [T.quit, '']]
  menu.innerHTML = '<h2>PAUSE MENU</h2>' + rows.map((r, i) => `<div class="${i === cursor ? 'on' : ''}"><span>${r[0]}</span><span>${listening && i === cursor ? T.press : r[1]}</span></div>`).join('') + `<p>${T.help}</p>` + `<div class="arts">${arts()}</div>`
}
function menuKey(e) {
  const last = ACTIONS.length + 2
  if (listening) {
    if (e.code !== 'Escape') {
      assign(ACTIONS[cursor - 1][0], e.code)
      drawGuide()
    }
    listening = false
  } else if (e.code === 'Escape') menu.hidden = true
  else if (e.code === 'ArrowUp' || e.code === 'KeyW') cursor = (cursor + last) % (last + 1)
  else if (e.code === 'ArrowDown' || e.code === 'KeyS') cursor = (cursor + 1) % (last + 1)
  else if (e.code === 'Enter' || e.code === 'NumpadEnter') {
    if (cursor === 0) menu.hidden = true
    else if (cursor === last) post('quit')
    else if (cursor === last - 1) { resetBinds(); drawGuide() }
    else listening = true
  }
  drawMenu()
}
// ---- 操作ボタンの変更画面(/fight から開く)
const keys = $('#keys')
let words = {}, picking = null, changed = []
function drawKeys() {
  $('.rows', keys).innerHTML = ACTIONS.map(([a]) => `<button data-a="${a}" class="${picking === a ? 'on' : changed.includes(a) ? 'new' : ''}"><span>${words.names[a]}</span><kbd>${picking === a ? words.press : label(binds[a])}</kbd></button>`).join('')
  $('.arts', keys).innerHTML = known ? arts() : ''
}
function openKeys(d) {
  words = d.words; T = words.ja ? TEXTS.ja : TEXTS.en; inputs = d.inputs || inputs; known = d.known; picking = null; changed = []
  $('h2', keys).textContent = words.title; $('.hint', keys).textContent = words.hint; $('.reset', keys).textContent = words.reset; $('.done', keys).textContent = words.done
  keys.hidden = false; drawKeys()
}
function closeKeys() { keys.hidden = true; picking = null; post('keysDone') }
keys.addEventListener('click', e => {
  const b = e.target.closest('button')
  if (!b) return
  b.blur()
  if (b.classList.contains('done')) return closeKeys()
  if (b.classList.contains('reset')) { resetBinds(); picking = null; changed = Object.keys(DEFAULTS) } else picking = picking === b.dataset.a ? null : b.dataset.a
  drawKeys()
})
function keysKey(e) {
  e.preventDefault()
  if (e.repeat) return
  if (e.code === 'Escape') { if (!picking) return closeKeys(); picking = null } else if (picking && e.code) { changed = [picking, assign(picking, e.code)]; picking = null }
  drawKeys()
}
addEventListener('keydown', e => {
  if (!keys.hidden) return keysKey(e)
  if (!playing) return
  e.preventDefault()
  if (e.repeat && menu.hidden) return
  if (!menu.hidden) return menuKey(e)
  if (watching) { if (e.code === 'Escape') post('quit'); return }
  if (e.code === 'Escape') { menu.hidden = false; cursor = 0; held.clear(); drawMenu(); return push() }
  const a = actionOf(e.code)
  if (a) { held.add(a); push() }
})
addEventListener('keyup', e => {
  const a = actionOf(e.code)
  if (playing && a) { held.delete(a); push() }
})
addEventListener('blur', () => { held.clear(); push() })

const sound = Sound.play

// ---- エフェクト
const cv = $('#fx'), fx = makeFx(cv)
let before = performance.now(), drawn = false
function frame(now) {
  requestAnimationFrame(frame)
  const dt = Math.min(.05, Math.max(0, (now - before) / 1000))
  before = now
  if (cv.width !== innerWidth || cv.height !== innerHeight) { cv.width = innerWidth; cv.height = innerHeight }
  if (fx.busy() || drawn) { drawn = !!fx.busy(); fx.step(dt) }
}
requestAnimationFrame(frame)
function jolt(target, strong) {
  const m = strong ? 1.1 : .5
  if (target) sides[target - 1].animate([{ transform: `translate(${m}vh,${m}vh)` }, { transform: `translate(-${m}vh,-${m * .6}vh)` }, { transform: `translate(${m * .5}vh,0)` }, { transform: 'none' }], { duration: strong ? 260 : 150 })
}

// ---- 画面
const verdict = text => setTimeout(() => {
  if (!playing) return
  say(text)
  if (sides.some(s => !$('.wins i:not(.on)', s))) game.classList.add('done')
}, 1700)
let life = 1000, old = {}
function say(html, hold) {
  call.className = ''
  void call.offsetWidth
  call.innerHTML = html
  call.className = hold ? 'hold' : 'in'
}
const badge = c => c ? `<em style="background:${c.color || '#c98a55'}">${c.name}</em>${c.text}${c.streak ? '・' + c.streak : ''}` : ''
const tags = [$('.tag.left'), $('.tag.right')], tagTimer = []
function tag(target, text) {
  const i = target === 1 ? 1 : 0
  tags[i].textContent = text; tags[i].classList.add('on')
  clearTimeout(tagTimer[i])
  tagTimer[i] = setTimeout(() => tags[i].classList.remove('on'), 1000)
}
const comboTimer = []
// 当たりの絵と音。近くの人の試合(crowd)でも使う。loud = 音の大きさ
const EFFECT = {
  hit: e => [e.wave === 'ground' ? 'groundhit' : e.wave ? 'wavehit' : e.strong ? 'strong' : 'weak', e.wave ? 'wavehit' : e.strong ? 'strong' : 'weak'],
  block: e => [e.strong || e.wave ? 'bigguard' : 'guard', 'block'], crush: () => ['bigguard', 'strong'], reversal: () => ['bigguard', 'block'], quake: () => ['dust', 'fall'], fall: () => ['dust', 'fall'],
  swing: e => [0, e.strong ? 'swingbig' : 'swing'], wave: () => [0, 'wave'], upper: () => [0, 'wave'], clash: () => ['clash', 'strong'], crash: () => ['crash', 'crash'], ko: () => [0, 'ko'],
}
function effect(e, loud) {
  if (!EFFECT[e.kind]) return
  const [look, noise] = EFFECT[e.kind](e)
  if (look && e.x != null) fx.add(look, e)
  sound(noise, loud)
}
function event(e) {
  effect(e)
  if (e.kind === 'hit') {
    if (e.counter) tag(e.target, 'COUNTER')
    jolt(e.target, e.strong)
    if (e.combo > 1) {
      const i = e.target === 1 ? 1 : 0
      $('b', combos[i]).textContent = e.combo
      combos[i].classList.add('on')
      clearTimeout(comboTimer[i])
      comboTimer[i] = setTimeout(() => combos[i].classList.remove('on'), 1200)
    }
  } else if (e.kind === 'block') { if (e.tech) tag(e.target === 1 ? 2 : 1, 'THROW BREAK') }
  else if (e.kind === 'crush') tag(e.target === 1 ? 2 : 1, 'GUARD BREAK')
  else if (e.kind === 'reversal') tag(e.target === 1 ? 2 : 1, 'REVERSAL')
  else if (e.kind === 'crash') { jolt(e.target, true); say('CRASH!') }
  else if (e.kind === 'round') { say(`ROUND ${e.round}`); guide.classList.toggle('off', e.round > 1); if (e.round > 1) sides.forEach(s => $('.lost', s).style.width = '100%') }
  else if (e.kind === 'fight') { say('FIGHT!'); sound('bell'); setTimeout(() => guide.classList.add('off'), 10000) }
  else if (e.kind === 'ko') { say('K.O.'); verdict(e.winner === 0 ? 'DOUBLE K.O.' : e.perfect && e.me !== 0 ? 'PERFECT' : result(e, 'YOU WIN', 'YOU LOSE')) }
  else if (e.kind === 'timeup') { say('TIME UP'); sound('bell'); verdict(e.winner === 0 ? 'DRAW' : result(e, 'YOU WIN', 'YOU LOSE')) }
  else if (e.kind === 'empty') {
    $('.meter', sides[e.target - 1]).animate([{ transform: 'none' }, { transform: 'translateX(.7vh)' }, { transform: 'translateX(-.7vh)' }, { transform: 'none' }], { duration: 220 })
    if (e.target === e.me) sound('swing')
  } else if (e.kind === 'finish') say((e.winner === 0 ? 'DRAW GAME' : result(e, 'VICTORY', 'DEFEAT')), true)
}
let noticeTimer, warnTimer
addEventListener('message', ({ data: d }) => {
  if (d.type === 'open') {
    T = TEXTS[d.lang] || TEXTS.ja; $('#wait').textContent = T.wait; inputs = d.inputs || inputs; keys.hidden = true; playing = true; life = d.life; known = d.arts ?? 127; watching = d.me === 0; fx.resize(d.effect || 1); held.clear(); sent = 0; old = {}
    game.hidden = false; game.classList.remove('done'); menu.hidden = true; call.className = ''; $('#wait').hidden = true
    sides.forEach((s, i) => {
      $('.name', s).textContent = d.names[i]
      $('.card', s).innerHTML = badge(d.cards && d.cards[i])
      $('.wins', s).innerHTML = '<i></i>'.repeat(d.wins)
      $('.lost', s).style.width = '100%'
    })
    guide.classList.remove('off'); drawGuide()
  } else if (d.type === 'close') { playing = false; game.hidden = true; $('#warn').hidden = true; fx.clear() }
  else if (d.type === 'hud') {
    fx.shots(d.shots, d.far);
    [[d.l1, d.w1, d.e1, d.g1], [d.l2, d.w2, d.e2, d.g2]].forEach(([l, w, e, g], i) => {
      if (old['g' + i] !== g) { const s = $('.shield', sides[i]); s.firstChild.style.width = g * 100 + '%'; s.classList.toggle('thin', g <= .35); old['g' + i] = g }
      if (old['e' + i] !== e) {
        [...$('.meter', sides[i]).children].forEach((x, k) => { x.firstChild.style.width = Math.max(0, Math.min(1, e - k)) * 100 + '%'; x.classList.toggle('full', e >= k + 1) })
        old['e' + i] = e
      }
      if (old['l' + i] !== l) {
        const p = l / life * 100
        $('.life', sides[i]).style.width = $('.lost', sides[i]).style.width = p + '%'
        sides[i].classList.toggle('low', p <= 25)
        old['l' + i] = l
      }
      if (old['w' + i] !== w) { [...$('.wins', sides[i]).children].forEach((x, k) => x.classList.toggle('on', k < w)); old['w' + i] = w }
    })
    if (old.t !== d.time) { $('#clock').textContent = String(d.time).padStart(2, '0'); $('#clock').classList.toggle('hurry', d.time <= 10); old.t = d.time }
  } else if (d.type === 'event') event(d)
  else if (d.type === 'keys') { if (d.words) openKeys(d); else keys.hidden = true }
  else if (d.type === 'binds') post('binds', Object.fromEntries(Object.keys(binds).map(a => [a, label(binds[a])])))
  else if (d.type === 'crowd') { if (!playing) { d.events.forEach?.(e => effect(e, e.loud)); fx.shots(d.shots, 5) } }
  else if (d.type === 'warn') {
    const n = $('#warn')
    n.style.left = d.x * 100 + '%'; n.hidden = false
    clearTimeout(warnTimer)
    warnTimer = setTimeout(() => n.hidden = true, 1300)
  } else if (d.type === 'waiting') $('#wait').hidden = !d.on
  else if (d.type === 'ask') {
    const a = $('#ask')
    a.hidden = !d.text
    if (!d.text) return
    $('p', a).textContent = d.text; $('.card', a).innerHTML = badge(d.card); $('.yes', a).textContent = d.yes; $('.no', a).textContent = d.no
    $('i', a).animate([{ transform: 'scaleX(1)' }, { transform: 'scaleX(0)' }], { duration: d.seconds * 1000, fill: 'forwards' })
    sound('bell')
  } else if (d.type === 'notice') {
    const n = $('#notice')
    n.textContent = d.text; n.classList.add('on')
    clearTimeout(noticeTimer)
    noticeTimer = setTimeout(() => n.classList.remove('on'), 3500)
  }
})

// ---- 見ている相手の戦績
const look = $('#look')
addEventListener('message', ({ data: d }) => {
  if (d.type !== 'look') return
  look.hidden = !d.name
  if (!d.name) return
  $('b', look).textContent = 'VS ' + d.name
  $('.card', look).innerHTML = d.level ? '★'.repeat(d.level) + '☆'.repeat(3 - d.level) : badge(d.card)
  $('p', look).textContent = d.uses || ''
})
