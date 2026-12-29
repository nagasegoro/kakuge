// 当たり・ガード・飛び道具・土ぼこり。うねる模様の「かたまり」を、奥行き方向に少しずつ重ねて描く(WebGL)。単位は m
// 点滅を避ける決まり: 画面全体を光らせない・真っ白にしない・なめらかに出して消す・大きな塊は続けて出さない
function makeFx(cv, keep) {
  const gl = cv.getContext('webgl', { alpha: true, antialias: false, premultipliedAlpha: true, preserveDrawingBuffer: !!keep })
  if (!gl) { console.warn('kakuge: WebGL が使えないため、エフェクトを出せません'); return { add() {}, step() {}, resize() {}, shots() {}, clear() {}, busy: () => 0 } }
  const R = Math.random, TAU = Math.PI * 2, HALF = Math.tan(19 * Math.PI / 180), clamp = v => Math.max(0, Math.min(1, v)), out = k => 1 - (1 - k) ** 3
  const unit = a => { const l = Math.hypot(...a) || 1; return a.map(v => v / l) }

  function program(vs, fs, uniforms, attributes) {
    const p = gl.createProgram()
    for (const [t, s] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) { const h = gl.createShader(t); gl.shaderSource(h, 'precision highp float;\n' + s); gl.compileShader(h); if (!gl.getShaderParameter(h, gl.COMPILE_STATUS)) console.error(gl.getShaderInfoLog(h)); gl.attachShader(p, h) }
    attributes.forEach((a, i) => gl.bindAttribLocation(p, i, a))
    gl.linkProgram(p)
    return { p, u: Object.fromEntries(uniforms.map(k => [k, gl.getUniformLocation(p, k)])) }
  }
  const PROJECT = 'uniform vec4 cam; vec4 project(vec3 a) { return vec4(a.x * cam.x, a.y * cam.y, 0., cam.w - a.z); }\n'

  const body = program(PROJECT + `attribute vec2 c; uniform vec3 at; uniform vec4 box; uniform float r, side; varying vec2 q, b;
    void main() { b = c; q = mix(box.xy, box.zw, c * .5 + .5); gl_Position = project(at + vec3(q.x * side, q.y, 0.) * r); }`,
  `varying vec2 q, b; uniform sampler2D map; uniform float kind, k, time, seed, power, solid; uniform vec3 dark, mid, hot;
    float n3(vec3 x) { vec3 p = floor(x), f = fract(x); f = f * f * (3. - 2. * f); vec2 g = texture2D(map, (p.xy + vec2(37., 17.) * p.z + f.xy + .5) / 256.).yx; return mix(g.x, g.y, f.z); }
    float fbm(vec3 p) { float a = n3(p), b = n3(p * 2.13 + a * 1.4 + 5.); return a * .55 + b * .3 + n3(p * 4.6 + b * 1.2) * .15; }
    float heat;
    float dens(vec3 p) {
      if (kind < .5) { // 飛び道具。x の + が進む向き
        float s = clamp(-p.x / 6.2, 0., 1.);
        vec2 y = p.yz + s * .30 * vec2(sin(p.x * 1.3 + time * 10. + seed), cos(p.x * 1.1 + time * 9.));
        float f = fbm(vec3(p.x * .75 + time * 7.5, y * 1.35) + seed);
        float head = 1.12 - length(p * vec3(.95, 1., 1.)), tail = p.x < .2 ? mix(1., .16, pow(s, .8)) - length(y) : -1.;
        float d = power > .5 ? max(head, tail) : head;
        heat = clamp(1.75 - length(p) * 1.15, 0., 1.3) * .8 + (f - .45) * 1.9 + .22 * (1. - s);
        return smoothstep(.0, .55, d + (f - .46) * mix(.55, 1.7, smoothstep(0., .35, s))) * pow(1. - s, .6);
      }
      if (kind < 1.5) { // 当たり。x の + が打ち抜く向き
        float grow = 1. - pow(1. - min(1., k * 1.9 + .12), 3.), l = length(p);
        vec3 n = p / max(l, .001);
        float jet = n3(n * 3.1 + seed) * .65 + n3(n * 6.3 + seed + 9.) * .35, ahead = .5 + .5 * n.x;
        float size = grow * (.26 + jet * jet * (.7 + 2.5 * ahead * ahead));
        float f = fbm(p * 1.9 / (.35 + grow * .65) - n * k * 1.8 + seed);
        heat = (1. - k * 1.3) * (1.3 - l / max(size, .01) * .85) + (f - .47) * 2.3;
        return smoothstep(.0, .3, size - l * .95 + (f - .53) * 1.35 - k * k * 1.0) * (1. - smoothstep(.45, 1., k));
      }
      if (kind < 2.5) { // 盾。x の + が攻めてくる側
        vec3 c = p + vec3(.75, 0., 0.);
        float l = length(c * vec3(1., .82, .82)), f = fbm(c * 1.7 + vec3(0., time * 1.4, seed)), web = 1. - abs(n3(c * 3.4 + vec3(time * 1.2, seed, 0.)) * 2. - 1.);
        float open = smoothstep(.0, .16, k), shell = exp(-abs(l - 1.25 * (.82 + .18 * open)) * (13. - 5. * k));
        float near = exp(-dot(p.yz, p.yz) * 1.7), gone = smoothstep(.3, 1., k);
        heat = pow(web, 5.) * 1.1 + near * (1. - k) * .75;
        return shell * smoothstep(0., .75, p.x + .55) * exp(-pow(length(p.yz) / 1.25, 4.)) * smoothstep(gone * .95 - .12, gone * .95 + .12, f) * (.3 + near * .5 + pow(web, 4.) * .8) * open * 1.5;
      }
      // 土ぼこり
      float f = fbm(vec3(p.x * 1.5 / (.5 + k), p.y * 1.7 - time * .5, p.z * 1.5) + seed), l = length(p * vec3(.55 / (.45 + k * .55), 1.5 / (.5 + k * .5), 1.));
      heat = .5;
      return smoothstep(.0, .7, 1. - l + (f - .55) * 1.5) * smoothstep(0., .1, k) * (1. - smoothstep(.25, 1., k)) * smoothstep(-.12, .1, p.y) * .55;
    }
    void main() {
      float depth = kind > .5 && kind < 1.5 ? 1.5 : 1.35, len = depth * 2. / 24.;
      float z = depth - len * fract(sin(dot(gl_FragCoord.xy, vec2(12.99, 78.23))) * 43758.5);
      vec3 sum = vec3(0.); float a = 0.;
      for (int i = 0; i < 24; i++) {
        vec3 p = vec3(q, z); z -= len;
        if (kind > .5 && kind < 1.5) p.xz = mat2(.9, .43, -.43, .9) * p.xz;
        float d = dens(p);
        if (d > .01) {
          float h = heat, shade = kind < 2.5 && kind > 1.5 ? 1. : clamp(.62 + (d - dens(p + vec3(-.16, .3, .2))) * .75, .3, 1.2);
          vec3 c = mix(dark, mid, smoothstep(.12, .55, h)); c = mix(c, hot, smoothstep(.6, 1.15, h));
          float o = 1. - exp(-d * len * 4.6);
          sum += (1. - a) * o * c * mix(shade, 1., smoothstep(.4, .9, h) * .8); a += (1. - a) * o;
        }
        if (a > .97) break;
      }
      // 玉のまわりの、やわらかいにじみ
      if (kind < .5) sum += (1. - a) * mid * .5 * exp(-dot(q, q) * .85);
      vec2 e = smoothstep(vec2(0.), vec2(.22), 1. - abs(b));
      gl_FragColor = vec4(min(sum, vec3(.95)), a * solid) * e.x * e.y;
    }`, ['cam', 'at', 'box', 'r', 'side', 'map', 'kind', 'k', 'time', 'seed', 'power', 'solid', 'dark', 'mid', 'hot'], ['c'])

  const line = program(PROJECT + 'attribute vec3 p; attribute vec2 uv; attribute vec4 tint; varying vec2 q; varying vec4 t; void main() { q = uv; t = tint; gl_Position = project(p); }',
    `varying vec2 q; varying vec4 t;
    void main() { float w = 1. - abs(q.y), along = smoothstep(0., .75, q.x) * smoothstep(1., .9, q.x), g = w * w * along, c = smoothstep(.55, 1., w) * along;
      gl_FragColor = vec4((t.rgb * g + mix(t.rgb, vec3(1., .96, .88), .6) * c * .8) * t.a, (g * .35 + c * .4) * t.a); }`, ['cam'], ['p', 'uv', 'tint'])

  const square = gl.createBuffer(), strip = gl.createBuffer(), map = gl.createTexture()
  gl.bindBuffer(gl.ARRAY_BUFFER, square); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW)
  {
    const a = Uint8Array.from({ length: 65536 }, () => R() * 256), d = new Uint8Array(262144)
    for (let y = 0; y < 256; y++) for (let x = 0; x < 256; x++) { const i = y * 256 + x; d[i * 4] = a[i]; d[i * 4 + 1] = a[((y - 17) & 255) * 256 + ((x - 37) & 255)]; d[i * 4 + 3] = 255 }
    gl.bindTexture(gl.TEXTURE_2D, map); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 256, 256, 0, gl.RGBA, gl.UNSIGNED_BYTE, d)
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
  }

  // ---- 色(暗い所・中間・熱い所)と大きさ
  const FIRE = [[.30, .06, .03], [.95, .33, .05], [1, .80, .38]], WAVE = [[.13, .05, .42], [.45, .20, .98], [.86, .72, 1]], ICE = [[.03, .16, .42], [.12, .52, .96], [.70, .93, 1]], EARTH = [[.55, .49, .41], [.62, .56, .47], [.66, .60, .52]]
  const KIND = {
    weak: { n: 1, len: .32, r: .32, sparks: 12, speed: 3.6, tint: FIRE, solid: .75 },
    strong: { n: 1, len: .44, r: .50, sparks: 34, speed: 6, tint: FIRE, solid: .8 },
    crash: { n: 1, len: .62, r: .70, sparks: 54, speed: 7.5, tint: FIRE, solid: .85 },
    wavehit: { n: 1, len: .58, r: .62, sparks: 46, speed: 6.6, tint: WAVE, solid: .75 },
    groundhit: { n: 1, len: .50, r: .50, sparks: 40, speed: 5.5, tint: FIRE, solid: .75 },
    clash: { n: 1, len: .52, r: .56, sparks: 40, speed: 6, tint: WAVE, solid: .75, both: true },
    guard: { n: 2, len: .42, r: .36, sparks: 14, speed: 3.6, tint: ICE, solid: .45, back: true },
    bigguard: { n: 2, len: .56, r: .47, sparks: 28, speed: 5, tint: ICE, solid: .45, back: true },
    dust: { n: 3, len: .85, r: .62, sparks: 0, tint: EARTH, solid: 1 },
  }
  let list = [], bits = [], waves = [], far = 5, clock = R() * 50, last = -9, scale = 1, shed = 0
  const place = e => [(e.x - .5) * 2 * HALF * far * cv.width / cv.height, (.5 - e.y) * 2 * HALF * far, .25]
  const pick = t => { const m = R(); return t[1].map((v, i) => v + (t[2][i] - v) * m) }

  function add(kind, e) {
    far = e.far || 5
    const s = KIND[kind], side = e.side || 1, at = place(e), zoom = e.zoom || 1, floor = at[1] - (e.up || 1) * zoom, size = scale / .6 * zoom
    if (kind === 'dust') at[1] = floor + .02
    // 大きな塊は 0.2 秒に 1 つまで。続けて当たったときは火花だけにする
    const big = s.n === 1
    if (!big || clock - last > .2) {
      if (big) last = clock
      list.push({ s, at, side: s.back ? -side : side, t: 0, seed: R() * 60, r: s.r * size })
      if (s.both) list.push({ s, at, side: -side, t: 0, seed: R() * 60, r: s.r * size })
    }
    for (let i = 0; i < s.sparks; i++) {
      const way = s.both ? (i % 2 ? 1 : -1) : s.back ? -side : side, wide = R() ** 1.5
      const d = unit([way * (1.15 - wide), (R() - .42) * 1.7 * (.35 + wide), (R() - .4) * 1.6 * (.35 + wide)]), v = s.speed * (.25 + R() ** 2 * 1.1) * Math.sqrt(size)
      bits.push({ p: [...at], v: d.map(x => x * v), t: 0, len: .16 + R() * .38 * Math.sqrt(s.r / .4), w: (.006 + R() * .010) * size, color: pick(s.tint), floor, drag: 3.2, fall: 7 })
    }
  }

  function draw(n, at, side, r, box, k, tint, solid, seed, power = 1) {
    const u = body.u
    gl.uniform3fv(u.at, at); gl.uniform4fv(u.box, box); gl.uniform1f(u.r, r); gl.uniform1f(u.side, side); gl.uniform1f(u.kind, n); gl.uniform1f(u.k, k)
    gl.uniform1f(u.seed, seed); gl.uniform1f(u.power, power); gl.uniform1f(u.solid, solid)
    gl.uniform3fv(u.dark, tint[0]); gl.uniform3fv(u.mid, tint[1]); gl.uniform3fv(u.hot, tint[2])
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4)
  }

  function sparks() {
    const d = []
    for (const b of bits) {
      const k = b.t / b.len, speed = Math.hypot(...b.v), l = Math.min(.34, speed * .045) + b.w * 2, dir = b.v.map(x => x / (speed || 1))
      const flat = Math.hypot(dir[0], dir[1]) || 1, nx = -dir[1] / flat * b.w, ny = dir[0] / flat * b.w, a = clamp(b.t * 40) * (1 - k * k) * (b.a || 1)
      const v = (s, w) => d.push(b.p[0] - dir[0] * l * (1 - s) + nx * w, b.p[1] - dir[1] * l * (1 - s) + ny * w, b.p[2] - dir[2] * l * (1 - s), s, w, ...b.color, a)
      v(0, -1); v(1, -1); v(1, 1); v(0, -1); v(1, 1); v(0, 1)
    }
    if (!d.length) return
    gl.useProgram(line.p); gl.uniform4f(line.u.cam, cv.height / cv.width / HALF, 1 / HALF, 0, far)
    gl.bindBuffer(gl.ARRAY_BUFFER, strip); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(d), gl.DYNAMIC_DRAW)
    for (let i = 0; i < 3; i++) gl.enableVertexAttribArray(i)
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 36, 0); gl.vertexAttribPointer(1, 2, gl.FLOAT, false, 36, 12); gl.vertexAttribPointer(2, 4, gl.FLOAT, false, 36, 20)
    gl.drawArrays(gl.TRIANGLES, 0, d.length / 9)
    gl.disableVertexAttribArray(1); gl.disableVertexAttribArray(2)
  }

  function step(dt) {
    clock += dt
    gl.viewport(0, 0, cv.width, cv.height); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT)
    list = list.filter(s => (s.t += dt) < s.s.len); bits = bits.filter(b => (b.t += dt) < b.len)
    const balls = waves.map(v => ({ ...v, at: place(v), r: .235 * v.size * scale / .6 * (v.zoom || 1) })).filter(v => v.r > .012)
    shed += dt
    if (shed > .016) {
      shed = 0
      for (const v of balls) for (let i = 0; i < 2; i++) {
        const a = R() * TAU
        if (v.fly) bits.push({ p: [v.at[0] - v.side * v.r * R() * 1.5, v.at[1] + Math.sin(a) * v.r, v.at[2] + Math.cos(a) * v.r], v: [-v.side * (.8 + R() * 2.4), Math.sin(a) * .9 + .3, Math.cos(a) * .9], t: 0, len: .2 + R() * .35, w: .004 + R() * .008, color: pick(v.fire ? FIRE : WAVE), floor: -99, drag: 2.5, fall: -.6 })
        else if (v.fire) bits.push({ p: [v.at[0] + Math.cos(a) * v.r * .6, v.at[1] + Math.sin(a) * v.r * .6, v.at[2] + (R() - .5) * v.r], v: [-v.side * (.3 + R() * .9), v.trail ? (R() - .5) * 1.2 : -.6 - R() * 1.6, (R() - .5) * .8], t: 0, len: .14 + R() * .22, w: .004 + R() * .007, color: pick(FIRE), floor: -99, drag: 2.5, fall: -1 })
        else { const d = .32 + R() * .3; bits.push({ p: [v.at[0] + Math.cos(a) * d, v.at[1] + Math.sin(a) * d, v.at[2]], v: [-Math.cos(a) * d * 5.5 + Math.sin(a) * .7, -Math.sin(a) * d * 5.5 - Math.cos(a) * .7, 0], t: 0, len: .17, w: .006, color: pick(v.fire ? FIRE : WAVE), floor: -99, drag: 0, fall: 0 }) }
      }
    }
    if (!list.length && !bits.length && !balls.length) return
    for (const b of bits) {
      const slow = Math.exp(-dt * b.drag)
      b.v[1] -= b.fall * dt
      for (let i = 0; i < 3; i++) { b.v[i] *= slow; b.p[i] += b.v[i] * dt }
      if (b.p[1] < b.floor && b.v[1] < 0) { b.p[1] = b.floor; b.v[1] *= -.45 }
    }
    bits = bits.filter(b => b.p[2] < far - .6)
    gl.disable(gl.DEPTH_TEST); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA)
    gl.useProgram(body.p); gl.bindBuffer(gl.ARRAY_BUFFER, square); gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0)
    gl.uniform4f(body.u.cam, cv.height / cv.width / HALF, 1 / HALF, 0, far); gl.uniform1i(body.u.map, 0); gl.uniform1f(body.u.time, clock % 300)
    for (const n of [3, 2, 1]) for (const s of list) if (s.s.n === n) draw(n, s.at, s.side, s.r, n === 1 ? [-1.9, -2, 2.7, 2] : n === 2 ? [-1.1, -1.9, 1.1, 1.9] : [-2.2, -.1, 2.2, 1.1], s.t / s.s.len, s.s.tint, s.s.solid, s.seed)
    for (const v of balls) if (!v.trail) draw(0, v.at, v.side, v.r, v.fly ? [-7.4, -2.3, 2.4, 2.3] : [-2.8, -2.8, 2.8, 2.8], 0, v.fire ? FIRE : WAVE, .8, 3, v.fly ? 1 : 0)
    sparks()
  }
  return { add, step, resize(v) { scale = v }, shots(v, d) { waves = Object.values(v || {}); if (waves.length && d) far = d }, clear() { list = []; bits = []; waves = []; step(0) }, busy: () => list.length + bits.length + waves.length }
}
