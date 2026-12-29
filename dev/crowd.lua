-- 開発用。まわりの人からどう見えるかを 1 人で確かめる。/fightcrowd で NPC 2 人の試合が目の前で始まり、もう一度で終わり。使うときは client_scripts に、crowd_server.lua を server_scripts に足す
local on
local function say(text) SendNUIMessage({ type = 'notice', text = text }) end

RegisterCommand('fightcrowd', function()
    if on then on = nil return end
    if Match.active() then return end
    CreateThread(function()
        local me = PlayerPedId()
        local at, fwd = GetEntityCoords(me), GetEntityForwardVector(me)
        local side = vector3(fwd.y, -fwd.x, 0.0)
        local stage = Stage.find(at + fwd * 5.0 - side, at + fwd * 5.0 + side)
        if not stage then return say('ここは狭いか、平らではありません') end
        local peds, nets = {}, {}
        for i, model in ipairs({ `a_m_y_hipster_01`, `a_m_y_skater_01` }) do
            RequestModel(model)
            local limit = GetGameTimer() + 8000
            while not HasModelLoaded(model) and GetGameTimer() < limit do Wait(0) end
            local p = Stage.point(stage, i == 1 and -1.5 or 1.5, 0)
            peds[i] = CreatePed(4, model, p.x, p.y, p.z, 0.0, true, true)
            SetModelAsNoLongerNeeded(model)
            SetBlockingOfNonTemporaryEvents(peds[i], true)
            FreezeEntityPosition(peds[i], true)
            nets[i] = NetworkGetNetworkIdFromEntity(peds[i])
        end
        local mine = {}
        on = mine
        Film.reset()
        Wait(500)
        TriggerServerEvent('kakuge:devcrowd', stage, nets[1], nets[2])
        local w = Engine.new(GetGameTimer(), stage.wall, stage.gap)
        local a, b, last, acc = Cpu.new(3, 11, true), Cpu.new(3, 977, true), GetGameTimer(), 0.0
        while on == mine and w.phase ~= 'end' and not Match.active() do
            Wait(0)
            local now = GetGameTimer()
            acc, last = math.min(200.0, acc + now - last), now
            while acc >= 1000 / 60 do
                acc = acc - 1000 / 60
                local x, y = Cpu.think(a, w, 1), Cpu.think(b, w, 2)
                Engine.step(w, x, y)
                Film.add(x, y)
            end
            Film.send(w)
        end
        TriggerServerEvent('kakuge:over')
        Film.reset()
        Wait(1500)
        for _, p in ipairs(peds) do if DoesEntityExist(p) then DeleteEntity(p) end end
        if on == mine then on = nil end
    end)
end, false)
