-- 計算の結果を、人とカメラに写す
View = {}
local V = {}

-- 本人の動きがほかの処理に消され続けるときは、自分の画面だけの分身に代える
local function standIn(s)
    s.real, s.ped, s.clip, s.lost = s.ped, ClonePed(s.ped, false, false, true), nil, nil
    View.prepare(s.ped)
    if DevLog then DevLog('本人の動きが消えるので、分身に代えた') end
end

local function play(s, name, t)
    local ped = s.ped
    if s.clip ~= name then
        local quick = Moves[name] or Arts[name] or name == 'riposte' or name:find('^flurry') or name == 'hit' or name == 'hitlow' or name == 'chit' or name == 'guard' or name == 'cguard'
        TaskPlayAnim(ped, ClipDict, name, quick and 24.0 or 10.0, -10.0, -1, 1, t, false, false, false)
        s.clip = name
    end
    if IsEntityPlayingAnim(ped, ClipDict, name, 3) then
        s.lost = nil
        SetEntityAnimSpeed(ped, ClipDict, name, 0.0)
        SetEntityAnimCurrentTime(ped, ClipDict, name, math.min(0.999, t))
    else
        local now = GetGameTimer()
        s.lost = s.lost or now
        if now - s.lost > 600 and s.ped == PlayerPedId() then return standIn(s) end
        if now - s.lost > 150 and now - (s.retry or 0) > 150 then s.retry, s.clip = now, nil end
    end
end

View.play = play

-- 勝った人は、カメラのほうを向いて標準エモートをする。読み込めなければ false
local function celebrate(s, w, stage, emotes)
    if #emotes == 0 then return false end
    local e = emotes[(w.seed + w.round + w.last) % #emotes + 1]
    if not HasAnimDictLoaded(e[1]) then return false end
    local want, now = GetHeadingFromVector_2d(stage.dy, -stage.dx), GetGameTimer()
    local from = GetEntityHeading(s.ped)
    SetEntityHeading(s.ped, from + ((want - from + 180.0) % 360.0 - 180.0) * math.min(1.0, GetFrameTime() * 8.0))
    if s.clip ~= e[2] or not IsEntityPlayingAnim(s.ped, e[1], e[2], 3) and now - s.since > 400 then
        TaskPlayAnim(s.ped, e[1], e[2], 4.0, -4.0, -1, 1, 0.0, false, false, false)
        s.clip, s.since, s.lost = e[2], now, nil
    end
    return true
end

local function loadEmotes(v)
    for _, e in ipairs(Config.WinEmotes) do
        if DoesAnimDictExist(e[1]) then
            RequestAnimDict(e[1])
            local limit = GetGameTimer() + 5000
            while not HasAnimDictLoaded(e[1]) and GetGameTimer() < limit do Wait(50) end
            if HasAnimDictLoaded(e[1]) then
                v.loaded[#v.loaded + 1] = e[1]
                if v.closed then RemoveAnimDict(e[1]) return end
                local seconds = GetAnimDuration(e[1], e[2])
                if DevLog then DevLog(('エモート %s %.1f 秒'):format(e[2], seconds)) end
                if seconds > 0 then v.emotes[#v.emotes + 1] = e end
            end
        elseif DevLog then DevLog('エモート無し ' .. e[1]) end
    end
end

View.celebrate, View.loadEmotes = celebrate, loadEmotes

function View.prepare(ped)
    ClearPedTasksImmediately(ped)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    SetPedCanRagdoll(ped, false)
    SetEntityCollision(ped, false, false)
    FreezeEntityPosition(ped, true)
    SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
    SetPedLegIkMode(ped, 0)
end

function View.release(ped)
    if not DoesEntityExist(ped) then return end
    ClearPedTasksImmediately(ped)
    FreezeEntityPosition(ped, false)
    SetEntityCollision(ped, true, true)
    SetPedCanRagdoll(ped, true)
    SetEntityInvincible(ped, false)
    SetPedLegIkMode(ped, 2)
end

function View.open(stage, one, two)
    V = { stage = stage, { ped = one, ease = { late = 0 } }, { ped = two, ease = { late = 0 } }, shake = 0, far = 5.0, x = 0.0, emotes = {}, loaded = {} }
    local v = V
    CreateThread(function() loadEmotes(v) end)
    V.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamFov(V.cam, 38.0)
    View.draw(nil, 0)
    RenderScriptCams(true, true, 700, true, true)
end

function View.close()
    if V.cam then
        RenderScriptCams(false, true, 500, true, true)
        DestroyCam(V.cam, false)
    end
    for i = 1, 2 do
        if V[i] and V[i].real and DoesEntityExist(V[i].ped) then DeleteEntity(V[i].ped) end
    end
    for _, d in ipairs(V.loaded or {}) do RemoveAnimDict(d) end
    V.closed = true
    V = {}
end

function View.camera() return V.far or 5.0, V.x or 0.0 end

function View.shown(i) return V[i] and V[i].ped end

-- 強い当たりで、カメラを一瞬寄せる
function View.punch(n) V.punch = math.max(V.punch or 0.0, n) end

function View.shake(n) V.shake = math.max(V.shake or 0, n) end

-- fix = 通信対戦で、予想のずれをなめらかに消すための位置の差
function View.draw(w, dt, fix)
    local st = V.stage
    if not st then return end
    if w then
        for i = 1, 2 do
            local f, s = w[i], V[i]
            if DoesEntityExist(s.ped) then
                local at = Stage.point(st, f.x + (fix and fix[i][1] or 0.0), math.max(0.0, f.y + (fix and fix[i][2] or 0.0)))
                local jolt = w.stop > 0 and (f.state == 'hit' or f.state == 'blown') and (w.stop % 2 == 0 and 0.025 or -0.025) or 0.0
                -- 5 番目 = 動きを残す。false だと、プレイヤーだけ動きが取り消される
                SetEntityCoordsNoOffset(s.ped, at.x + st.dx * jolt, at.y + st.dy * jolt, at.z + 1.0, true, true, false)
                if s.real then
                    SetEntityCoordsNoOffset(s.real, at.x, at.y, at.z + 1.0, true, true, false)
                    SetEntityLocallyInvisible(s.real)
                end
                if f.state ~= 'win' or not celebrate(s, w, st, V.emotes) then
                    SetEntityHeading(s.ped, GetHeadingFromVector_2d(st.dx * f.face, st.dy * f.face))
                    local name, t = Engine.pose(f)
                    if fix then t = Sync.ease(s.ease, name, t, f.t, fix.again, dt) end
                    play(s, f.face == 1 and name or name .. '_m', t)
                end
            end
        end
    end
    if fix then fix.again = false end
    local a, b = w and w[1].x or -Engine.START, w and w[2].x or Engine.START
    local _, _, _, aspect = 0, 0, 0, GetAspectRatio(false)
    local wide = math.abs(b - a) + 2.3
    local far = math.max(4.0, wide / 2 / (math.tan(math.rad(19.0)) * aspect))
    if w and w.phase == 'over' and w.pt < 90 then far = far * 0.82 end
    local k = math.min(1.0, dt * 7.0)
    V.far = V.far + (math.min(far, st.room) - V.far) * k
    V.x = V.x + ((a + b) / 2 - V.x) * k
    V.shake = math.max(0, V.shake - dt * 4.0)
    V.punch = math.max(0.0, (V.punch or 0.0) - dt * 5.0)
    local near = V.far * (1.0 - 0.09 * V.punch)
    V.near = near
    local p = Stage.point(st, V.x, 0)
    local top = w and math.max(w[1].y, w[2].y) or 0.0
    local lift = top * 0.25 + math.max(0.0, top - 1.2) * 0.6
    V.lift = lift
    local sx, sz = (math.random() - 0.5) * V.shake * 0.10, (math.random() - 0.5) * V.shake * 0.10
    SetCamCoord(V.cam, p.x + st.dy * near + st.dx * sx, p.y - st.dx * near + st.dy * sx, p.z + 1.12 + lift + sz)
    PointCamAtCoord(V.cam, p.x + st.dx * sx, p.y + st.dy * sx, p.z + 1.08 + lift + sz)
end

function View.bone(face, part)
    if part == 'head' then return 31086 end
    if part == 'foot' then return face == 1 and 14201 or 52301 end
    return face == 1 and 57005 or 18905
end

-- 技を出している手(part = 'foot' なら前の足・'head' なら頭)の位置
function View.hand(i, face, x, part)
    local p = GetPedBoneCoords(V[i].ped, View.bone(face, part), part and 0.0 or 0.12, 0.02, 0.0)
    local ok, sx, sy = GetScreenCoordFromWorldCoord(p.x, p.y, p.z)
    if ok then return sx, sy end
    return View.screen(x, 1.2)
end

-- 画面の外だとゲームの命令は位置を返さないので、カメラの位置から計算する
function View.screen(x, y)
    local p = Stage.point(V.stage, x, y)
    local ok, sx, sy = GetScreenCoordFromWorldCoord(p.x, p.y, p.z)
    if ok then return sx, sy end
    local tall = 2 * math.tan(math.rad(19.0)) * (V.near or V.far)
    return 0.5 + (x - V.x) / (tall * GetAspectRatio(false)), 0.5 - (y - 1.08 - (V.lift or 0.0)) / tall
end
