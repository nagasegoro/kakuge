// 効果音をその場で合成する。低い響き + 胴の鳴り + 当たった瞬間の音を重ね、少し歪ませて厚くする
const Sound = (() => {
  let live
  function rig(ac) {
    const input = ac.createGain(), drive = ac.createWaveShaper(), press = ac.createDynamicsCompressor(), master = ac.createGain(), room = ac.createConvolver(), wet = ac.createGain()
    drive.curve = Float32Array.from({ length: 1025 }, (_, i) => Math.tanh((i / 512 - 1) * 2.2) / Math.tanh(2.2))
    drive.oversample = '2x'
    press.threshold.value = -14; press.ratio.value = 5; press.attack.value = .014; press.release.value = .16
    const len = Math.floor(ac.sampleRate * .42), ir = ac.createBuffer(2, len, ac.sampleRate)
    for (let c = 0; c < 2; c++) {
      const d = ir.getChannelData(c)
      let low = 0
      for (let i = 0; i < len; i++) { low += (Math.random() * 2 - 1 - low) * .22; d[i] = low * (1 - i / len) ** 3.2 }
    }
    room.buffer = ir; wet.gain.value = .32; master.gain.value = .95
    input.connect(drive); drive.connect(press); drive.connect(room).connect(wet).connect(press); press.connect(master).connect(ac.destination)
    return { ac, input }
  }
  function render({ ac, input }, kind, t) {
    const p = .93 + Math.random() * .14
    const env = (g, at, vol, attack, len) => { g.gain.setValueAtTime(.0001, at); g.gain.exponentialRampToValueAtTime(vol, at + attack); g.gain.exponentialRampToValueAtTime(.0001, at + attack + len) }
    const noise = (vol, len, type, from, to = from, q = .7, at = 0, attack = .002) => {
      const n = Math.ceil(ac.sampleRate * (len + attack + .02)), b = ac.createBuffer(1, n, ac.sampleRate), d = b.getChannelData(0)
      for (let i = 0; i < n; i++) d[i] = Math.random() * 2 - 1
      const s = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain()
      s.buffer = b; f.type = type; f.Q.value = q
      f.frequency.setValueAtTime(from * p, t + at); f.frequency.exponentialRampToValueAtTime(to * p, t + at + attack + len)
      env(g, t + at, vol, attack, len)
      s.connect(f).connect(g).connect(input); s.start(t + at)
    }
    const thump = (vol, from, to, drop, len, at = 0, type = 'sine') => {
      const o = ac.createOscillator(), g = ac.createGain()
      o.type = type
      o.frequency.setValueAtTime(from * p, t + at); o.frequency.exponentialRampToValueAtTime(to * p, t + at + drop)
      env(g, t + at, vol, .002, len)
      o.connect(g).connect(input); o.start(t + at); o.stop(t + at + len + .05)
    }
    if (kind === 'weak') {
      thump(.95, 210, 68, .05, .18); noise(1.9, .09, 'lowpass', 620, 220); noise(.42, .035, 'bandpass', 1700, 900, .9)
    } else if (kind === 'strong') {
      thump(1.15, 175, 46, .08, .34); thump(.5, 320, 95, .05, .13, .006, 'triangle')
      noise(2.4, .17, 'lowpass', 520, 130); noise(.7, .05, 'bandpass', 1500, 600, .8); noise(.5, .07, 'bandpass', 900, 380, 1.2, .028)
    } else if (kind === 'block') {
      thump(.6, 160, 78, .05, .12); noise(1.1, .07, 'lowpass', 480, 200); noise(.22, .03, 'bandpass', 1300, 800, 1.4)
    } else if (kind === 'fall') {
      thump(1.1, 105, 38, .09, .32); noise(2.2, .2, 'lowpass', 300, 90); noise(.3, .22, 'bandpass', 1100, 500, .6, .03); thump(.5, 90, 42, .06, .16, .13)
    } else if (kind === 'ko') {
      thump(1.3, 190, 30, .22, 1.1); noise(2.6, .4, 'lowpass', 700, 80); noise(.8, .06, 'bandpass', 1500, 500, .8); thump(.6, 95, 28, .3, .9, .09)
    } else if (kind === 'crash') {
      thump(1.3, 150, 34, .14, .55); noise(2.6, .3, 'lowpass', 900, 110); noise(1, .22, 'bandpass', 2300, 700, .7)
      for (const [f, v] of [[213, .3], [347, .24], [561, .18], [907, .1]]) thump(v, f, f * .93, .3, .32, .004, 'square')
      for (let i = 0; i < 7; i++) noise(.16, .05, 'bandpass', 3200 + Math.random() * 3000, 3000, 7, .1 + Math.random() * .4)
    } else if (kind === 'swing') noise(.4, .11, 'bandpass', 380, 900, 1.1, 0, .05)
    else if (kind === 'swingbig') noise(.55, .17, 'bandpass', 240, 640, 1, 0, .08)
    else if (kind === 'wavehit') { thump(1.25, 160, 34, .14, .6); noise(2.5, .3, 'lowpass', 640, 100); noise(.7, .06, 'bandpass', 1300, 500, .8); noise(.45, .34, 'bandpass', 900, 260, 1, .03, .02) }
    else if (kind === 'wave') { thump(1, 150, 48, .16, .42); noise(1.7, .34, 'lowpass', 760, 150, .8, 0, .015); noise(.5, .3, 'bandpass', 420, 1100, 1.2, 0, .04) }
    else if (kind === 'bell') for (const [f, v, l] of [[392, .28, 1.8], [784, .17, 1.3], [1081, .1, .9], [1650, .07, .5]]) thump(v, f / p, f / p * .998, l, l)
  }
  return {
    rig, render,
    play(kind, loud = 1) {
      if (loud < .02) return
      live = live || rig(new AudioContext({ latencyHint: 'interactive' }))
      if (live.ac.state === 'suspended') live.ac.resume()
      if (loud >= 1) return render(live, kind, live.ac.currentTime + .001)
      const input = live.ac.createGain()
      input.gain.value = loud; input.connect(live.input)
      render({ ac: live.ac, input }, kind, live.ac.currentTime + .001)
      setTimeout(() => input.disconnect(), 3000)
    },
  }
})()
