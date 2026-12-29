-- 戦っている所を通る車と通行人。自分の画面で見た接触を、入力の数に足して計算へ渡す(通信対戦でも結果がそろう)
-- 足す数: 256 当たった・512 右向き・1024 の位 0〜3 = 強さ(0 よろける・1〜3 はねられる)
Hazard = {}
local H
local HOLD, SPEEDS = 250, { 2.5, 7.0, 14.0 }
local STYLE, CARELESS = 786603, 786601

local function axis(at)
    local st = H.stage
    local x, y = at.x - st.x, at.y - st.y
    return x * st.dx + y * st.dy, x * st.dy - y * st.dx
end

local function control(e)
    if not NetworkGetEntityIsNetworked(e) or NetworkHasControlOfEntity(e) then return true end
    NetworkRequestControlOfEntity(e)
    return false
end

local function touch(i, side, level)
    H.bits[i], H.till[i] = 256 | (side > 0 and 512 or 0) | level << 10, GetGameTimer() + HOLD
end

local function knock(ped, side, power)
    H.knocked[ped] = GetGameTimer() + 1500
    if not control(ped) then return end
    local st = H.stage
    SetPedToRagdoll(ped, 1800, 2600, 0, false, false, false)
    SetEntityVelocity(ped, st.dx * side * power, st.dy * side * power, power * 0.45)
end

-- ほかのプレイヤーが近くにいるときは、車の運転を変えない(巻き込まないため)
local function alone()
    for _, id in ipairs(GetActivePlayers()) do
        local ped = GetPlayerPed(id)
        if not H.skip[ped] and #(GetEntityCoords(ped) - H.at) < 80.0 then return false end
    end
    return true
end

local function scan()
    H.cars, H.peds = {}, {}
    local free = alone()
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if #(GetEntityCoords(v) - H.at) < 60.0 then
            local model = GetEntityModel(v)
            if not H.size[model] then
                local a, b = GetModelDimensions(model)
                H.size[model] = { a, b }
            end
            H.cars[#H.cars + 1] = { v, H.size[model] }
            local driver = GetPedInVehicleSeat(v, -1)
            if free and H.rolled[v] == nil and driver ~= 0 and not IsPedAPlayer(driver) and GetEntityPopulationType(v) ~= 7 and control(driver) then
                H.rolled[v] = math.random() < Config.CarelessDrivers and driver or false
                if H.rolled[v] then TaskVehicleDriveWander(driver, v, 14.0, CARELESS) end
            end
        end
    end
    for _, p in ipairs(GetGamePool('CPed')) do
        if not H.skip[p] and #(GetEntityCoords(p) - H.at) < H.stage.wall + 6.0 and IsPedHuman(p) and not IsPedAPlayer(p) and GetEntityPopulationType(p) ~= 7 and not IsPedInAnyVehicle(p, true) and not IsPedDeadOrDying(p, true) then
            H.peds[#H.peds + 1] = p
        end
    end
end

local function car(w, v, size, now)
    local vel, speed = GetEntityVelocity(v), GetEntitySpeed(v)
    local at = GetEntityCoords(v)
    local s, d = axis(at)
    local vs, vd = vel.x * H.stage.dx + vel.y * H.stage.dy, vel.x * H.stage.dy - vel.y * H.stage.dx
    if math.abs(s) < H.stage.wall + 8.0 and math.abs(d) < 8.0 then
        for i = 1, 2 do
            local f = w[i]
            local o = GetOffsetFromEntityGivenWorldCoords(v, Stage.point(H.stage, f.x, f.y))
            local a, b = size[1], size[2]
            if o.x > a.x - 0.2 and o.x < b.x + 0.2 and o.y > a.y - 0.2 and o.y < b.y + 0.2 and o.z < b.z - 0.45 and o.z + 1.7 > a.z then
                local level = speed < SPEEDS[1] and 0 or speed < SPEEDS[2] and 1 or speed < SPEEDS[3] and 2 or 3
                if GetVehicleClass(v) == 13 then level = math.min(level, 1) end
                touch(i, math.abs(vs) > 1.0 and vs or f.x - s, level)
            end
        end
    end
    -- 止まった車がカメラの前をふさいだら、透かす
    local far, x = View.camera()
    local blocking = speed < 1.5 and d > 1.3 and d < far + 2.0 and math.abs(s - x) < 6.0
    if blocking and not H.faded[v] then SetEntityAlpha(v, 70, false) H.faded[v] = true
    elseif not blocking and H.faded[v] then ResetEntityAlpha(v) H.faded[v] = nil end
    if speed > 4.0 then
        for t = 0.2, 1.7, 0.25 do
            local ps, pd = s + vs * t, d + vd * t
            if math.abs(pd) < 1.6 and math.abs(ps) < H.stage.wall + 0.5 then
                if not H.warned[v] or now - H.warned[v] > 6000 then
                    H.warned[v] = now
                    local side = math.abs(vs) > math.abs(vd) and (vs > 0 and 0.08 or 0.92) or math.max(0.08, math.min(0.92, (View.screen(ps, 0))))
                    SendNUIMessage({ type = 'warn', x = side })
                    local driver = GetPedInVehicleSeat(v, -1)
                    if driver ~= 0 and not IsPedAPlayer(driver) then StartVehicleHorn(v, 900, `HELDDOWN`, false) end
                end
                break
            end
        end
    end
end

local function passer(w, ped, now)
    if not DoesEntityExist(ped) or (H.knocked[ped] or 0) > now or IsPedRagdoll(ped) then return end
    local at = GetEntityCoords(ped)
    local s, d = axis(at)
    if math.abs(d) > 0.6 or math.abs(at.z - 1.0 - H.stage.z) > 1.3 then return end
    for i = 1, 2 do
        local shot = w.shots[i]
        if shot and math.abs(shot.x - s) < 0.4 then return knock(ped, shot.dir, 4.0) end
        local f = w[i]
        local m = (f.state == 'attack' or f.state == 'airattack') and Moves[f.move]
        if m and f.t >= m.startup and f.t < m.startup + m.active then
            local reach = (s - f.x) * f.face
            if reach > m.box[1] - 0.25 and reach < m.box[2] + 0.25 then
                knock(ped, f.face, m.weak and 2.5 or 5.0)
                local x, y = View.screen(s, 1.2)
                SendNUIMessage({ type = 'event', kind = 'hit', strong = not m.weak, side = f.face, x = x, y = y })
                return
            end
        end
        if math.abs(f.x - s) < 0.5 and math.abs(d) < 0.45 and f.y < 1.0 then
            local side = f.x >= s and 1 or -1
            if f.state == 'blown' then
                knock(ped, f.vx >= 0 and 1 or -1, 4.0)
            elseif f.state ~= 'down' and GetEntitySpeed(ped) > 0.4 then
                touch(i, side, 0)
                knock(ped, -side, 1.5)
            end
            return
        end
    end
end

function Hazard.open(stage, skip)
    if not Config.Hazards then return end
    H = { stage = stage, at = vector3(stage.x, stage.y, stage.z), skip = skip, bits = { 0, 0 }, till = { 0, 0 }, cars = {}, peds = {}, size = {}, rolled = {}, knocked = {}, faded = {}, warned = {}, next = 0 }
end

function Hazard.update(w)
    if not H then return end
    local now = GetGameTimer()
    if now >= H.next then
        H.next = now + 250
        scan()
    end
    if w.phase ~= 'fight' then return end
    for _, c in ipairs(H.cars) do
        if DoesEntityExist(c[1]) then car(w, c[1], c[2], now) end
    end
    for _, p in ipairs(H.peds) do passer(w, p, now) end
end

function Hazard.bits(i)
    return H and GetGameTimer() < H.till[i] and H.bits[i] or 0
end

function Hazard.info()
    return H and ('車 %d 人 %d'):format(#H.cars, #H.peds) or '影響なし'
end

function Hazard.close()
    if not H then return end
    for v in pairs(H.faded) do if DoesEntityExist(v) then ResetEntityAlpha(v) end end
    for v, driver in pairs(H.rolled) do
        if driver and DoesEntityExist(v) and DoesEntityExist(driver) and GetPedInVehicleSeat(v, -1) == driver and control(driver) then TaskVehicleDriveWander(driver, v, 14.0, STYLE) end
    end
    H = nil
end
