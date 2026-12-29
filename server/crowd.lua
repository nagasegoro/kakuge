-- 近くにいる人にも試合を見せる。戦っている 1 人が送る「今の形」と「そのあとの入力」を、近くの人へ配る。計算と表示は、見る人の画面で行う
Shows = {}
local shows, lastId, running = {}, 0, false

local function number(v) return type(v) == 'number' and v == v and v end

function Shows.fits(s, src)
    if type(s) ~= 'table' or type(s.heights) ~= 'table' or #s.heights ~= 25 then return false end
    for _, k in ipairs({ 'x', 'y', 'z', 'dx', 'dy', 'room', 'wall', 'gap' }) do
        if not number(s[k]) then return false end
    end
    if s.wall < 4.0 or s.wall > 9.1 or s.gap < 3.0 or s.gap > 7.0 then return false end
    for _, h in ipairs(s.heights) do
        if not number(h) or math.abs(h - s.z) > 1.5 then return false end
    end
    return #(GetEntityCoords(GetPlayerPed(src)) - vector3(s.x, s.y, s.z)) < 15.0
end

local function hide(show, src)
    if show.viewers[src] == true then TriggerClientEvent('kakuge:hide', src, show.id, true) end
    show.viewers[src] = nil
end

local function fighting(src)
    for host, s in pairs(shows) do
        if not s.own and (host == src or s.two.player == src) then return true end
    end
    return false
end

local function update(host, s)
    local ask, any, at = false, false, vector3(s.stage.x, s.stage.y, s.stage.z)
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        local ped = GetPlayerPed(src)
        local reach = Config.CrowdRange + (s.viewers[src] and 15.0 or 0.0)
        if ped ~= 0 and (s.own or not fighting(src)) and GetPlayerRoutingBucket(src) == GetPlayerRoutingBucket(host) and #(GetEntityCoords(ped) - at) < reach then
            any = true
            if s.viewers[src] ~= true then s.viewers[src], ask = 'wait', true end
        elseif s.viewers[src] then hide(s, src) end
    end
    if ask then TriggerClientEvent('kakuge:film', host, true)
    elseif not any and s.filming then s.filming = false TriggerClientEvent('kakuge:film', host, false) end
end

-- one・two = { player = 番号 } か { net = NPC のネットワーク番号 }。own = 送り主にも見せる(開発用)
function Shows.open(host, stage, one, two, own)
    if not Config.Crowd then return end
    Shows.close(host)
    lastId = lastId + 1
    shows[host] = { id = lastId, stage = stage, one = one, two = two, own = own, viewers = {} }
    if running then return end
    running = true
    CreateThread(function()
        while next(shows) do
            for h, s in pairs(shows) do update(h, s) end
            Wait(1000)
        end
        running = false
    end)
end

function Shows.close(host)
    local s = shows[host]
    if not s then return end
    shows[host] = nil
    for src, state in pairs(s.viewers) do
        if state == true then TriggerClientEvent('kakuge:hide', src, s.id) end
    end
end

RegisterNetEvent('kakuge:begin', function(stage, net)
    local src = source
    local ped = type(net) == 'number' and NetworkGetEntityFromNetworkId(net) or 0
    if ped == 0 or not DoesEntityExist(ped) or GetEntityType(ped) ~= 1 or IsPedAPlayer(ped) or not Shows.fits(stage, src) then return end
    if #(GetEntityCoords(ped) - GetEntityCoords(GetPlayerPed(src))) > 25.0 then return end
    if shows[src] and shows[src].two.player then return end
    Shows.open(src, stage, { player = src }, { net = net })
end)

RegisterNetEvent('kakuge:over', function()
    local s = shows[source]
    if s and not s.two.player then Shows.close(source) end
end)

RegisterNetEvent('kakuge:snap', function(text)
    local s = shows[source]
    if not s or type(text) ~= 'string' or #text > 8000 then return end
    for src, state in pairs(s.viewers) do
        if state == 'wait' then
            s.viewers[src] = true
            TriggerClientEvent('kakuge:show', src, s.id, { stage = s.stage, s.one, s.two }, text)
        end
    end
    s.filming = true
end)

RegisterNetEvent('kakuge:tape', function(from, list)
    local s = shows[source]
    if not s or math.type(from) ~= 'integer' or type(list) ~= 'table' or #list > 240 or #list % 2 == 1 then return end
    for _, v in ipairs(list) do
        if math.type(v) ~= 'integer' or v < 0 or v > 4095 then return end
    end
    for src, state in pairs(s.viewers) do
        if state == true then TriggerClientEvent('kakuge:tape', src, s.id, from, list) end
    end
end)

-- 自分の試合が終わった人には、近くの試合をもう一度はじめから配る
RegisterNetEvent('kakuge:look', function()
    for _, s in pairs(shows) do s.viewers[source] = nil end
end)

AddEventHandler('playerDropped', function()
    Shows.close(source)
    for _, s in pairs(shows) do s.viewers[source] = nil end
end)
