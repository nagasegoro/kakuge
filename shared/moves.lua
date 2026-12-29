-- 技の表。1 コマ = 1/60 秒。box = 自分の前へ x0〜x1、足元から y0〜y1(m)。range は tools/motions.py の手足の届く所に合わせてある
-- guard: mid = 立ち・しゃがみどちらでも防げる / low = しゃがみガードだけ / high = 立ちガードだけ
-- cancel: 当たる(防がれる)と、続けて必殺技を出せる。しゃがみ強パンチ(chp)は、出てから当たり終わるまで空中の攻撃に負けない
Moves = {
    slp = { startup = 4, active = 3, total = 14, damage = 30, stun = 15, block = 12, push = 0.20, stop = 6, guard = 'mid', box = { 0.2, 0.92, 1.15, 1.60 }, weak = true, cancel = true },
    shp = { startup = 9, active = 4, total = 30, damage = 85, stun = 24, block = 17, push = 0.46, stop = 10, guard = 'mid', box = { 0.2, 1.08, 1.15, 1.60 }, cancel = true },
    slk = { startup = 6, active = 3, total = 20, damage = 45, stun = 17, block = 12, push = 0.32, stop = 7, guard = 'mid', box = { 0.2, 1.10, 0.75, 1.20 }, weak = true, low = true },
    shk = { startup = 11, active = 4, total = 34, damage = 105, stun = 26, block = 17, push = 0.62, stop = 12, guard = 'mid', box = { 0.2, 1.12, 1.00, 1.60 } },
    clp = { startup = 4, active = 3, total = 14, damage = 30, stun = 14, block = 11, push = 0.20, stop = 6, guard = 'mid', box = { 0.2, 0.94, 0.75, 1.15 }, weak = true, crouch = true, low = true, cancel = true },
    chp = { startup = 8, active = 6, total = 32, damage = 100, stun = 24, block = 14, push = 0.35, stop = 11, guard = 'mid', box = { 0.0, 0.62, 0.90, 2.10 }, crouch = true },
    clk = { startup = 5, active = 3, total = 16, damage = 35, stun = 13, block = 9, push = 0.24, stop = 6, guard = 'low', box = { 0.2, 1.02, 0.00, 0.40 }, weak = true, crouch = true, low = true, cancel = true },
    chk = { startup = 9, active = 4, total = 34, damage = 85, stun = 24, block = 13, push = 0.42, stop = 9, guard = 'low', box = { 0.2, 1.02, 0.00, 0.40 }, crouch = true, down = true },
    jp = { startup = 6, active = 8, total = 26, damage = 60, stun = 20, block = 14, push = 0.26, stop = 8, guard = 'high', box = { 0.0, 0.80, 0.60, 1.50 }, air = true },
    jk = { startup = 7, active = 10, total = 28, damage = 75, stun = 21, block = 15, push = 0.32, stop = 9, guard = 'high', box = { 0.1, 1.05, 0.30, 1.10 }, air = true },
}
-- 必殺技の番号(足し算で、覚えている技の組を表す)。名前は engine.lua の状態と同じ
Arts = { cast = 1, upper = 2, flurry = 4, counter = 8, tackle = 16, slam = 32, ground = 64 }
-- 飛び道具。speed = 弱・強で撃ったときの 1 コマに進む距離(m)・chip = 防いでも減る分・reach = 届く距離
Wave = { startup = 14, total = 50, damage = 100, chip = 15, stun = 26, block = 18, push = 0.60, stop = 9, guard = 'mid', low = false, speed = { 0.070, 0.092 }, y = 1.18, half = 0.24, low_y = 0.95, high_y = 1.15, leg = 0.60, reach = 8.0, special = true, shot = 'wave' }
-- 跳び頭突き(弱・強。状態の名前は upper)。safe = 出だしの無敵のコマ・vy, vx = 1 コマに上がる / 進む距離・lag = 着地の隙・launch = 相手を浮かせる速さ
Upper = {
    { startup = 5, active = 9, safe = 6, damage = 110, chip = 12, stun = 26, block = 16, push = 0.40, stop = 11, guard = 'mid', box = { 0.0, 0.86, 0.85, 1.85 }, vy = 0.078, vx = 0.045, lag = 20, launch = 0.085, special = true },
    { startup = 5, active = 13, safe = 10, damage = 140, chip = 15, stun = 26, block = 16, push = 0.40, stop = 13, guard = 'mid', box = { 0.0, 0.86, 0.85, 1.85 }, vy = 0.100, vx = 0.058, lag = 26, launch = 0.100, special = true },
}
-- 連続蹴り(弱・強)。gap コマごとに 1 発。出している間にキックを押すと、max 発まで伸びる。lag = 蹴り終わりの隙
Flurry = {
    { startup = 7, active = 3, gap = 6, hits = 3, max = 6, lag = 14, damage = 26, chip = 4, stun = 17, block = 13, push = 0.08, stop = 3, guard = 'mid', box = { 0.2, 1.14, 0.60, 1.40 }, weak = true, special = true, multi = true },
    { startup = 10, active = 3, gap = 6, hits = 4, max = 8, lag = 16, damage = 30, chip = 5, stun = 17, block = 13, push = 0.08, stop = 3, guard = 'mid', box = { 0.2, 1.14, 0.60, 1.40 }, weak = true, special = true, multi = true },
}
-- 当て身(弱・強)。startup から hold コマの間に手足の攻撃を受けると、返す。つかみ・飛び道具・地をはう衝撃波には負ける
Counter = {
    { startup = 3, hold = 16, total = 40, damage = 110 },
    { startup = 6, hold = 24, total = 54, damage = 150 },
}
-- 突進タックル(弱・強)。active コマの間、1 コマに speed ずつ進む。lag = 当たった・防がれた・止まったあとの隙
Tackle = {
    { startup = 12, active = 12, speed = 0.11, lag = 28, damage = 110, chip = 12, stun = 26, block = 12, push = 0.50, stop = 12, guard = 'mid', box = { 0.0, 0.60, 0.60, 1.45 }, launch = 0.070, special = true },
    { startup = 14, active = 18, speed = 0.14, lag = 30, damage = 140, chip = 15, stun = 26, block = 12, push = 0.50, stop = 13, guard = 'mid', box = { 0.0, 0.60, 0.60, 1.45 }, launch = 0.080, special = true },
}
-- つかみ投げ(弱・強)。防いでいてもつかむ。投げ抜けはできない。hold = たたきつけるコマ・length = 終わるコマ
Slam = {
    { startup = 5, active = 3, total = 46, range = 1.20, hold = 38, length = 60, damage = 150 },
    { startup = 5, active = 3, total = 46, range = 1.00, hold = 38, length = 60, damage = 200 },
}
-- 地をはう衝撃波。しゃがみガードだけで防げる。低いので、ジャンプでよけやすい
Ground = { startup = 18, total = 52, damage = 85, chip = 12, stun = 24, block = 18, push = 0.45, stop = 9, guard = 'low', down = true, speed = { 0.075 }, y = 0.28, half = 0.24, low_y = 0.0, high_y = 0.45, leg = 0.10, reach = 8.0, special = true, shot = 'ground' }
-- 必殺技のゲージ。cost = 1 回分・max = ためられる量・time = 1 コマごと・ほかは、当てた / 防がせた / 投げた / 当てられた / 防いだとき
Energy = { cost = 1000, max = 2000, start = 1000, time = 1, strong = 160, weak = 90, chip = 50, throw = 180, hurt = 80, guard = 40 }
-- 体力が最大の何分の 1 を切ったら、ゲージが 1.5 倍たまるか
Energy.low = 4
-- ガードの余力。防ぐたびに減り、なくなると stun コマふらつき、そのあと 1 コマに refill ずつ満タンまで戻る(戻りきるまでは減らない)。delay コマ防がなければ、1 コマに regen ずつ戻る
Shield = { max = 1000, strong = 240, weak = 120, multi = 70, special = 280, delay = 70, regen = 2, stun = 70, refill = 20 }
-- tech = つかまれてから、投げの入力で抜けられるコマ数・safe = 固まりや起き上がりの直後に、つかまれないコマ数
Throw = { startup = 4, active = 2, total = 32, range = 0.92, hold = 28, length = 44, damage = 120, tech = 9, safe = 7 }
