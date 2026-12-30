-- 格闘の計算。ゲームの命令は使わない。同じ入力なら、どのパソコンでも同じ結果になる(通信対戦はこれを利用する)
-- x = 横の位置(右が +)・y = 高さ(m)。入力は足し算の数: 1 左・2 右・4 上・8 下・16 弱P・32 強P・64 弱K・128 強K(256〜2048 は、車や人との接触)
Engine = {}

local FPS = 60
local WALL, START, WIDTH = 4.3, 1.5, 0.62
local WALK_F, WALK_B, JUMP_X = 2.1 / FPS, 1.7 / FPS, 2.9 / FPS
local JUMP_FRAMES, JUMP_HEIGHT = 44, 1.20
local VY = 4 * JUMP_HEIGHT / JUMP_FRAMES
local GRAVITY = 2 * VY / JUMP_FRAMES
local BUFFER, DASH_WINDOW = 7, 12
local LIFE, ROUND_SECONDS, WINS = 1000, 99, 2
local ATTACKS = { 16, 32, 64, 128 }
local MOTION, DOUBLE, SPECIAL_BUFFER = 20, 16, 12
local LAY, WAKE = 30, 28
local LIFT = 1.30 -- つかみ投げで持ち上げる高さ
local CRASH = { { 120, 0.040, 0.100 }, { 200, 0.055, 0.125 }, { 320, 0.070, 0.145 } } -- 体力・横・上
Engine.LIFE, Engine.WALL, Engine.WINS, Engine.START = LIFE, WALL, WINS, START

local ALL = 0
for _, bit in pairs(Arts) do ALL = ALL | bit end
local function newFighter(side, arts)
    return { arts = arts, shield = Shield.max, rest = 0, x = side * START, y = 0, vx = 0, vy = 0, face = -side, state = 'idle', t = 0, life = LIFE, wins = 0, prev = 0, buffer = 0, bufferAge = 99, tap = 0, tapAge = 99, path = '', pathAge = 99, wantAge = 99, noThrow = 0, energy = Energy.start, combo = 0, taken = 0 }
end

-- wall = 中心から端まで・gap = 2 人が離れられる幅・arts = それぞれが覚えている必殺技(無ければ全部)
function Engine.new(seed, wall, gap, arts)
    return { wall = wall or WALL, gap = gap or 99.0, frame = 0, phase = 'intro', pt = 0, round = 1, timer = ROUND_SECONDS * FPS, stop = 0, seed = seed or 1, events = {}, shots = {}, newFighter(-1, arts and arts[1] or ALL), newFighter(1, arts and arts[2] or ALL) }
end

local function emit(w, kind, data)
    data = data or {}
    data.kind = kind
    w.events[#w.events + 1] = data
end

local function gain(f, n)
    if f.life * Energy.low <= LIFE then n = n * 3 // 2 end
    f.energy = math.min(Energy.max, f.energy + n)
end

local function set(f, state)
    f.state, f.t = state, 0
end

local function sign(v)
    return v < 0 and -1 or 1
end

local FREE = { idle = true, walkf = true, walkb = true, guard = true, crouch = true, rise = true }
local INVINCIBLE = { blown = true, down = true, wake = true, throw = true, thrown = true, win = true, lose = true, riposte = true, caught = true, slamming = true, lifted = true }
local AIR = { air = true, airattack = true, blown = true }

local function airborne(f)
    return AIR[f.state] or f.state == 'upper' and f.y > 0
end

local function immune(f)
    return INVINCIBLE[f.state] or f.state == 'upper' and f.t <= Upper[f.power].safe
end

local function crouching(f)
    return f.state == 'crouch' or f.state == 'attack' and Moves[f.move].crouch or (f.state == 'hit' or f.state == 'block') and f.low
end

-- 体の当たる範囲(幅の半分・下・上)
local function body(f)
    if airborne(f) then return 0.30, f.y + 0.35, f.y + 1.70 end
    return 0.30, 0, crouching(f) and 1.28 or 1.72
end

local function attack(f, down)
    local pressed = f.buffer
    if pressed == 0 or f.bufferAge > BUFFER then return end
    local low = down and 'c' or 's'
    local name = pressed & 128 ~= 0 and 'hk' or pressed & 32 ~= 0 and 'hp' or pressed & 64 ~= 0 and 'lk' or 'lp'
    return low .. name
end

local function strike(f, name)
    f.state, f.t, f.move, f.touched, f.buffer = Moves[name].air and 'airattack' or 'attack', 0, name, false, 0
    f.vx = Moves[name].air and f.vx or 0
end

local function readInput(f, input)
    local pressed = input & ~f.prev
    local attackBits = 0
    for _, b in ipairs(ATTACKS) do
        if pressed & b ~= 0 then attackBits = attackBits | b end
    end
    if attackBits ~= 0 then
        f.buffer = (f.bufferAge <= 2 and f.buffer or 0) | attackBits
        f.bufferAge = 0
    else
        f.bufferAge = f.bufferAge + 1
    end
    -- 必殺技の入力。押した方向を順に覚え(d 下・f 前・b 後ろ)、ボタンを押したときに shared/inputs.lua の並びと比べる。斜めは求めない
    local ahead = f.face == 1 and 2 or 1
    f.pathAge, f.wantAge = f.pathAge + 1, f.wantAge + 1
    local step = pressed & 8 ~= 0 and 'd' or pressed & ahead ~= 0 and 'f' or pressed & (3 - ahead) ~= 0 and 'b'
    local last = f.path:sub(-1)
    if step then
        f.path = f.pathAge <= (step == last and DOUBLE or MOTION) and (f.path .. step):sub(-4) or step
        f.pathAge = 0
    elseif input & 11 == ahead and f.prev & 8 ~= 0 and f.pathAge <= MOTION then
        -- 前を押したまま下を離しても、下 → 前 とみなす
        if last == 'd' then f.path = (f.path .. 'f'):sub(-4) end
        if last == 'd' or last == 'f' then f.pathAge = 0 end
    end
    if attackBits ~= 0 then
        -- しゃがみガードからの攻撃で暴発しないよう、後ろで終わる技は 下 を離してから
        local ok = f.pathAge <= SPECIAL_BUFFER and not (f.path:sub(-1) == 'b' and input & 8 ~= 0)
        local c = ok and Inputs.match(f.path, attackBits & 80 == 80 and 'throw' or attackBits & 48 ~= 0 and 'punch' or 'kick', f.arts)
        if c then
            f.want, f.wantAge, f.power = c.art, 0, c.art ~= 'ground' and attackBits & 160 ~= 0 and 2 or 1
            f.rush, f.path, f.pathAge = c.path:sub(-2) == 'ff' or c.path:sub(-2) == 'bb', '', 99
        end
        if f.state == 'flurry' and attackBits & 192 ~= 0 then f.mash = true end
    end
    local side = pressed & 3
    f.dash = nil
    f.tapAge = f.tapAge + 1
    if pressed & 8 ~= 0 then f.tap = 0 end -- 前 下 前 は、ダッシュにしない
    if side == 1 or side == 2 then
        if f.tap == side and f.tapAge <= DASH_WINDOW then
            f.dash, f.tap = side == 1 and -1 or 1, 0
        else
            f.tap = side
        end
        f.tapAge = 0
    end
    f.prev = input
end

local function special(w, f)
    if f.wantAge > SPECIAL_BUFFER or (f.want == 'cast' or f.want == 'ground') and w.shots[f.id] then return false end
    f.wantAge = 99
    if f.energy < Energy.cost then
        emit(w, 'empty', { target = f.id })
        return false
    end
    f.energy, f.buffer, f.vx, f.touched = f.energy - Energy.cost, 0, 0, false
    f.ended, f.mash, f.count = nil, false, f.want == 'flurry' and Flurry[f.power].hits or 0
    set(f, f.want)
    return true
end

-- 相手の攻撃が、まだ当たりうる間か
function Engine.striking(f)
    local s = f.state
    if s == 'attack' or s == 'airattack' then return f.t < Moves[f.move].startup + Moves[f.move].active end
    if s == 'upper' then return f.t < Upper[f.power].startup + Upper[f.power].active end
    if s == 'tackle' then return not f.touched and f.t < Tackle[f.power].startup + Tackle[f.power].active end
    return s == 'flurry' and f.t < Flurry[f.power].startup + f.count * Flurry[f.power].gap
end

local function control(w, f, foe, input)
    local left, right, up, down = input & 1 ~= 0, input & 2 ~= 0, input & 4 ~= 0, input & 8 ~= 0
    local dir = left == right and 0 or left and -1 or 1
    f.back = dir ~= 0 and dir == -f.face
    f.hold = down
    local s = f.state
    -- 投げ抜け
    if s == 'thrown' and f.t <= Throw.startup + Throw.tech and f.buffer & 80 == 80 and f.bufferAge <= 3 then
        for _, e in ipairs({ f, foe }) do
            e.low, e.stun, e.push, e.buffer = false, 18, -e.face * 0.10, 0
            set(e, 'block')
        end
        emit(w, 'block', { x = (f.x + foe.x) / 2, y = 1.3, side = 1, target = f.id, tech = true })
        return
    end
    if s == 'attack' then
        local m = Moves[f.move]
        if f.touched and m.cancel and special(w, f) then return end
        if f.t <= 2 and f.buffer & 80 == 80 and f.bufferAge <= 2 and not m.crouch then return set(f, 'grab') end
        if m.weak and f.touched and f.t >= m.startup and f.buffer & 160 ~= 0 and f.bufferAge <= BUFFER then return strike(f, attack(f, down)) end
        return
    end
    if s == 'air' then
        if f.buffer ~= 0 and f.bufferAge <= BUFFER and not f.used then
            f.used = true
            strike(f, f.buffer & 192 ~= 0 and 'jk' or 'jp')
        end
        return
    end
    -- 前前・後ろ後ろ で終わる技は、ダッシュが先に出るので、ダッシュからも出せる
    if f.rush and (s == 'dashf' or s == 'dashb') and special(w, f) then return end
    if not FREE[s] then return end
    f.face = sign(foe.x - f.x)
    f.back = dir ~= 0 and dir == -f.face
    if special(w, f) then return end
    if f.buffer & 80 == 80 and f.bufferAge <= BUFFER and not down then
        f.buffer = 0
        return set(f, 'grab')
    end
    local name = attack(f, down)
    if name then return strike(f, name) end
    if up then
        f.jump = dir
        return set(f, 'prejump')
    end
    if down then
        if s ~= 'crouch' then set(f, 'crouch') end
        f.vx = 0
        return
    end
    if f.dash then return set(f, f.dash == f.face and 'dashf' or 'dashb') end
    if s == 'crouch' then return set(f, 'rise') end
    if s == 'rise' and f.t < 7 and dir == 0 then return end
    -- 相手が近くで攻撃している間は、下がらずに構える
    local threat = Engine.striking(foe) and math.abs(foe.x - f.x) < 1.7
    local shot = w.shots[foe.id]
    threat = threat or shot and (f.x - shot.x) * shot.dir > 0 and (f.x - shot.x) * shot.dir < 1.6
    local want = dir == 0 and 'idle' or dir == f.face and 'walkf' or threat and 'guard' or 'walkb'
    if s ~= want then set(f, want) end
end

local function launch(w, f, dir, damage, vx, vy)
    if w.phase == 'fight' then f.life = math.max(0, f.life - damage) end
    f.combo, f.taken = 1, damage
    gain(f, Energy.hurt)
    f.vx, f.vy, f.y, f.face = dir * vx, vy, math.max(f.y, 0.05), -dir
    set(f, 'blown')
    emit(w, 'hit', { x = f.x, y = f.y + 0.9, strong = true, side = dir, target = f.id })
end

local function between(t, t0, t1, a, b)
    return a + (b - a) * math.max(0, math.min(1, (t - t0) / (t1 - t0)))
end

local function advance(w, f, foe)
    local s = f.state
    f.t = f.t + 1
    f.noThrow = (s == 'hit' or s == 'block' or s == 'wake') and Throw.safe or math.max(0, f.noThrow - 1)
    if s == 'walkf' then f.x = f.x + f.face * WALK_F
    elseif s == 'walkb' then f.x = f.x - f.face * WALK_B
    elseif s == 'dashf' then
        f.x = f.x + f.face * (f.t < 12 and 0.105 or 0.03)
        if f.t >= 18 then set(f, 'idle') end
    elseif s == 'dashb' then
        f.x = f.x - f.face * (f.t < 12 and 0.090 or 0.01)
        if f.t >= 22 then set(f, 'idle') end
    elseif s == 'prejump' then
        if f.t >= 4 then
            set(f, 'air')
            f.vy, f.vx, f.used = VY, f.jump * JUMP_X, false
        end
    elseif s == 'air' or s == 'airattack' then
        f.vy = f.vy - GRAVITY
        f.y, f.x = f.y + f.vy, f.x + f.vx
        if s == 'airattack' and f.t >= Moves[f.move].total then set(f, 'air') end
        if f.y <= 0 and f.vy < 0 then
            f.y, f.vx, f.vy = 0, 0, 0
            set(f, 'land')
            emit(w, 'land', { x = f.x })
        end
    elseif s == 'land' then
        if f.t >= (f.lag or 5) then f.lag = nil set(f, 'idle') end
    elseif s == 'attack' then
        if f.t >= Moves[f.move].total then set(f, Moves[f.move].crouch and f.hold and 'crouch' or 'idle') f.settled = true end
    elseif s == 'cast' then
        if f.t == Wave.startup then
            w.shots[f.id] = { x = f.x + f.face * 0.95, dir = f.face, speed = Wave.speed[f.power], left = Wave.reach, m = Wave }
            emit(w, 'wave', { x = f.x + f.face * 0.95, y = Wave.y, side = f.face, strong = f.power == 2 })
        end
        if f.t >= Wave.total then set(f, 'idle') end
    elseif s == 'ground' then
        if f.t == Ground.startup then
            w.shots[f.id] = { x = f.x + f.face * 0.80, dir = f.face, speed = Ground.speed[1], left = Ground.reach, m = Ground }
            emit(w, 'quake', { x = f.x + f.face * 0.75, side = f.face })
        end
        if f.t >= Ground.total then set(f, 'idle') end
    elseif s == 'counter' then
        if f.t >= Counter[f.power].total then set(f, 'idle') end
    elseif s == 'riposte' then
        if f.t == 8 and foe.state == 'caught' then
            w.stop = 12
            launch(w, foe, f.face, Counter[f.power].damage, 0.055, 0.080)
        end
        if f.t >= 34 then set(f, 'idle') end
    elseif s == 'caught' then
        local want = foe.x + foe.face * 0.85
        f.x, f.y = f.x + (want - f.x) * 0.3, math.max(0, f.y - 0.12)
        if foe.state ~= 'riposte' then f.y = 0 set(f, 'idle') end
    elseif s == 'tackle' then
        local m = Tackle[f.power]
        if f.t == m.startup then emit(w, 'swing', { strong = true }) end
        if not f.ended and (f.touched or f.t >= m.startup + m.active) then f.ended = f.t end
        if f.ended then
            if f.t >= f.ended + m.lag then set(f, 'idle') end
        elseif f.t >= m.startup then f.x = f.x + f.face * m.speed end
    elseif s == 'slam' then
        if f.t >= Slam[f.power].total then set(f, 'idle') end
    elseif s == 'slamming' then
        if f.t >= Slam[f.power].length then set(f, 'idle') end
    elseif s == 'lifted' then
        local m, t = Slam[foe.power], f.t
        f.x = foe.x + foe.face * (t < 30 and between(t, 6, 18, 0.60, 0.10) or between(t, 30, m.hold, 0.10, 0.75))
        f.y = t < 30 and between(t, 6, 18, 0, LIFT) or between(t, 30, m.hold, LIFT, 0.05)
        if t >= m.hold then
            w.stop = 14
            launch(w, f, foe.face, m.damage, 0.030, 0.050)
            f.t = 18 -- 横になった形のまま落ちる
        end
    elseif s == 'upper' then
        local m = Upper[f.power]
        if f.t == m.startup then
            f.vy, f.vx = m.vy, f.face * m.vx
            emit(w, 'upper', { x = f.x + f.face * 0.4, y = 1.4, side = f.face })
        end
        if f.t >= m.startup then
            f.vy = f.vy - GRAVITY
            f.y, f.x = f.y + f.vy, f.x + (f.vy > 0 and f.vx or 0)
            if f.y <= 0 and f.vy < 0 then
                f.y, f.vx, f.vy, f.lag = 0, 0, 0, m.lag
                set(f, 'land')
                emit(w, 'land', { x = f.x })
            end
        end
    elseif s == 'flurry' then
        local m = Flurry[f.power]
        local n = f.t - m.startup
        if n >= 0 and n < f.count * m.gap then
            if f.mash and f.count < m.max then f.count = f.count + 1 end
            f.mash = false
            f.x = f.x + f.face * 0.016
            if n % m.gap == 0 then
                f.touched = false
                emit(w, 'swing', {})
            end
        elseif n >= f.count * m.gap + m.lag then set(f, 'idle') end
    elseif s == 'grab' then
        if f.t >= Throw.total then set(f, 'idle') end
    elseif s == 'hit' or s == 'block' then
        f.x = f.x + f.push
        f.push = f.push * 0.82
        if f.t >= f.stun then
            set(f, f.low and f.hold and 'crouch' or 'idle')
            f.combo, f.taken = 0, 0
        end
    elseif s == 'stagger' then
        f.x = f.x + f.push
        f.push = f.push * 0.82
        if f.t >= Shield.stun then set(f, 'idle') end
    elseif s == 'throw' then
        if f.t >= Throw.length then set(f, 'idle') end
    elseif s == 'thrown' then
        f.x = foe.x + foe.face * (f.t < 16 and 0.62 or 0.62 - (f.t - 16) * 0.02)
        if f.t >= Throw.hold then
            f.life = math.max(0, f.life - Throw.damage)
            gain(foe, Energy.throw)
            gain(f, Energy.hurt)
            f.vx, f.vy = foe.face * 0.045, 0.075
            f.y = 0.05
            set(f, 'blown')
            w.stop = 8
            emit(w, 'hit', { x = f.x, y = 0.9, strong = true, side = foe.face, target = f.id })
        end
    elseif s == 'blown' then
        f.vy = f.vy - GRAVITY
        f.y, f.x = f.y + f.vy, f.x + f.vx
        if f.y <= 0 and f.vy < 0 then
            f.y, f.vx, f.vy = 0, 0, 0
            set(f, 'down')
            emit(w, 'fall', { x = f.x })
        end
    elseif s == 'down' then
        if f.t >= LAY and f.life > 0 and w.phase == 'fight' then set(f, 'wake') f.combo, f.taken = 0, 0 end
    elseif s == 'wake' then
        if f.t >= WAKE then set(f, 'idle') end
    end
end

local function blocks(f, m)
    if not f.back or airborne(f) or not (FREE[f.state] or f.state == 'block') then return false end
    if m.guard == 'low' then return f.hold end
    if m.guard == 'high' then return not f.hold end
    return true
end

-- 車や通行人に当たった。bits の意味は client/hazard.lua
local function outside(w, f, foe, bits)
    f.safe = math.max(0, (f.safe or 0) - 1)
    if bits & 256 == 0 or f.safe > 0 then return end
    local s = f.state
    if s == 'blown' or s == 'thrown' or s == 'throw' or s == 'riposte' or s == 'caught' or s == 'slamming' or s == 'lifted' then return end
    local side, level = bits & 512 ~= 0 and 1 or -1, bits >> 10 & 3
    if level == 0 then
        if airborne(f) or s == 'down' or s == 'wake' then return end
        f.life = math.max(1, f.life - 15)
        f.low, f.stun, f.push, f.bend = crouching(f) or false, 20, side * 0.10, false
        set(f, 'hit')
        f.safe = 50
        emit(w, 'hit', { x = f.x, y = 1.1, side = side, target = f.id })
        return
    end
    local c = CRASH[level]
    f.life, f.combo, f.taken = math.max(0, f.life - c[1]), 0, 0
    f.vx, f.vy, f.y, f.face = side * c[2], c[3], math.max(f.y, 0.01), -side
    set(f, 'blown')
    f.safe = 110
    w.stop = 9
    emit(w, 'crash', { x = f.x, y = 0.9, level = level, side = side, target = f.id })
end

local function overlap(f, foe, m)
    local half, y0, y1 = body(foe)
    local a, b = f.x + f.face * m.box[1], f.x + f.face * m.box[2]
    if a > b then a, b = b, a end
    return b >= foe.x - half and a <= foe.x + half and f.y + m.box[4] >= y0 and f.y + m.box[3] <= y1
end

-- いま当たる技。無ければ nil
local function live(f)
    local s = f.state
    if f.touched then return end
    if s == 'attack' or s == 'airattack' then
        local m = Moves[f.move]
        return f.t >= m.startup and f.t < m.startup + m.active and m or nil
    elseif s == 'upper' then
        local m = Upper[f.power]
        return f.t >= m.startup and f.t < m.startup + m.active and m or nil
    elseif s == 'tackle' then
        local m = Tackle[f.power]
        return f.t >= m.startup and f.t < m.startup + m.active and m or nil
    elseif s == 'flurry' then
        local m = Flurry[f.power]
        local n = f.t - m.startup
        return n >= 0 and n < f.count * m.gap and n % m.gap < m.active and m or nil
    end
end

local function connects(f, foe)
    local m = live(f)
    if not m or immune(foe) then return end
    if m.air and foe.state == 'attack' and foe.move == 'chp' and foe.t < Moves.chp.startup + Moves.chp.active then return end
    return overlap(f, foe, m) and m
end

-- 攻撃の出がかりか(当てられると痛い)
local function early(f)
    local s = f.state
    if s == 'attack' or s == 'airattack' then return f.t < Moves[f.move].startup end
    if s == 'cast' then return f.t < Wave.startup end
    if s == 'ground' then return f.t < Ground.startup end
    if s == 'flurry' then return f.t < Flurry[f.power].startup end
    if s == 'tackle' then return f.t < Tackle[f.power].startup end
    return s == 'grab' or s == 'slam' or s == 'counter'
end

-- 技か飛び道具が、相手に届いた
local function strikes(w, foe, m, side, hx, hy)
    local f = w[3 - foe.id]
    local once = not m.multi or f.t < m.startup + m.gap
    w.stop = math.max(w.stop, m.stop)
    if blocks(foe, m) then
        if not m.special then gain(f, Energy.chip) end
        if once then gain(foe, Energy.guard) end
        foe.rest = 0
        if not foe.broken then foe.shield = math.max(0, foe.shield - (m.multi and Shield.multi or m.special and Shield.special or m.weak and Shield.weak or Shield.strong)) end
        if foe.shield <= 0 and not foe.broken then
            foe.broken, foe.push = true, side * 0.05
            set(foe, 'stagger')
            w.stop = 14
            emit(w, 'crush', { x = hx, y = hy, side = side, target = foe.id })
            return
        end
        foe.low, foe.stun, foe.push = foe.hold, m.block, side * m.push * 0.18
        set(foe, 'block')
        if m.chip then foe.life = math.max(1, foe.life - m.chip) end
        emit(w, 'block', { x = hx, y = hy, strong = not m.weak, side = side, target = foe.id, wave = m.shot })
    else
        -- 相手の攻撃の出がかりに当てると、強く当たる(カウンター)
        if not m.special then gain(f, m.weak and Energy.weak or Energy.strong) end
        if once then gain(foe, Energy.hurt) end
        local counter = early(foe)
        local chained = foe.state == 'hit'
        foe.combo = chained and foe.combo + 1 or 1
        local damage = math.floor(m.damage * math.max(0.4, 1.15 - 0.15 * foe.combo) * (counter and 1.2 or 1))
        foe.life, foe.taken = math.max(0, foe.life - damage), (chained and foe.taken or 0) + damage
        emit(w, 'hit', { x = hx, y = hy, strong = not m.weak, side = side, target = foe.id, combo = foe.combo, counter = counter, wave = m.shot })
        if m.down or m.launch or airborne(foe) or foe.life == 0 then
            foe.vx, foe.vy, foe.y = side * (foe.life == 0 and 0.050 or 0.030), m.launch or m.down and 0.050 or 0.085, math.max(foe.y, 0.01)
            foe.face = -side
            set(foe, 'blown')
        else
            foe.low, foe.stun, foe.push, foe.bend = crouching(foe) or false, m.stun + (counter and 4 or 0), side * m.push * 0.18 * (1 + 0.15 * (foe.combo - 1)), m.low or false
            set(foe, 'hit')
        end
    end
end

local function resolve(w, f, foe, m)
    f.touched = true
    local c = foe.state == 'counter' and Counter[foe.power]
    if c and foe.t >= c.startup and foe.t < c.startup + c.hold then
        foe.face = sign(f.x - foe.x)
        f.face, f.vx, f.vy, f.combo, f.taken = -foe.face, 0, 0, 0, 0
        set(foe, 'riposte')
        set(f, 'caught')
        w.stop = 12
        emit(w, 'reversal', { x = foe.x + foe.face * 0.45, y = 1.25, side = -foe.face, target = foe.id })
        return
    end
    local side = airborne(f) and sign(foe.x - f.x) or f.face
    strikes(w, foe, m, side, f.x + f.face * math.min(m.box[2] - 0.08, math.abs(foe.x - f.x)), f.y + (m.box[3] + m.box[4]) / 2)
    -- 壁ぎわでは、攻めた側が下がる
    if math.abs(foe.x) > w.wall - 0.05 and f.y == 0 then f.recoil = -side * m.push * 0.18 end
end

local function fly(w)
    local s = w.shots
    for i = 1, 2 do
        if s[i] then
            s[i].x, s[i].left = s[i].x + s[i].dir * s[i].speed, s[i].left - s[i].speed
            if s[i].left <= 0 or math.abs(s[i].x) > w.wall + 0.8 then s[i] = nil end
        end
    end
    if s[1] and s[2] and s[1].m == s[2].m and (s[1].x - s[2].x) * s[1].dir >= -0.35 and s[1].dir ~= s[2].dir and math.abs(s[1].x - s[2].x) < 0.8 then
        emit(w, 'clash', { x = (s[1].x + s[2].x) / 2, y = s[1].m.y, side = 1 })
        s[1], s[2] = nil, nil
    end
    if w.phase ~= 'fight' then return end
    for i = 1, 2 do
        local shot, foe = s[i], w[3 - i]
        if shot and not immune(foe) then
            local m, half, y0, y1 = shot.m, body(foe)
            -- 跳んでいる人は、足先をかすめただけでは当たらない
            if airborne(foe) then y0 = foe.y + m.leg end
            if math.abs(shot.x - foe.x) <= half + m.half and m.high_y >= y0 and m.low_y <= y1 then
                s[i] = nil
                strikes(w, foe, m, shot.dir, foe.x - shot.dir * 0.2, m.y)
            end
        end
    end
end

local OPEN = { attack = true, cast = true, flurry = true, grab = true, stagger = true, land = true, counter = true, tackle = true, slam = true, ground = true }

local function grabs(f, foe)
    local m = f.state == 'grab' and Throw or f.state == 'slam' and Slam[f.power]
    return m and foe.noThrow == 0 and f.t >= m.startup and f.t < m.startup + m.active and foe.y == 0
        and (FREE[foe.state] or OPEN[foe.state]) and math.abs(foe.x - f.x) <= m.range
end

local function separate(a, b)
    if a.state == 'thrown' or b.state == 'thrown' then return end
    if INVINCIBLE[a.state] or INVINCIBLE[b.state] or math.abs(a.y - b.y) > 0.9 then return end
    local d = b.x - a.x
    local need = WIDTH - math.abs(d)
    if need <= 0 then return end
    local s = d == 0 and a.face or sign(d)
    a.x, b.x = a.x - s * need / 2, b.x + s * need / 2
end

local function walls(w, f)
    f.x = math.max(-w.wall, math.min(w.wall, f.x))
end

-- 画面に収まる幅より離れようとしたら、離れた側を止める
local function tether(w, a, b, ax, bx)
    local dir = sign(b.x - a.x)
    local over = math.abs(b.x - a.x) - w.gap
    if over <= 0 then return end
    local da, db = math.max(0, (ax - a.x) * dir), math.max(0, (b.x - bx) * dir)
    if da + db <= 0 then return end
    a.x, b.x = a.x + dir * over * da / (da + db), b.x - dir * over * db / (da + db)
end

local function nextRound(w)
    local a, b = w[1], w[2]
    if a.wins >= WINS or b.wins >= WINS then
        w.phase, w.pt = 'end', 0
        w.winner = a.wins == b.wins and 0 or a.wins > b.wins and 1 or 2
        emit(w, 'finish', { winner = w.winner })
        return
    end
    for i, side in ipairs({ -1, 1 }) do
        local wins = w[i].wins
        w[i] = newFighter(side, w[i].arts)
        w[i].wins, w[i].id = wins, i
    end
    w.shots = {}
    w.round, w.phase, w.pt, w.timer = w.round + 1, 'intro', 0, ROUND_SECONDS * FPS
    emit(w, 'round', { round = w.round })
end

local function endRound(w, kind)
    local a, b = w[1], w[2]
    local winner = a.life == b.life and 0 or a.life > b.life and 1 or 2
    if winner ~= 2 then a.wins = a.wins + 1 end
    if winner ~= 1 then b.wins = b.wins + 1 end
    w.phase, w.pt, w.last = 'over', 0, winner
    emit(w, kind, { winner = winner, perfect = winner ~= 0 and w[winner].life == LIFE })
end

function Engine.step(w, in1, in2)
    w.events = {}
    w.frame = w.frame + 1
    w.pt = w.pt + 1
    local a, b = w[1], w[2]
    a.id, b.id = 1, 2
    if w.phase == 'end' then return end
    if w.phase == 'intro' then
        if w.pt == 1 and w.round == 1 then emit(w, 'round', { round = 1 }) end
        if w.pt == 70 then emit(w, 'fight') end
        a.t, b.t = a.t + 1, b.t + 1
        a.prev, b.prev = in1 & 255, in2 & 255
        if w.pt >= 80 then w.phase, w.pt = 'fight', 0 end
        return
    end
    if w.phase == 'over' then
        in1, in2 = 0, 0
        -- 決着の瞬間は、ゆっくり見せる
        if w.pt < 50 and w.pt % 2 == 0 then return end
    end
    local out1, out2 = in1, in2
    in1, in2 = in1 & 255, in2 & 255
    readInput(a, in1)
    readInput(b, in2)
    if w.stop > 0 then
        w.stop = w.stop - 1
        return
    end
    if w.phase == 'fight' then
        outside(w, a, b, out1)
        outside(w, b, a, out2)
    end
    local ax, bx = a.x, b.x
    control(w, a, b, in1)
    control(w, b, a, in2)
    advance(w, a, b)
    advance(w, b, a)
    for _, f in ipairs({ a, b }) do
        if f.recoil then
            f.x = f.x + f.recoil
            f.recoil = math.abs(f.recoil) > 0.004 and f.recoil * 0.82 or nil
        end
    end
    separate(a, b)
    walls(w, a)
    walls(w, b)
    separate(a, b)
    walls(w, a)
    walls(w, b)
    tether(w, a, b, ax, bx)
    fly(w)
    if w.phase == 'fight' then
        local ga, gb = grabs(a, b), grabs(b, a)
        -- ふつうの投げとつかみ投げが重なったら、つかみ投げが勝つ
        if ga and gb and a.state ~= b.state then ga, gb = a.state == 'slam', b.state == 'slam' end
        if ga and gb then
            for _, f in ipairs({ a, b }) do
                f.low, f.stun, f.push = false, 16, -f.face * 0.09
                set(f, 'block')
            end
            emit(w, 'block', { x = (a.x + b.x) / 2, y = 1.3, side = 1, target = 1 })
        elseif ga or gb then
            local f, foe = ga and a or b, ga and b or a
            local slam = f.state == 'slam'
            foe.face = -f.face
            set(f, slam and 'slamming' or 'throw')
            set(foe, slam and 'lifted' or 'thrown')
            if not slam then f.t, foe.t = Throw.startup, Throw.startup end
            emit(w, 'grab', { x = foe.x })
        else
            local ha, hb = connects(a, b), connects(b, a)
            if ha then resolve(w, a, b, ha) end
            if hb then resolve(w, b, a, hb) end
        end
        for _, f in ipairs({ a, b }) do
            -- 残りの体力が少ないときは、2 コマに 1 回多くためて 1.5 倍にする
            gain(f, Energy.time)
            if w.timer % 2 == 0 and f.life * Energy.low <= LIFE then gain(f, Energy.time) end
            f.rest = f.rest + 1
            if f.broken then
                if f.state ~= 'stagger' then f.shield = math.min(Shield.max, f.shield + Shield.refill) end
                if f.shield == Shield.max then f.broken = nil end
            elseif f.state ~= 'block' and f.rest > Shield.delay then f.shield = math.min(Shield.max, f.shield + Shield.regen) end
        end
        w.timer = w.timer - 1
        if a.life == 0 or b.life == 0 then endRound(w, 'ko')
        elseif w.timer <= 0 then endRound(w, 'timeup') end
    elseif w.phase == 'over' then
        if w.pt >= 100 then
            for i, f in ipairs({ a, b }) do
                if (w.last == i or w.last == 0) and f.y == 0 and f.life > 0 and f.state ~= 'win' and (FREE[f.state] or f.state == 'land') and w.last ~= 0 then set(f, 'win') end
            end
        end
        if w.pt >= 250 then nextRound(w) end
    end
end

function Engine.copy(w)
    local out = { events = {}, shots = {} }
    for k, v in pairs(w) do if type(v) ~= 'table' then out[k] = v end end
    for i = 1, 2 do
        out[i] = {}
        for k, v in pairs(w[i]) do out[i][k] = v end
        if w.shots[i] then
            out.shots[i] = {}
            for k, v in pairs(w.shots[i]) do out.shots[i][k] = v end
        end
    end
    return out
end

-- 今の形 → 動きの名前と、0〜1 の進み具合
function Engine.pose(f)
    local s, t = f.state, f.t
    local function at(name, frame)
        local c = Clips[name]
        if c[2] then return name, (frame % c[1]) / c[1] end
        return name, math.min(frame, c[1]) / c[1]
    end
    if s == 'idle' or s == 'walkf' or s == 'walkb' or s == 'dashf' or s == 'dashb' or s == 'rise' or s == 'prejump' or s == 'wake' or s == 'throw' then return at(s, t) end
    if s == 'attack' or s == 'airattack' then return at(f.move, t) end
    if s == 'cast' or s == 'ground' or s == 'riposte' then return at(s, t) end
    if s == 'counter' then
        local rest = Counter[f.power].total - 10
        return at('counter', t < rest and math.min(46, t) or 46 + t - rest)
    end
    if s == 'tackle' then
        local m = Tackle[f.power]
        if f.ended then return at('tackle', 26 + (t - f.ended) * 24 / m.lag) end
        return at('tackle', t < m.startup and t * 14 / m.startup or 14 + (t - m.startup) % 12)
    end
    if s == 'slam' then return at('throw', t < 8 and t or math.max(0, 8 - (t - 8) * 0.25)) end
    if s == 'slamming' then return at('slam', t) end
    if s == 'lifted' and t >= 6 then return at('blown', math.min(20, (t - 6) * 1.7)) end
    if s == 'stagger' then return at('stagger', t) end
    if s == 'land' then return at('land', f.lag and t * 10 / f.lag or t) end
    if s == 'upper' then
        local m = Upper[f.power]
        return at('upper', t < m.startup and t or 5 + math.max(0, math.min(45, (m.vy - f.vy) / (2 * m.vy) * 45)))
    end
    if s == 'flurry' then
        local m = Flurry[f.power]
        local n = t - m.startup
        if n < 0 then return at('flurryin', t * 10 / m.startup) end
        if n < f.count * m.gap then return at('flurry', n) end
        return at('flurryout', n - f.count * m.gap)
    end
    if s == 'guard' then return at('guard', t) end
    if s == 'crouch' then
        if t < 8 then return at('crouch', f.settled and 8 or t) end
        return at('cidle', t - 8)
    end
    if s == 'air' then return 'jump', math.max(0, math.min(1, (VY - f.vy) / (2 * VY))) end
    if s == 'grab' then return at('throw', t < 8 and t or math.max(0, 8 - (t - 8) * 0.4)) end
    if s == 'block' then return at(f.low and 'cguard' or 'guard', math.min(10, t + 4)) end
    if s == 'hit' then
        local name = f.low and 'chit' or f.bend and 'hitlow' or 'hit'
        return name, math.min(1, t / f.stun)
    end
    if s == 'thrown' or s == 'caught' or s == 'lifted' then return at('hit', math.min(8, t)) end
    if s == 'blown' then return at('blown', math.min(30, t * 1.1)) end
    if s == 'down' then return at('down', t) end
    return at('idle', t)
end

-- 2 台の計算がそろっているかを比べる数
function Engine.sum(w)
    local n = w.frame
    for i = 1, 2 do
        local f = w[i]
        n = (n * 31 + math.floor(f.x * 10000 + 0.5) + math.floor(f.y * 10000 + 0.5) * 7 + f.life * 13 + f.energy * 17 + f.shield * 19 + f.t + #f.state + (w.shots[i] and math.floor(w.shots[i].x * 10000 + 0.5) * 3 or 0)) % 1000000007
    end
    return n
end

-- 試合の今の形を、値が少しも変わらない文字にする(見ている人へ渡す)。unpack で元に戻す
function Engine.pack(w)
    local out = {}
    local function put(name, t)
        for k, v in pairs(t) do
            local kind = type(v)
            if kind == 'number' then v = ('%q'):format(v) elseif kind == 'table' then v = k == 'm' and v.shot kind = 'm' end
            if v ~= nil and v ~= false or kind == 'boolean' then out[#out + 1] = ('%s.%s=%s%s'):format(name, k, kind:sub(1, 1), tostring(v)) end
        end
    end
    local top = {}
    for k, v in pairs(w) do if type(v) ~= 'table' then top[k] = v end end
    put('w', top)
    for i = 1, 2 do
        put('f' .. i, w[i])
        if w.shots[i] then put('s' .. i, w.shots[i]) end
    end
    return table.concat(out, ';')
end

function Engine.unpack(text)
    local w = { events = {}, shots = {}, {}, {} }
    local into = { w = w, f1 = w[1], f2 = w[2], s1 = {}, s2 = {} }
    for name, k, kind, v in text:gmatch('(%w+)%.(%a+)=(%a)([^;]*)') do
        local t = into[name]
        if not t or t == w and (k == 'events' or k == 'shots') then return end
        if kind == 'n' then t[k] = tonumber(v)
        elseif kind == 'b' then t[k] = v == 'true'
        elseif kind == 's' then t[k] = v
        elseif kind == 'm' then t[k] = v == 'ground' and Ground or Wave end
    end
    for i = 1, 2 do
        if into['s' .. i].x then w.shots[i] = into['s' .. i] end
        if not w[i].x or not w[i].state then return end
    end
    return w.frame and w.phase and w or nil
end
