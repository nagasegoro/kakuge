-- CPU の考え方。相手との距離と状態を見て、入力(人と同じボタン)を決める
Cpu = {}

local LEVELS = {
    { think = 26, guard = 0.20, attack = 0.45, punish = 0.10, antiair = 0.10, throw = 0.04, wave = 0.06, tech = 0.10 },
    { think = 16, guard = 0.50, attack = 0.60, punish = 0.40, antiair = 0.40, throw = 0.10, wave = 0.14, tech = 0.35 },
    { think = 9, guard = 0.80, attack = 0.75, punish = 0.80, antiair = 0.75, throw = 0.16, wave = 0.20, tech = 0.60 },
}

-- eager = 必殺技をどんどん使う(観戦での確認用)
function Cpu.new(level, seed, eager)
    local l = LEVELS[level] or LEVELS[2]
    return { level = eager and setmetatable({ wave = 1.0 }, { __index = l }) or l, r = seed or 7, plan = 0, keep = 0, tap = 0 }
end

local function roll(c)
    c.r = (c.r * 1103515245 + 12345) % 2147483648
    return (c.r // 65536 % 1000) / 1000
end

local function press(c, keep, tap, frames)
    c.keep, c.tap, c.plan = keep, tap or 0, frames
end

-- 必殺技も、人と同じキーの順番で出す
local function command(c, kind, fwd, strong)
    local input = Inputs.of[kind]
    local btn = input.button == 'throw' and 80 or input.button == 'punch' and (strong and 32 or 16) or strong and 128 or 64
    local bits, before = { d = 8, f = fwd, b = 3 - fwd }, nil
    c.queue = {}
    local function add(...) for _, v in ipairs({ ... }) do c.queue[#c.queue + 1] = v end end
    for way in input.path:gmatch('.') do
        if before then add(0) end
        if before == way then add(0) end
        add(bits[way], bits[way])
        before = way
    end
    add(bits[before] | btn)
    if kind == 'flurry' then
        for k = 1, 30 do c.queue[#c.queue + 1] = k % 6 == 0 and 64 or 0 end
    end
end

function Cpu.think(c, w, i)
    local me, foe, L = w[i], w[3 - i], c.level
    if w.phase ~= 'fight' then return 0 end
    local fwd, back = foe.x > me.x and 2 or 1, foe.x > me.x and 1 or 2
    local d = math.abs(foe.x - me.x)
    if me.state == 'thrown' then
        if me.t == Throw.startup + 4 and roll(c) < L.tech then return 80 end
        return 0
    end
    if c.queue then
        local bits = table.remove(c.queue, 1)
        if bits and me.state ~= 'hit' and me.state ~= 'block' and me.state ~= 'blown' then return bits end
        c.queue = nil
    end
    local function ready(art) return me.energy >= Energy.cost and me.arts & Arts[art] ~= 0 end
    -- 使える技の中から 1 つ
    local function pick(...)
        local can = {}
        for _, art in ipairs({ ... }) do if ready(art) then can[#can + 1] = art end end
        return can[1] and can[math.floor(roll(c) * #can) + 1]
    end
    local striking = Engine.striking(foe)
    local shot = w.shots[3 - i]
    local coming = shot and (me.x - shot.x) * shot.dir
    if coming and coming > 0 and coming < 1.5 and c.dodged ~= shot then
        c.dodged = shot
        if roll(c) < L.guard then
            if roll(c) < 0.35 then press(c, fwd | 4, 0, 8) else press(c, shot.m.guard == 'low' and back | 8 or back, 0, 26) end
        end
    end
    if striking and d < 1.7 and c.seen ~= foe.state .. w.frame - foe.t then
        c.seen = foe.state .. w.frame - foe.t
        local slow = foe.state == 'attack' and Moves[foe.move].startup >= 8 or foe.state == 'airattack' or foe.state == 'tackle'
        if slow and ready('counter') and roll(c) < L.guard * 0.35 then command(c, 'counter', fwd, false)
        elseif roll(c) < L.guard then
            local guard = (foe.state == 'attack' or foe.state == 'airattack') and Moves[foe.move].guard or 'mid'
            local low = guard == 'low' or guard == 'mid' and roll(c) < 0.5
            press(c, back | (low and 8 or 0), 0, foe.state == 'flurry' and 44 or 18)
        end
    elseif foe.state == 'air' and foe.vy < 0 and d < 1.1 and foe.y < 0.95 and c.plan < 6 and roll(c) < L.antiair * 0.2 then
        if ready('upper') and roll(c) < 0.4 then command(c, 'upper', fwd, true) else press(c, 8, 32, 12) end
    end
    -- ふらついた相手には、近づいて強いパンチ
    if foe.state == 'stagger' and c.plan > 4 and me.state ~= 'attack' then c.plan = 0 end
    if c.plan <= 0 and foe.state == 'stagger' and roll(c) < 0.3 + L.punish then
        if d > 0.95 then press(c, fwd, 0, 3) else press(c, 0, 32, 14) end
        c.fresh = true
    elseif c.plan <= 0 then
        local r = roll(c)
        local recovering = foe.state == 'attack' and not striking or foe.state == 'grab'
        if recovering and d < 1.35 and roll(c) < L.punish then
            if r < 0.5 then press(c, 8, 128, 14) else press(c, 0, 32, 14) end
        elseif d < 0.95 and r < L.throw then press(c, 0, 80, 14)
        elseif d < 1.3 and roll(c) < L.attack then
            local k = roll(c)
            if k < 0.22 then press(c, 0, 16, 9) elseif k < 0.40 then press(c, 0, 64, 12) elseif k < 0.55 then press(c, 8, 64, 10) elseif k < 0.68 then press(c, 8, 128, 20) elseif k < 0.84 then press(c, 0, 32, 18) else press(c, 0, 128, 20) end
        elseif d > 2.0 and not w.shots[i] and pick('cast', 'ground') and roll(c) < L.wave then command(c, pick('cast', 'ground'), fwd, roll(c) < 0.5)
        elseif d > 1.2 and d < 2.4 and ready('tackle') and roll(c) < L.wave * 0.7 then command(c, 'tackle', fwd, d > 1.7)
        elseif d > 0.9 and d < 1.5 and ready('flurry') and roll(c) < L.wave * 0.7 then command(c, 'flurry', fwd, roll(c) < 0.5)
        elseif d < 1.0 and ready('slam') and roll(c) < L.wave * (foe.state == 'guard' and 1.5 or 0.8) then command(c, 'slam', fwd, d < 0.9)
        elseif d < 1.0 and ready('upper') and roll(c) < L.wave * 0.5 then command(c, 'upper', fwd, roll(c) < 0.5)
        elseif d < 1.5 and ready('counter') and roll(c) < L.wave * 0.25 then command(c, 'counter', fwd, true)
        elseif d > 1.25 then
            if r < 0.62 then press(c, fwd, 0, L.think) elseif r < 0.72 then press(c, fwd | 4, 0, 6) elseif r < 0.86 then press(c, back, 0, L.think) else press(c, 0, 0, L.think) end
        elseif r < 0.45 then press(c, back, 0, L.think)
        elseif r < 0.60 then press(c, 8 | back, 0, L.think)
        else press(c, 0, 0, L.think // 2) end
        c.fresh = true
    end
    c.plan = c.plan - 1
    -- 弱い攻撃が当たったら、強い攻撃につなぐ
    if me.state == 'attack' and me.touched and Moves[me.move].weak and foe.state == 'hit' and me.buffer == 0 and me.t % 3 == 0 and roll(c) < L.punish then return c.keep | 32 end
    -- 強いパンチが当たったら、ときどき必殺技につなぐ
    if me.state == 'attack' and me.touched and me.move == 'shp' and me.t == Moves.shp.startup + 1 and foe.state == 'hit' and roll(c) < L.punish * 0.2 then
        local art = pick('cast', 'flurry', 'upper', 'tackle')
        if art and not (art == 'cast' and w.shots[i]) then command(c, art, fwd, true) end
    end
    -- 空中では、下り始めに攻撃する
    if me.state == 'air' and me.vy < 0.02 and d < 1.3 and me.prev & 128 == 0 then return 128 end
    local out = c.keep
    if c.fresh then
        c.fresh = false
        out = out | c.tap
    end
    return out
end
