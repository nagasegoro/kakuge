-- 覚えた必殺技と、試合に持っていくスロット。プレイヤーごとにサーバーの中(リソースの保存場所)に残す
Known = {}
local ALL = 0
for _, bit in pairs(Arts) do ALL = ALL | bit end

local function key(src, kind)
    local id = GetPlayerIdentifierByType(src, 'license2') or GetPlayerIdentifierByType(src, 'license')
    return id and kind .. ':' .. id
end

function Known.of(src)
    if not Config.LearnArts then return ALL end
    local k = key(src, 'arts')
    return (k and GetResourceKvpInt(k) or 0) & ALL | Config.StartArts
end

-- スロットの中身。{ 'cast', '-' } のように、空きは '-'。まだ選んでいなければ、覚えた技を順に入れる
function Known.slots(src)
    local known, k, out, used = Known.of(src), key(src, 'slots'), {}, {}
    local saved = k and GetResourceKvpString(k)
    if saved then
        for art in saved:gmatch('[^,]+') do
            if #out < Config.MaxArts then
                local ok = Arts[art] and known & Arts[art] ~= 0 and not used[art]
                out[#out + 1] = ok and art or '-'
                if ok then used[art] = true end
            end
        end
    else
        for _, art in ipairs(Npc.order) do
            if known & Arts[art] ~= 0 and #out < Config.MaxArts then out[#out + 1] = art end
        end
    end
    while #out < Config.MaxArts do out[#out + 1] = '-' end
    return out
end

-- スロットが技の数だけあるなら、選ばなくても全部使える
function Known.equipped(src)
    if Config.MaxArts >= #Npc.order then return Known.of(src) end
    local mask = 0
    for _, art in ipairs(Known.slots(src)) do mask = mask | (Arts[art] or 0) end
    return mask
end

function Known.show(src)
    local state = Player(src).state
    state:set('kakuge_known', Known.of(src), true)
    state:set('kakuge_slots', table.concat(Known.slots(src), ','), true)
    state:set('kakuge_arts', Known.equipped(src), true)
end

-- スロットに技を入れる('-' で空に)。ほかのスロットにある技なら、中身を入れ替える
function Known.put(src, slot, art)
    local k = key(src, 'slots')
    if not k or math.type(slot) ~= 'integer' or slot < 1 or slot > Config.MaxArts then return false end
    if art ~= '-' and (not Arts[art] or Known.of(src) & Arts[art] == 0) then return false end
    local slots = Known.slots(src)
    for i, had in ipairs(slots) do
        if art ~= '-' and had == art then slots[i] = slots[slot] end
    end
    slots[slot] = art
    SetResourceKvp(k, table.concat(slots, ','))
    Known.show(src)
    return true
end

function Known.teach(src, art)
    local k = key(src, 'arts')
    if not k or not Arts[art] or Known.of(src) & Arts[art] ~= 0 then return false end
    local slots = Known.slots(src)
    SetResourceKvpInt(k, GetResourceKvpInt(k) | Arts[art])
    local free
    for i, had in ipairs(slots) do if had == '-' then free = free or i end end
    if not free or not Known.put(src, free, art) then Known.show(src) end
    TriggerClientEvent('kakuge:art', src, art, free ~= nil)
    return true
end

function Known.forget(src)
    for _, kind in ipairs({ 'arts', 'slots' }) do
        local k = key(src, kind)
        if k then DeleteResourceKvp(k) end
    end
    Known.show(src)
end

RegisterNetEvent('kakuge:slot', function(slot, art) Known.put(source, slot, art) end)

-- NPC に勝つと、その NPC が使う技のうち、まだ覚えていないものを 1 つ、確率で覚える
local bouts = {}
RegisterNetEvent('kakuge:npc', function(net)
    local src = source
    bouts[src] = nil
    local ped = type(net) == 'number' and NetworkGetEntityFromNetworkId(net) or 0
    if not Config.LearnArts or ped == 0 or not DoesEntityExist(ped) or GetEntityType(ped) ~= 1 or IsPedAPlayer(ped) then return end
    if #(GetEntityCoords(ped) - GetEntityCoords(GetPlayerPed(src))) > 15.0 then return end
    local model = GetEntityModel(ped)
    bouts[src] = { at = GetGameTimer(), arts = Npc.arts(model), chance = Config.LearnChance[Npc.level(model)] or 0 }
end)

RegisterNetEvent('kakuge:npcwon', function()
    local src = source
    local bout = bouts[src]
    bouts[src] = nil
    -- 2 本取るには、どんなに早くても 12 秒はかかる
    if not bout or GetGameTimer() - bout.at < 12000 then return end
    local new = {}
    for _, art in ipairs(Npc.order) do
        if bout.arts & ~Known.of(src) & Arts[art] ~= 0 then new[#new + 1] = art end
    end
    if #new == 0 then return end
    if math.random() < bout.chance then Known.teach(src, new[math.random(#new)]) else TriggerClientEvent('kakuge:notice', src, 'missed') end
end)

exports('teachArt', function(src, art) return Known.teach(src, art) end)
exports('knowsArt', function(src, art) return Arts[art] ~= nil and Known.of(src) & Arts[art] ~= 0 end)

RegisterCommand('fightforget', function(src, args)
    local target = tonumber(args[1]) or src
    if target > 0 and GetPlayerName(target) then Known.forget(target) end
end, true)

AddEventHandler('playerJoining', function() Known.show(source) end)
AddEventHandler('playerDropped', function() bouts[source] = nil end)
CreateThread(function()
    for _, src in ipairs(GetPlayers()) do Known.show(tonumber(src)) end
end)
