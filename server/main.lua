-- 申し込みと、2 人の入力の受け渡し。勝ち負けは、両方の計算が同じだったときだけ認める
local matches, seats, nextId = {}, {}, 0

local function near(a, b)
    local p, q = GetPlayerPed(a), GetPlayerPed(b)
    return p ~= 0 and q ~= 0 and #(GetEntityCoords(p) - GetEntityCoords(q)) < math.max(Config.Range, Config.CommandRange) + 4.0 and GetPlayerRoutingBucket(a) == GetPlayerRoutingBucket(b)
end

local function close(m, key, except)
    if matches[m.id] ~= m then return end
    matches[m.id] = nil
    if m.step == 'fight' then Shows.close(m[1]) end
    for i = 1, 2 do
        if seats[m[i]] == m.id then seats[m[i]] = nil end
        if key and m[i] ~= except and GetPlayerName(m[i]) then
            if m.step == 'fight' or m.step == 'load' then TriggerClientEvent('kakuge:stopped', m[i], m.id, key) else TriggerClientEvent('kakuge:notice', m[i], key) end
        end
    end
end

local function mine(src, id, step)
    local m = matches[tonumber(id) or 0]
    if not m or step and m.step ~= step then return end
    local i = m[1] == src and 1 or m[2] == src and 2
    if i then return m, i end
end

-- ranked = ランク戦。それ以外は練習試合(戦績とランクに残さない)
RegisterNetEvent('kakuge:challenge', function(target, ranked)
    local src = source
    target = tonumber(target)
    if not target or target == src or not GetPlayerName(target) or seats[src] then return end
    if seats[target] or not near(src, target) then return TriggerClientEvent('kakuge:notice', src, 'busy') end
    ranked = ranked == true and Config.Ranked
    if ranked and not Rank.allows(Record.rank(Record.get(src).points), Record.rank(Record.get(target).points)) then return TriggerClientEvent('kakuge:notice', src, 'far') end
    nextId = nextId + 1
    local m = { id = nextId, src, target, step = 'ask', ranked = ranked, loaded = {}, sums = {} }
    matches[m.id], seats[src], seats[target] = m, m.id, m.id
    TriggerClientEvent('kakuge:asked', target, m.id, GetPlayerName(src), src, ranked)
    TriggerClientEvent('kakuge:notice', src, ranked and 'sentRank' or 'sentFree', GetPlayerName(target))
    SetTimeout((Config.AcceptSeconds + 2) * 1000, function()
        if m.step == 'ask' then close(m, 'timeout', target) end
    end)
end)

RegisterNetEvent('kakuge:answer', function(id, yes)
    local m, i = mine(source, id, 'ask')
    if not m or i ~= 2 then return end
    if yes ~= true then return close(m, 'declined', m[2]) end
    if not near(m[1], m[2]) then return close(m, 'busy') end
    m.step = 'place'
    TriggerClientEvent('kakuge:stage', m[1], m.id, m[2])
    SetTimeout(8000, function() if m.step == 'place' then close(m, 'failed') end end)
end)

RegisterNetEvent('kakuge:place', function(id, stage)
    local m, i = mine(source, id, 'place')
    if not m or i ~= 1 then return end
    if not Shows.fits(stage, m[1]) then return close(m, 'noplace', m[1]) end
    m.step, m.stage = 'load', stage
    -- 遅い回線では、巻き戻しが長くなりすぎないよう、キーの効きを少し遅らせる
    local ping = GetPlayerPing(m[1]) / 2 + GetPlayerPing(m[2]) / 2
    local extra = math.max(tonumber(Config.InputDelay) or 1, math.ceil((ping + 45) / 16.7) - 8)
    local delay = 1 + math.max(0, math.min(11, math.floor(extra)))
    local names, seed = { GetPlayerName(m[1]), GetPlayerName(m[2]) }, math.random(1, 1000000)
    local arts = { Known.equipped(m[1]), Known.equipped(m[2]) }
    for k = 1, 2 do TriggerClientEvent('kakuge:ready', m[k], m.id, { stage = stage, me = k, foe = m[3 - k], names = names, ranked = m.ranked, arts = arts, delay = delay, seed = seed }) end
    SetTimeout(12000, function() if m.step == 'load' then close(m, 'failed') end end)
end)

local function settle(m, winner)
    TriggerEvent('kakuge:result', m[1], m[2], winner, m.ranked)
    if m.ranked then Record.finish(m[1], m[2], winner) end
end

-- 試合の途中で降参・切断した人は負け。相手が先に「負けた」と知らせていれば勝ち
local function walkout(m, i)
    if m.step == 'fight' then settle(m, m.said and m.said[2] == i and i or 3 - i) end
end

-- 合図が途絶えたら、設定に従って負けか記録なし(試合が終わったあとなら、その結果を残す)。2 人とも途絶えたときは、サーバー側の不調かもしれないので記録しない
local function guard(m)
    local limit = math.max(3, Config.LostSeconds) * 1000
    while matches[m.id] == m do
        Wait(1000)
        if matches[m.id] ~= m then return end
        local now, quiet, fresh = GetGameTimer(), {}, {}
        for i = 1, 2 do
            local said = m.said and m.said[1] == i
            quiet[i] = not said and now - m.heard[i] > limit
            fresh[i] = said or now - m.heard[i] < 3000
        end
        for i = 1, 2 do
            if quiet[i] and fresh[3 - i] then
                if Config.LostIsLoss or m.said then walkout(m, i) end
                TriggerClientEvent('kakuge:stopped', m[i], m.id, 'lost')
                return close(m, 'left', m[i])
            end
        end
        if now - math.max(m.heard[1], m.heard[2]) > limit * 2 or m.said and now - m.saidAt > limit + 7000 then return close(m, 'lost') end
    end
end

RegisterNetEvent('kakuge:loaded', function(id)
    local m, i = mine(source, id, 'load')
    if not m then return end
    m.loaded[i] = true
    if m.loaded[1] and m.loaded[2] then
        m.step, m.heard = 'fight', { GetGameTimer(), GetGameTimer() }
        for k = 1, 2 do TriggerClientEvent('kakuge:go', m[k], m.id) end
        Shows.open(m[1], m.stage, { player = m[1] }, { player = m[2] })
        CreateThread(function() guard(m) end)
    end
end)

RegisterNetEvent('kakuge:beat', function(id)
    local m, i = mine(source, id, 'fight')
    if m then m.heard[i] = GetGameTimer() end
end)

RegisterNetEvent('kakuge:input', function(id, from, list, at, lead)
    local m, i = mine(source, id, 'fight')
    if not m or math.type(from) ~= 'integer' or math.type(at) ~= 'integer' or type(lead) ~= 'number' or not (math.abs(lead) < 10000) or type(list) ~= 'table' or #list > 40 then return end
    for _, v in ipairs(list) do
        if math.type(v) ~= 'integer' or v < 0 or v > 4095 then return end
    end
    TriggerClientEvent('kakuge:input', m[3 - i], m.id, from, list, at, lead)
end)

RegisterNetEvent('kakuge:sum', function(id, frame, sum)
    local m, i = mine(source, id, 'fight')
    if not m or type(frame) ~= 'number' then return end
    local s = m.sums[frame]
    if not s then
        m.sums[frame] = { i, sum }
    elseif s[1] ~= i then
        m.sums[frame] = nil
        if s[2] ~= sum then
            print(('[kakuge] match %d: results differ at frame %d'):format(m.id, frame))
            close(m, 'lost')
        end
    end
end)

RegisterNetEvent('kakuge:done', function(id, winner)
    local m, i = mine(source, id, 'fight')
    if not m then return end
    if not m.said then
        m.said, m.saidAt = { i, winner }, GetGameTimer()
    elseif m.said[1] ~= i then
        local w = m.said[2] == winner and winner or 0
        settle(m, w)
        close(m)
    end
end)

RegisterNetEvent('kakuge:leave', function(id, reason)
    local m, i = mine(source, id)
    if not m then return end
    if reason == 'quit' then walkout(m, i) end
    close(m, 'left', source)
end)

AddEventHandler('playerDropped', function(reason)
    local m = matches[seats[source] or 0]
    if not m then return end
    local cut = tostring(reason):lower():find('timed out', 1, true)
    if Config.LostIsLoss or m.said or not cut then walkout(m, m[1] == source and 1 or 2) end
    close(m, 'left', source)
end)
