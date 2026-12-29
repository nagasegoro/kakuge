-- 開発用。NPC どうしの試合を観戦する。使うときは fxmanifest.lua の client_scripts に足す(ふだんは読み込まない)
-- /fightwatch [左の強さ 1〜3] [右の強さ 1〜3] [左の技] [右の技]。技を書くと、その人はその技だけを使い、ゲージが減らない
local MODELS = { `a_m_y_hipster_01`, `a_m_y_business_01`, `a_m_y_skater_01`, `a_m_m_bevhills_02`, `a_f_y_hipster_02`, `a_f_y_fitness_01`, `a_m_y_beach_01`, `g_m_y_lost_01` }

local function say(text) SendNUIMessage({ type = 'notice', text = text }) end

local function spawn(model, at)
    RequestModel(model)
    local limit = GetGameTimer() + 8000
    while not HasModelLoaded(model) and GetGameTimer() < limit do Wait(0) end
    if not HasModelLoaded(model) then return 0 end
    local ped = CreatePed(4, model, at.x, at.y, at.z, 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    return ped
end

local starting
local function watch(args)
    local levels, names = {}, {}
    for _, a in ipairs(args) do
        a = a:lower()
        local n = math.tointeger(tonumber(a))
        if n and n >= 1 and n <= 3 then levels[#levels + 1] = n
        elseif Arts[a] or a == 'all' or a == 'none' then names[#names + 1] = a
        else return say('使えない言葉です: ' .. a .. '(技は ' .. table.concat(Npc.order, ' ') .. ' all none)') end
    end
    local me = PlayerPedId()
    if IsPedInAnyVehicle(me, true) or IsPedDeadOrDying(me, true) then return say('乗り物から降りて試してください') end
    local at = GetEntityCoords(me)
    local stage = Stage.find(at, at + GetEntityForwardVector(me) * 2.0)
    if not stage then return say('ここは狭いか、平らではありません。広い場所で試してください') end
    if not Match.loadAnims() then return say('動きを読み込めませんでした') end
    local arts, full, shown = {}, {}, {}
    for i = 1, 2 do
        local a = names[i] or names[1] and 'none' or 'all'
        arts[i] = 0
        for art, bit in pairs(Arts) do if a == 'all' or a == art then arts[i] = arts[i] | bit end end
        full[i] = Arts[a] ~= nil
        levels[i] = levels[i] or levels[1] or 3
        shown[i] = ('%s %s'):format(('★'):rep(levels[i]), a)
    end
    local first = math.random(#MODELS)
    local one = spawn(MODELS[first], Stage.point(stage, -Engine.START, 0))
    local two = spawn(MODELS[(first + math.random(#MODELS - 1) - 1) % #MODELS + 1], Stage.point(stage, Engine.START, 0))
    local function clean()
        for _, ped in ipairs({ one, two }) do if DoesEntityExist(ped) then DeleteEntity(ped) end end
    end
    if one == 0 or two == 0 then clean() return say('NPC を出せませんでした') end
    View.prepare(me)
    Match.start({ watch = { ped = one, level = levels[1], full = full }, stage = stage, me = 1, foe = two, hide = me, names = shown, level = levels[2], arts = arts, seed = GetGameTimer(), done = function()
        clean()
        View.release(me)
    end })
end

RegisterCommand('fightwatch', function(_, args)
    if starting or Match.active() then return end
    CreateThread(function()
        starting = true
        local ok, err = pcall(watch, args)
        starting = false
        if not ok then print('fightwatch: ' .. tostring(err)) end
    end)
end, false)
TriggerEvent('chat:addSuggestion', '/fightwatch', 'NPC どうしの試合を観戦する(開発用)。Esc で終わる', {
    { name = '強さ', help = '1〜3。2 つ書くと左・右。省くと 3' },
    { name = '技', help = table.concat(Npc.order, ' ') .. ' all none。2 つ書くと左・右' },
})
