-- 1 試合の進行。60 分の 1 秒ごとに計算を進める。通信対戦の同期は client/sync.lua
Match = {}
local STEP = 1000 / 60
local GIVEUP = (math.max(3, Config.LostSeconds) + 5) * 1000 -- サーバーが先に「途絶えた人の負け」を決められるよう、それより長く待つ
local M
local keys, pad = 0, 0

local function ui(data) SendNUIMessage(data) end

-- M.flip = 画面の左右が、計算の左右と逆(申し込まれた人)
local function swap(i) return M.flip and (i == 1 or i == 2) and 3 - i or i end

local function look(w) return M.flip and Engine.mirror(w) or w end

local function myInput()
    local bits = keys | pad
    return M.flip and bits & ~3 | (bits & 1) << 1 | (bits & 2) >> 1 or bits
end

function Match.active() return M ~= nil end

RegisterNUICallback('keys', function(d, cb)
    keys = tonumber(d.bits) or 0
    cb('ok')
end)

RegisterNUICallback('quit', function(_, cb)
    cb('ok')
    if M then
        if M.id and M.sure.phase == 'end' then TriggerServerEvent('kakuge:done', M.id, M.sure.winner)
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
        if m and f.t == math.max(1, m.startup - 4) and seen[i] ~= f.t then out[#out + 1] = { kind = 'swing', strong = not m.weak, target = i } end
        seen[i] = m and f.t or nil
    end
    return out
end

local function report(events)
    for _, e in ipairs(events) do
        local msg = { type = 'event', kind = e.kind, strong = e.strong, side = e.side and M.flip and -e.side or e.side, combo = e.combo, target = swap(e.target), winner = swap(e.winner), perfect = e.perfect, wave = e.wave, counter = e.counter, tech = e.tech, round = e.round, me = M.watch and 0 or swap(M.me) }
        if e.x then
            msg.x, msg.y = View.screen(M.flip and -e.x or e.x, e.y or 0.1)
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
        end
    end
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

local function tick()
    if M.sync then
        local events = Sync.step(M.sync)
        if not events then return false end
        report(events)
        return true
    end
    local w = M.world
    if M.watch then
        for i = 1, 2 do if M.watch.full[i] then w[i].energy = Energy.max end end
    end
    local a, b = M.rival and Cpu.think(M.rival, w, 1) or keys | pad, Cpu.think(M.cpu, w, 2)
    Engine.step(w, a, b)
    Film.add(a, b)
    report(w.events)
    report(Match.swings(w, M.swing))
    return true
end

-- 自分の入力を送る。変わったときはすぐ、変わらないときは 33 ミリ秒ごと。多すぎるとサーバーに捨てられるので、1 秒に 40 回まで
local function sendInput(now)
    local s = M.sync
    if not s then return end
    M.fresh = Sync.write(s, myInput()) or M.fresh
    if #s.out == 0 or M.room < 1 or not M.fresh and now - M.sentAt < 33 then return end
    local from, list = Sync.take(s)
    TriggerServerEvent('kakuge:input', M.id, from, list, s.world.frame, s.lead)
    M.fresh, M.sentAt, M.room = false, now, M.room - 1
end

-- 届いた入力を反映する。予想が外れていれば world が入れ替わる
local function settle()
    if not M.sync then return end
    report(Sync.settle(M.sync))
    M.world = M.sync.world
end

function Match.input(from, list, at, lead)
    if M and M.sync then Sync.receive(M.sync, from, list, at, lead) end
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
    M = { watch = watch, rival = watch and Cpu.new(watch.level, GetGameTimer() + 977, watch.full[1]) or nil, id = opts.id, me = opts.me, swing = {}, sentAt = 0, room = 5, beatAt = 0, foe = opts.foe, hide = opts.hide, done = opts.done, ped = ped, health = GetEntityHealth(ped),
          cpu = not opts.id and Cpu.new(opts.level, GetGameTimer(), watch and watch.full[2]) or nil, world = Engine.new(opts.seed, opts.stage.wall, opts.stage.gap, opts.arts), stage = opts.stage }
    local this = M
    keys = 0
    Crowd.clear()
    Film.reset()
    M.sure, M.flip = M.world, opts.me == 2
    if M.id then
        M.sync = Sync.new(M.sure, M.me, opts.delay, { swings = Match.swings, sure = function(w, a, b)
            Film.add(a, b)
            if w.frame % 120 == 0 then TriggerServerEvent('kakuge:sum', this.id, w.frame, Engine.sum(w)) end
        end })
        M.world = M.sync.world
    end
    View.prepare(ped)
    View.prepare(opts.foe)
    View.open(opts.stage, ped, opts.foe)
    local skip = { [ped] = true, [opts.foe] = true }
    if opts.hide then skip[opts.hide] = true end
    Ring.open(opts.stage, skip)
    SetNuiFocus(true, false)
    ui({ type = 'open', lang = Config.Locale == 'ja' and 'ja' or 'en', inputs = Info.inputs(), arts = opts.arts and opts.arts[opts.me] or 127, names = opts.names, cards = opts.cards, effect = Config.EffectSize, me = watch and 0 or 1, wins = Engine.WINS, life = Engine.LIFE })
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
            M.room = math.min(5, M.room + dt * 0.04)
            settle()
            Ring.update()
            acc = math.min(acc + dt * (M.sync and Sync.rate(M.sync) or 1.0), 200.0)
            sendInput(now)
            local stuck = false
            while acc >= STEP do
                if not tick() then
                    stuck = true
                    acc = math.min(acc, STEP)
                    break
                end
                acc = acc - STEP
                sendInput(now)
            end
            local w = look(M.world)
            if M.sync then Sync.count(M.sync, dt, stuck) end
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
            Film.send(M.sure)
            if M.sync then Sync.fade(M.sync, dt / 1000) end
            View.draw(w, dt / 1000, M.sync and Sync.fixes(M.sync, M.flip))
            hud(w)
            if M.sure.phase == 'end' and not M.endAt then M.endAt = now + 900 end
            if M.endAt and now > M.endAt then
                if M.id then TriggerServerEvent('kakuge:done', M.id, M.sure.winner) end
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
    Ring.close()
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
    if m.sync then print(('[kakuge %s] %s'):format(GetResourceMetadata(GetCurrentResourceName(), 'version', 0), Sync.report(m.sync))) end
    if m.done then m.done(m.sure.winner, reason) end
end

function Match.debug()
    if not M then return end
    local w, out = look(M.world), {}
    for i = 1, 2 do
        local f, ped = w[i], View.shown(i)
        local name, t = Engine.pose(f)
        if f.face ~= 1 then name = name .. '_m' end
        local c, want = GetEntityCoords(ped), Stage.point(M.stage, f.x, f.y)
        local foot, head = GetPedBoneCoords(ped, 14201, 0.0, 0.0, 0.0), GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
        out[i] = ('%s/%s t=%.2f 再生=%s 時=%.2f x=%.2f 体力=%d ずれ=%.2f 足=%.2f 頭=%.2f'):format(f.state, name, t, tostring(IsEntityPlayingAnim(ped, ClipDict, name, 3)), GetEntityAnimCurrentTime(ped, ClipDict, name), f.x, f.life, #(c - want) - 1.0, foot.z - want.z, head.z - want.z)
    end
    return ('%s %d fps=%.0f 部屋=%.1f | %s | %s'):format(w.phase, w.frame, 1.0 / math.max(0.001, GetFrameTime()), M.stage.room, out[1], out[2])
end

exports('IsFighting', Match.active)
