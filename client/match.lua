-- 1 試合の進行。60 分の 1 秒ごとに計算を進める。通信対戦では、両方の入力がそろったコマだけ進む
Match = {}
local STEP = 1000 / 60
local GIVEUP = (math.max(3, Config.LostSeconds) + 5) * 1000 -- サーバーが先に「途絶えた人の負け」を決められるよう、それより長く待つ
local M
local keys, pad = 0, 0

local function ui(data) SendNUIMessage(data) end

function Match.active() return M ~= nil end

RegisterNUICallback('keys', function(d, cb)
    keys = tonumber(d.bits) or 0
    cb('ok')
end)

RegisterNUICallback('quit', function(_, cb)
    cb('ok')
    if M then
        if M.id and M.world.phase == 'end' then TriggerServerEvent('kakuge:done', M.id, M.world.winner)
        elseif M.id then TriggerServerEvent('kakuge:leave', M.id, 'quit') end
        Match.stop(M.id and 'left' or nil)
    end
end)

-- コントローラー。十字キー・左スティック・X Y A B・LB = 投げ
local function readPad()
    if IsInputDisabled(2) then return 0 end
    local n, lx, ly = 0, GetDisabledControlNormal(2, 195), GetDisabledControlNormal(2, 196)
    if lx < -0.5 or IsDisabledControlPressed(2, 189) then n = n | 1 end
    if lx > 0.5 or IsDisabledControlPressed(2, 190) then n = n | 2 end
    if ly < -0.5 or IsDisabledControlPressed(2, 188) then n = n | 4 end
    if ly > 0.5 or IsDisabledControlPressed(2, 187) then n = n | 8 end
    if IsDisabledControlPressed(2, 203) then n = n | 16 end
    if IsDisabledControlPressed(2, 204) then n = n | 32 end
    if IsDisabledControlPressed(2, 201) then n = n | 64 end
    if IsDisabledControlPressed(2, 202) then n = n | 128 end
    if IsDisabledControlPressed(2, 205) then n = n | 80 end
    return n
end

-- 空を切る音は、当たる少し前から。seen = 前のコマの覚え
function Match.swings(w, seen)
    local out = {}
    for i = 1, 2 do
        local f = w[i]
        local m = (f.state == 'attack' or f.state == 'airattack') and Moves[f.move]
        if m and f.t == math.max(1, m.startup - 4) and seen[i] ~= f.t then out[#out + 1] = not m.weak end
        seen[i] = m and f.t or nil
    end
    return out
end

local function report(w)
    for _, e in ipairs(w.events) do
        local msg = { type = 'event', kind = e.kind, strong = e.strong, side = e.side, combo = e.combo, target = e.target, winner = e.winner, perfect = e.perfect, level = e.level, wave = e.wave, counter = e.counter, tech = e.tech, round = e.round, me = M.watch and 0 or M.me }
        if e.x then
            msg.x, msg.y = View.screen(e.x, e.y or 0.1)
            msg.far, msg.up = View.camera(), e.y or 0.1
        end
        ui(msg)
        if e.kind == 'hit' then
            View.shake(e.strong and 1.3 or 0.5)
            if e.strong then View.punch(1.0) end
        elseif e.kind == 'block' then
            View.shake(e.strong and 0.5 or 0.25)
        elseif e.kind == 'crush' then View.shake(1.2)
        elseif e.kind == 'fall' or e.kind == 'quake' then View.shake(0.7)
        elseif e.kind == 'reversal' then View.punch(1.0)
        elseif e.kind == 'wave' or e.kind == 'upper' then View.shake(0.45)
        elseif e.kind == 'crash' then
            View.shake(1.8)
            View.punch(1.2)
            if DevLog then DevLog(('車に当たった 人=%d 強さ=%d'):format(e.target, e.level)) end
        end
    end
    for _, strong in ipairs(Match.swings(w, M.swing)) do ui({ type = 'event', kind = 'swing', strong = strong }) end
end

-- 飛び道具と、手足や頭の火花。screen(x, y)・hand(i, face, x, part) が画面の位置を返す
function Match.glows(w, screen, hand)
    local shots = {}
    for i = 1, 2 do
        local s, f = w.shots[i], w[i]
        if s then
            local x, y = screen(s.x, s.m.y)
            shots[#shots + 1] = { x = x, y = y, side = s.dir, size = 1.0, fly = true, fire = s.m == Ground }
        end
        if f.state == 'cast' and f.t < Wave.startup then
            local x, y = hand(i, f.face, f.x)
            shots[#shots + 1] = { x = x, y = y, side = f.face, size = f.t / Wave.startup * 0.8 }
        end
        -- 跳び頭突きと突進は頭、連続蹴りは足先、地をはう衝撃波は拳から火花
        if (f.state == 'upper' and f.t >= Upper[f.power].startup or f.state == 'tackle' and f.t >= Tackle[f.power].startup) and Engine.striking(f) then
            local x, y = hand(i, f.face, f.x, 'head')
            shots[#shots + 1] = { x = x, y = y, side = f.face, size = 0.9, fire = true, trail = true }
        elseif f.state == 'flurry' and Engine.striking(f) then
            local x, y = hand(i, f.face, f.x, 'foot')
            shots[#shots + 1] = { x = x, y = y, side = f.face, size = 0.6, fire = true, trail = true }
        elseif f.state == 'ground' and f.t > 4 and f.t < Ground.startup then
            local x, y = hand(i, f.face, f.x)
            shots[#shots + 1] = { x = x, y = y, side = f.face, size = 0.7, fire = true, trail = true }
        end
    end
    return shots
end

local function hud(w)
    local shots = Match.glows(w, View.screen, View.hand)
    ui({ far = (View.camera()), shots = shots, type = 'hud', l1 = w[1].life, l2 = w[2].life, e1 = w[1].energy / Energy.cost, e2 = w[2].energy / Energy.cost, g1 = w[1].shield / Shield.max, g2 = w[2].shield / Shield.max, w1 = w[1].wins, w2 = w[2].wins, time = math.ceil(w.timer / 60) })
end

local function tick(w)
    local f = w.frame + 1
    if M.id then
        local a, b = M.mine[f], M.theirs[f]
        if a == nil or b == nil then return false end
        M.mine[f], M.theirs[f] = nil, nil
        if M.me ~= 1 then a, b = b, a end
        Engine.step(w, a, b)
        Film.add(a, b)
        if w.frame % 120 == 0 then TriggerServerEvent('kakuge:sum', M.id, w.frame, Engine.sum(w)) end
    else
        if M.watch then
            for i = 1, 2 do if M.watch.full[i] then w[i].energy = Energy.max end end
        end
        local a, b = (M.rival and Cpu.think(M.rival, w, 1) or keys | pad) | Hazard.bits(1), Cpu.think(M.cpu, w, 2) | Hazard.bits(2)
        Engine.step(w, a, b)
        Film.add(a, b)
    end
    report(w)
    return true
end

-- 自分の入力を、少し先のコマの分として送る
local function sendInput(w)
    if not M.id then return end
    local list
    while M.written < w.frame + M.delay do
        M.written = M.written + 1
        local bits = keys | pad | Hazard.bits(M.me)
        M.mine[M.written] = bits
        list = list or {}
        list[#list + 1] = bits
    end
    if list then
        for _, v in ipairs(list) do M.out[#M.out + 1] = v end
    end
    if #M.out > 0 and (GetGameTimer() - M.sentAt >= 30 or #M.out >= 6) then
        TriggerServerEvent('kakuge:input', M.id, M.sent + 1, M.out)
        M.sent, M.out, M.sentAt = M.sent + #M.out, {}, GetGameTimer()
    end
end

function Match.input(from, list)
    if not M then return end
    for i, v in ipairs(list) do M.theirs[from + i - 1] = v end
end

local function loadAnims()
    local limit = GetGameTimer() + 8000
    RequestAnimDict(ClipDict)
    while not HasAnimDictLoaded(ClipDict) and GetGameTimer() < limit do Wait(0) end
    return HasAnimDictLoaded(ClipDict)
end
Match.loadAnims = loadAnims

-- opts: stage・me(1 左 / 2 右)・foe(相手の人)・hide(隠す本物の人)・names・arts(それぞれの必殺技)・id と delay(通信対戦)・level(CPU)・done(終わったとき)・watch(左も CPU にして観戦する。dev/watch.lua)
function Match.start(opts)
    local watch = opts.watch
    local ped = watch and watch.ped or PlayerPedId()
    M = { watch = watch, rival = watch and Cpu.new(watch.level, GetGameTimer() + 977, watch.full[1]) or nil, id = opts.id, me = opts.me, delay = opts.delay or 0, mine = {}, theirs = {}, swing = {}, out = {}, sent = 0, written = 0, sentAt = 0, beatAt = 0, foe = opts.foe, hide = opts.hide, done = opts.done, ped = ped, health = GetEntityHealth(ped),
          cpu = not opts.id and Cpu.new(opts.level, GetGameTimer(), watch and watch.full[2]) or nil, world = Engine.new(opts.seed, opts.stage.wall, opts.stage.gap, opts.arts), stage = opts.stage }
    local this = M
    keys = 0
    Crowd.clear()
    Film.reset()
    if M.id then
        for f = 1, M.delay do M.mine[f], M.theirs[f] = 0, 0 end
        M.written, M.sent = M.delay, M.delay
    end
    View.prepare(ped)
    View.prepare(opts.foe)
    if opts.me == 1 then View.open(opts.stage, ped, opts.foe) else View.open(opts.stage, opts.foe, ped) end
    local skip = { [ped] = true, [opts.foe] = true }
    if opts.hide then skip[opts.hide] = true end
    Hazard.open(opts.stage, skip)
    SetNuiFocus(true, false)
    ui({ type = 'open', lang = Config.Locale == 'ja' and 'ja' or 'en', inputs = Info.inputs(), arts = opts.arts and opts.arts[opts.me] or 127, names = opts.names, cards = opts.cards, effect = Config.EffectSize, me = watch and 0 or opts.me, wins = Engine.WINS, life = Engine.LIFE })
    CreateThread(function()
        local last, acc, waiting = GetGameTimer(), 0.0, nil
        while M == this do
            Wait(0)
            if M ~= this then break end
            local now = GetGameTimer()
            local dt = now - last
            last = now
            DisableAllControlActions(0)
            DisableAllControlActions(2)
            HideHudAndRadarThisFrame()
            pad = readPad()
            if M.hide and DoesEntityExist(M.hide) then SetEntityLocallyInvisible(M.hide) end
            SetEntityHealth(M.ped, M.health)
            if M.id and now - M.beatAt >= 1000 then
                M.beatAt = now
                TriggerServerEvent('kakuge:beat', M.id)
            end
            local w = M.world
            Hazard.update(w)
            acc = math.min(acc + dt, 200.0)
            sendInput(w)
            local stuck = false
            while acc >= STEP do
                if not tick(w) then
                    stuck = true
                    acc = math.min(acc, STEP)
                    break
                end
                acc = acc - STEP
                sendInput(w)
            end
            if stuck then
                waiting = waiting or now
                if now - waiting > 300 then ui({ type = 'waiting', on = true }) end
                if now - waiting > GIVEUP then
                    TriggerServerEvent('kakuge:leave', M.id)
                    Match.stop('lost')
                    break
                end
            elseif waiting then
                waiting = nil
                ui({ type = 'waiting', on = false })
            end
            Film.send(w)
            View.draw(w, dt / 1000)
            hud(w)
            if w.phase == 'end' and w.pt == 0 then w.pt = 1 M.endAt = now + 900 end
            if M.endAt and now > M.endAt then
                if M.id then TriggerServerEvent('kakuge:done', M.id, w.winner) end
                Match.stop('end')
            end
        end
    end)
end

function Match.stop(reason)
    local m = M
    if not m then return end
    M = nil
    keys = 0
    SetNuiFocus(false, false)
    ui({ type = 'close' })
    Hazard.close()
    View.close()
    -- 本人は、いま見えている所にそのまま立つ
    View.release(m.ped)
    SetEntityHealth(m.ped, m.health)
    local f = m.world[m.me]
    local at = Stage.point(m.stage, f.x, 0)
    SetEntityCoordsNoOffset(m.ped, at.x, at.y, at.z + 1.0, false, false, false)
    RemoveAnimDict(ClipDict)
    Film.reset()
    TriggerServerEvent('kakuge:look')
    if m.done then m.done(m.world.winner, reason) end
end

function Match.debug()
    if not M then return end
    local w, out = M.world, {}
    for i = 1, 2 do
        local f, ped = w[i], View.shown(i)
        local name, t = Engine.pose(f)
        if f.face ~= 1 then name = name .. '_m' end
        local c, want = GetEntityCoords(ped), Stage.point(M.stage, f.x, f.y)
        local foot, head = GetPedBoneCoords(ped, 14201, 0.0, 0.0, 0.0), GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
        out[i] = ('%s/%s t=%.2f 再生=%s 時=%.2f x=%.2f 体力=%d ずれ=%.2f 足=%.2f 頭=%.2f'):format(f.state, name, t, tostring(IsEntityPlayingAnim(ped, ClipDict, name, 3)), GetEntityAnimCurrentTime(ped, ClipDict, name), f.x, f.life, #(c - want) - 1.0, foot.z - want.z, head.z - want.z)
    end
    return ('%s %d fps=%.0f 部屋=%.1f %s | %s | %s'):format(w.phase, w.frame, 1.0 / math.max(0.001, GetFrameTime()), M.stage.room, Hazard.info(), out[1], out[2])
end

exports('IsFighting', Match.active)
