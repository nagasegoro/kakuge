-- 近くの人の試合を、自分の画面で再現する。本物の 2 人は隠し、分身に同じ動きをさせる
-- Film = 戦っている側。今の形を 1 回と、そのあとの入力を送る(見ている人がいるときだけ)
Film = {}
local want, tape, from
local BATCH = 24 -- 12 コマ分ずつ送る

function Film.reset() want, tape = nil, nil end

function Film.add(a, b)
    if tape then tape[#tape + 1], tape[#tape + 2] = a, b end
end

local function flush(w)
    if #tape > 0 then TriggerServerEvent('kakuge:tape', from, tape) end
    tape, from = {}, w.frame
end

function Film.send(w)
    if tape and (want or #tape >= BATCH) then flush(w) end
    if want then
        want, tape, from = nil, {}, w.frame
        TriggerServerEvent('kakuge:snap', Engine.pack(w))
    end
end

RegisterNetEvent('kakuge:film', function(on)
    if on then want = true else Film.reset() end
end)

Crowd = {}
local STEP, AHEAD = 1000 / 60, 15
local shows, hidden, running, drawn = {}, {}, false, false

local function find(who)
    if who.player then
        local id = GetPlayerFromServerId(who.player)
        return id ~= -1 and GetPlayerPed(id) or 0
    end
    return NetworkDoesNetworkIdExist(who.net) and NetworkGetEntityFromNetworkId(who.net) or 0
end

local function remove(id)
    local s = shows[id]
    if not s then return end
    shows[id] = nil
    for i = 1, 2 do
        if s[i].real then hidden[s[i].real] = nil end
        if s[i].ped and DoesEntityExist(s[i].ped) then DeleteEntity(s[i].ped) end
    end
end

function Crowd.clear()
    for id in pairs(shows) do remove(id) end
end

function Crowd.hides(ped) return hidden[ped] ~= nil end

-- 分身を用意し、本物を隠す。本物がまだ届いていなければ false
local function cast(s, p)
    local real = find(p.who)
    if real == 0 or not DoesEntityExist(real) then return p.ped ~= nil end
    if not p.ped or not DoesEntityExist(p.ped) then
        p.ped, p.clip = ClonePed(real, false, false, true), nil
        if not DoesEntityExist(p.ped) then p.ped = nil return false end
        SetEntityVisible(p.ped, true, false)
        View.prepare(p.ped)
    end
    if p.real and p.real ~= real then hidden[p.real] = nil end
    p.real, hidden[real] = real, true
    SetEntityLocallyInvisible(real)
    return true
end

local function pose(s, i)
    local f, p, st = s.world[i], s[i], s.stage
    if not cast(s, p) then return end
    local at = Stage.point(st, f.x, f.y)
    local jolt = s.world.stop > 0 and (f.state == 'hit' or f.state == 'blown') and (s.world.stop % 2 == 0 and 0.025 or -0.025) or 0.0
    SetEntityCoordsNoOffset(p.ped, at.x + st.dx * jolt, at.y + st.dy * jolt, at.z + 1.0, true, true, false)
    if f.state == 'win' and View.celebrate(p, s.world, st, s.emotes) then return end
    SetEntityHeading(p.ped, GetHeadingFromVector_2d(st.dx * f.face, st.dy * f.face))
    local name, t = Engine.pose(f)
    View.play(p, f.face == 1 and name or name .. '_m', t)
end

-- 見る向きから、画面での位置・大きさ・左右を出す。物の陰と画面の外は出さない
local function eye(s, now)
    local cam, st = GetFinalRenderedCamCoord(), s.stage
    local mid = Stage.point(st, (s.world[1].x + s.world[2].x) / 2, 1.2)
    if now > (s.looked or 0) then
        s.looked = now + 250
        local _, hit = GetShapeTestResult(StartExpensiveSynchronousShapeTestLosProbe(cam.x, cam.y, cam.z, mid.x, mid.y, mid.z, 1 | 16, PlayerPedId(), 7))
        s.blocked = hit == 1 or hit == true
    end
    local far = #(cam - mid)
    s.loud = math.max(0.0, 1.0 - far / 45.0) ^ 2 * (s.blocked and 0.5 or 1.0)
    s.zoom = math.max(0.05, math.min(1.6, 5.0 * math.tan(math.rad(19.0)) / (math.max(0.5, far) * math.tan(math.rad(GetFinalRenderedCamFov() / 2)))))
    -- 試合の線が、画面でどれだけ横を向いているか
    local r = math.rad(GetFinalRenderedCamRot(2).z)
    s.along = st.dx * math.cos(r) + st.dy * math.sin(r)
end

local function place(s, x, y)
    if s.blocked then return end
    local p = Stage.point(s.stage, x, y)
    local ok, sx, sy = GetScreenCoordFromWorldCoord(p.x, p.y, p.z)
    if ok then return sx, sy end
end

local function limb(s, i, face, part)
    local ped = s[i].ped
    if not ped or s.blocked then return end
    local p = GetPedBoneCoords(ped, View.bone(face, part), part and 0.0 or 0.12, 0.02, 0.0)
    local ok, sx, sy = GetScreenCoordFromWorldCoord(p.x, p.y, p.z)
    if ok then return sx, sy end
end

local function turn(s, side) return (side or 1) * (s.along < 0 and -1 or 1) end

local function update(s, dt, now, events, shots)
    local w = s.world
    eye(s, now)
    if not s.rolling and (#s.tape >= AHEAD * 2 or s.over) then s.rolling = true end
    s.acc = s.rolling and math.min(s.acc + dt * (#s.tape > 80 and 1.5 or 1.0), 250.0) or 0.0
    while s.acc >= STEP do
        s.acc = s.acc - STEP
        if s.at * 2 + 2 > #s.tape then
            s.acc = 0.0
            if s.over then return false end
            s.rolling = false
            break
        end
        Engine.step(w, s.tape[s.at * 2 + 1], s.tape[s.at * 2 + 2])
        s.at = s.at + 1
        for _, e in ipairs(w.events) do
            local x, y
            if e.x then x, y = place(s, e.x, e.y or 0.1) end
            events[#events + 1] = { kind = e.kind, strong = e.strong, wave = e.wave, side = turn(s, e.side), x = x, y = y, up = e.y or 0.1, zoom = s.zoom, loud = s.loud }
        end
        for _, strong in ipairs(Match.swings(w, s.swing)) do events[#events + 1] = { kind = 'swing', strong = strong, loud = s.loud } end
    end
    if s.at > 0 then
        s.tape = table.move(s.tape, s.at * 2 + 1, #s.tape, 1, {})
        s.at = 0
    end
    pose(s, 1)
    pose(s, 2)
    for _, v in ipairs(Match.glows(w, function(x, y) return place(s, x, y) end, function(i, face, _, part) return limb(s, i, face, part) end)) do
        if v.x then
            v.side, v.zoom = turn(s, v.side), s.zoom
            v.fly = v.fly and math.abs(s.along) > 0.5
            shots[#shots + 1] = v
        end
    end
    return true
end

local function run()
    if running then return end
    running = true
    CreateThread(function()
        local last = GetGameTimer()
        while next(shows) and not Match.active() do
            Wait(0)
            if Match.active() then break end
            local now, events, shots = GetGameTimer(), {}, {}
            for id, s in pairs(shows) do
                local ok, on = pcall(update, s, now - last, now, events, shots)
                if not ok then print('kakuge crowd: ' .. tostring(on)) end
                if not ok or not on or now - s.heard > 15000 then remove(id) end
            end
            last = now
            if #events > 0 or #shots > 0 or drawn then SendNUIMessage({ type = 'crowd', events = events, shots = shots }) end
            drawn = #shots > 0
        end
        Crowd.clear()
        if drawn and not Match.active() then SendNUIMessage({ type = 'crowd', events = {}, shots = {} }) end
        running, drawn = false, false
    end)
end

RegisterNetEvent('kakuge:show', function(id, info, text)
    if Match.active() then return end
    local w = Engine.unpack(text)
    if not w then return end
    remove(id)
    -- 動きを読み込む間に届く入力もためておくので、先に登録する
    shows[id] = { stage = info.stage, world = w, { who = info[1] }, { who = info[2] }, tape = {}, at = 0, acc = 0.0, swing = {}, emotes = {}, loaded = {}, heard = GetGameTimer() }
    if not Match.loadAnims() then return remove(id) end
    local s = shows[id]
    if not s then return end
    CreateThread(function() View.loadEmotes(s) end)
    run()
end)

RegisterNetEvent('kakuge:tape', function(id, start, list)
    local s = shows[id]
    if not s then return end
    -- 抜けがあると、続きを正しく計算できない
    if start ~= s.world.frame + #s.tape // 2 - s.at then
        remove(id)
        return TriggerServerEvent('kakuge:look')
    end
    s.heard = GetGameTimer()
    for _, v in ipairs(list) do s.tape[#s.tape + 1] = v end
end)

RegisterNetEvent('kakuge:hide', function(id, now)
    if now then remove(id) elseif shows[id] then shows[id].over = true end
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then Crowd.clear() end
end)
