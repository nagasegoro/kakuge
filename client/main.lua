-- 街で、目の前の人(プレイヤーか NPC)に対戦を申し込む
local TEXT = {
    ja = { fight = '挑戦する', nobody = '近くに、対戦できる人がいません', pending = '申し込み中か、対戦の準備中です', noplace = 'ここは狭いか、平らではありません。広い場所で試してください', sentRank = '%s にランク戦を申し込みました', sentFree = '%s に練習試合を申し込みました', askedRank = '%s からランク戦の申し込み', askedFree = '%s から練習試合の申し込み', askRank = 'ランク戦を申し込む', askFree = '練習試合を申し込む', far = 'その人には、ランク戦を申し込めません。練習試合はできます', free = '練習試合なので、ランクと戦績は変わりません', freeNote = 'ランクと戦績は変わりません', yes = '受ける', no = 'ことわる', declined = 'ことわられました', timeout = '返事がありませんでした', busy = '相手は、いま戦えません', left = '相手がいなくなりました', lost = '通信が切れました', npc = '街の挑戦者', record = '%d勝 %d敗 %d分', first = '初めての対戦', streak = '%d連勝中', win = '勝ち', lose = '負け', draw = '引き分け', moved = '%s %+d 点 → %s %d 点', up = 'ランクアップ! ', down = 'ランクダウン ', failed = '準備ができませんでした', learned = '必殺技「%s」を覚えました', full = '。スロットがいっぱいです。/%s で入れ替えられます', missed = '勝ち! 今回は、技を覚えられませんでした', uses = '使う技: ', arts = { cast = '飛び道具', upper = '跳び頭突き', flurry = '連続蹴り', counter = '当て身', tackle = '突進タックル', slam = 'つかみ投げ', ground = '地をはう衝撃波' } },
    en = { fight = 'Challenge', nobody = 'Nobody to fight nearby', pending = 'You already have a match being set up', noplace = 'Too narrow or uneven here. Try an open, flat place', sentRank = 'Asked %s for a ranked match', sentFree = 'Asked %s for a practice match', askedRank = '%s asks for a ranked match', askedFree = '%s asks for a practice match', askRank = 'Ranked match', askFree = 'Practice match', far = 'Their rank is out of reach for a ranked match. You can still practice', free = 'Practice match: rank and record stay the same', freeNote = 'Rank and record stay the same', yes = 'Accept', no = 'Decline', declined = 'Declined', timeout = 'No answer', busy = 'They cannot fight right now', left = 'Your opponent left', lost = 'Connection lost', npc = 'Local brawler', record = '%dW %dL %dD', first = 'First match', streak = '%d win streak', win = 'Win', lose = 'Loss', draw = 'Draw', moved = '%s %+d pts -> %s %d pts', up = 'Rank up! ', down = 'Rank down ', failed = 'Could not get ready', learned = 'Learned: %s', full = '. Slots are full. Use /%s to swap', missed = 'Won! No new move learned this time', uses = 'Uses: ', arts = { cast = 'Energy shot', upper = 'Flying headbutt', flurry = 'Flurry kicks', counter = 'Counter', tackle = 'Rushing tackle', slam = 'Command throw', ground = 'Ground wave' } },
}
local T = TEXT[Config.Locale] or TEXT.en
local ask, busy, answer, waiting
local pendingUntil = 0 -- 申し込みの返事待ちと、対戦の準備中は、ほかの試合を始めない

local function hold(ms) pendingUntil = ms and GetGameTimer() + ms or 0 end
local function pending() return waiting ~= nil or GetGameTimer() < pendingUntil end

local function say(text) SendNUIMessage({ type = 'notice', text = text }) end
Info.say, Info.arts = say, T.arts

local function fit(ped)
    return DoesEntityExist(ped) and IsPedHuman(ped) and not IsPedDeadOrDying(ped, true) and not IsPedInAnyVehicle(ped, true) and not IsPedRagdoll(ped) and not IsPedSwimming(ped) and not IsPedFalling(ped) and not IsPedCuffed(ped)
end

local function challengeable(ped)
    if ped == PlayerPedId() or Crowd.hides(ped) or not fit(ped) then return false end
    if IsPedAPlayer(ped) then return true end
    return Config.Npc and (Config.NpcMission or GetEntityPopulationType(ped) ~= 7)
end

-- 近くで、正面にいる人を優先して 1 人選ぶ
local function nearest()
    local me, best, limit = PlayerPedId(), nil, nil
    local at, fwd = GetEntityCoords(me), GetEntityForwardVector(me)
    for _, ped in ipairs(GetGamePool('CPed')) do
        if challengeable(ped) then
            local d = GetEntityCoords(ped) - at
            local far = #d
            if far <= Config.CommandRange and math.abs(d.z) < 1.2 then
                local score = far - (d.x * fwd.x + d.y * fwd.y) / math.max(far, 0.1) * 1.5
                if not limit or score < limit then best, limit = ped, score end
            end
        end
    end
    return best
end

local function levelOf(ped)
    return Npc.level(GetEntityModel(ped))
end

-- NPC が使う技の名前。まだ覚えていない技は伏せる
local function usesOf(ped)
    local arts, known, names = Npc.arts(GetEntityModel(ped)), LocalPlayer.state.kakuge_known or 0, {}
    for _, art in ipairs(Npc.order) do
        if arts & Arts[art] ~= 0 then names[#names + 1] = known & Arts[art] ~= 0 and T.arts[art] or '???' end
    end
    return names[1] and T.uses .. table.concat(names, '・') or nil
end

-- 見せる戦績。プレイヤーだけ
local function card(player)
    local r = Config.Ranked and Player(GetPlayerServerId(player)).state.kakuge
    if not r then return end
    local games = r.win + r.lose + r.draw
    return { rank = r.rank, name = (Info.rank(r.rank)), color = select(2, Info.rank(r.rank)), points = r.points, text = games == 0 and T.first or T.record:format(r.win, r.lose, r.draw), streak = r.streak >= 2 and T.streak:format(r.streak) or nil }
end

local function placeNear(ped, at)
    if ped and DoesEntityExist(ped) then SetEntityCoordsNoOffset(ped, at.x, at.y, at.z + 1.0, false, false, false) end
end

local function fightNpc(ped)
    local me = PlayerPedId()
    local stage = Stage.find(GetEntityCoords(me), GetEntityCoords(ped))
    if not stage then return say(T.noplace) end
    if not Match.loadAnims() then return say(T.failed) end
    local limit = GetGameTimer() + 1500
    while NetworkGetEntityIsNetworked(ped) and not NetworkHasControlOfEntity(ped) and GetGameTimer() < limit do
        NetworkRequestControlOfEntity(ped)
        Wait(50)
    end
    local own = not NetworkGetEntityIsNetworked(ped) or NetworkHasControlOfEntity(ped)
    -- 動かす権利がもらえないときは、そっくりの人を自分の画面にだけ出す
    local foe = own and ped or ClonePed(ped, false, false, true)
    if own then SetEntityAsMissionEntity(ped, true, true) end
    if not DoesEntityExist(foe) or not fit(me) then return say(T.failed) end
    if NetworkGetEntityIsNetworked(ped) then TriggerServerEvent('kakuge:npc', NetworkGetNetworkIdFromEntity(ped)) end
    Match.start({ stage = stage, me = 1, foe = foe, hide = not own and ped or nil, names = { GetPlayerName(PlayerId()), T.npc }, level = levelOf(ped), arts = { LocalPlayer.state.kakuge_arts or 0, Npc.arts(GetEntityModel(ped)) }, seed = GetGameTimer(), done = function(winner)
        View.release(foe)
        if not own then
            DeleteEntity(foe)
        else
            SetBlockingOfNonTemporaryEvents(ped, false)
            if winner == 1 then
                SetPedToRagdoll(ped, 4000, 5000, 0, false, false, false)
            else
                TaskWanderStandard(ped, 10.0, 10)
            end
            SetEntityAsNoLongerNeeded(ped)
        end
        if winner == 1 then TriggerServerEvent('kakuge:npcwon') end
        TriggerServerEvent('kakuge:over')
        TriggerEvent('kakuge:finished', { npc = true, won = winner == 1 })
    end })
    if NetworkGetEntityIsNetworked(ped) then TriggerServerEvent('kakuge:begin', stage, NetworkGetNetworkIdFromEntity(ped)) end
end

local function player(ped) return GetPlayerServerId(NetworkGetPlayerIndexFromPed(ped)) end

-- 相手のランクが、ランク戦を申し込める範囲か
local function rankable(ped)
    local mine, theirs = LocalPlayer.state.kakuge, Player(player(ped)).state.kakuge
    return Config.Ranked and mine and theirs and Rank.allows(mine.rank, theirs.rank)
end

local function challenge(ped, ranked)
    if busy or Match.active() then return end
    if pending() then return say(T.pending) end
    local me = PlayerPedId()
    if not fit(me) then return end
    if not ped or not challengeable(ped) then return say(T.nobody) end
    busy = true
    if IsPedAPlayer(ped) then
        hold(3000)
        TriggerServerEvent('kakuge:challenge', player(ped), ranked == true)
    else
        answer(false)
        fightNpc(ped)
    end
    busy = false
end

-- 相手を見ている間だけ、名前・ランク・戦績(NPC は強さ)を出す
local seen
local function look(ped)
    local now = GetGameTimer()
    if seen and seen.ped == ped then
        seen.till = now + 350
        return
    end
    local fresh = not seen
    seen = { ped = ped, till = now + 350 }
    local human = IsPedAPlayer(ped)
    local player = human and NetworkGetPlayerIndexFromPed(ped)
    SendNUIMessage({ type = 'look', name = human and GetPlayerName(player) or T.npc, card = human and card(player) or nil, level = not human and levelOf(ped) or nil, uses = not human and usesOf(ped) or nil })
    if not fresh then return end
    CreateThread(function()
        while seen and GetGameTimer() < seen.till and not Match.active() do Wait(50) end
        seen = nil
        SendNUIMessage({ type = 'look' })
    end)
end

-- 近くの人がプレイヤーなら、ランク戦か練習試合かを選んでもらう
local function choose(ped)
    if GetResourceState('ox_lib') ~= 'started' then return challenge(ped, false) end
    local record, options = card(NetworkGetPlayerIndexFromPed(ped)), {}
    local info = record and record.name .. '  ' .. record.text or nil
    if rankable(ped) then options[1] = { title = T.askRank, description = info, icon = 'trophy', onSelect = function() challenge(ped, true) end } end
    options[#options + 1] = { title = T.askFree, description = T.freeNote, icon = 'hand-fist', onSelect = function() challenge(ped, false) end }
    exports.ox_lib:registerContext({ id = 'kakuge_ask', title = GetPlayerName(NetworkGetPlayerIndexFromPed(ped)), options = options })
    exports.ox_lib:showContext('kakuge_ask')
end

RegisterCommand(Config.ChallengeCommand, function()
    if busy or Match.active() then return end
    local ped = nearest()
    if not ped then return say(T.nobody) end
    if IsPedAPlayer(ped) then return choose(ped) end
    CreateThread(function() challenge(ped) end)
end, false)
RegisterKeyMapping(Config.ChallengeCommand, 'Kakuge: ' .. T.fight, 'keyboard', '')

-- 申し込まれた側。Y = 受ける・N = ことわる(コマンドでも返せる)
function answer(yes)
    if not ask then return end
    if yes then hold(10000) end
    TriggerServerEvent('kakuge:answer', ask.id, yes)
    ask = nil
    SendNUIMessage({ type = 'ask' })
end

RegisterNetEvent('kakuge:asked', function(id, name, from, ranked)
    if busy or Match.active() or not fit(PlayerPedId()) then return TriggerServerEvent('kakuge:answer', id, false) end
    ask = { id = id, untilTime = GetGameTimer() + Config.AcceptSeconds * 1000 }
    local mine = ask
    SendNUIMessage({ type = 'ask', text = (ranked and T.askedRank or T.askedFree):format(name), card = card(GetPlayerFromServerId(from)), yes = T.yes, no = T.no, seconds = Config.AcceptSeconds })
    CreateThread(function()
        while ask == mine do
            Wait(0)
            DisableControlAction(0, 246, true)
            DisableControlAction(0, 249, true)
            if IsDisabledControlJustPressed(0, 246) then answer(true)
            elseif IsDisabledControlJustPressed(0, 249) or GetGameTimer() > mine.untilTime then answer(false) end
        end
    end)
end)
RegisterCommand(Config.Command .. 'yes', function() answer(true) end, false)
RegisterCommand(Config.Command .. 'no', function() answer(false) end, false)

RegisterNetEvent('kakuge:notice', function(key, name)
    if key == 'sentRank' or key == 'sentFree' then hold((Config.AcceptSeconds + 3) * 1000) elseif key ~= 'missed' then hold() end
    if T[key] then say(name and T[key]:format(name) or T[key]) end
end)

RegisterNetEvent('kakuge:record', function(result, move, points, before, rank)
    say((rank > before and T.up or rank < before and T.down or '') .. T.moved:format(T[result], move, (Info.rank(rank)), points))
end)

RegisterNetEvent('kakuge:art', function(art, placed)
    say(T.learned:format(T.arts[art]) .. (placed and '' or T.full:format(Config.Command)))
end)

-- 受けてもらえたら、申し込んだ側が場所を決める
RegisterNetEvent('kakuge:stage', function(id, foe)
    hold()
    if busy or Match.active() then return TriggerServerEvent('kakuge:leave', id) end
    local ped = GetPlayerPed(GetPlayerFromServerId(foe))
    local stage = ped ~= 0 and fit(PlayerPedId()) and Stage.find(GetEntityCoords(PlayerPedId()), GetEntityCoords(ped)) or nil
    if stage then hold(20000) else say(T.noplace) end
    TriggerServerEvent('kakuge:place', id, stage)
end)

local clone
local function dropClone()
    if clone and DoesEntityExist(clone) then DeleteEntity(clone) end
    clone, waiting = nil, nil
    hold()
end

RegisterNetEvent('kakuge:ready', function(id, data)
    local player = GetPlayerFromServerId(data.foe)
    local ped = player ~= -1 and GetPlayerPed(player) or 0
    if ped == 0 or busy or Match.active() or not Match.loadAnims() then return TriggerServerEvent('kakuge:leave', id) end
    dropClone()
    clone = ClonePed(ped, false, false, true)
    SetEntityVisible(clone, true, false)
    placeNear(clone, Stage.point(data.stage, data.me == 1 and Engine.START or -Engine.START, 0))
    FreezeEntityPosition(clone, true)
    local mine, theirs = card(PlayerId()), card(player)
    waiting = { id = id, data = data, hide = ped, early = {}, cards = mine and theirs and (data.me == 1 and { mine, theirs } or { theirs, mine }) or nil }
    TriggerServerEvent('kakuge:loaded', id)
end)

RegisterNetEvent('kakuge:go', function(id)
    local p = waiting
    if not p or p.id ~= id then return end
    Match.start({ id = id, stage = p.data.stage, me = p.data.me, foe = clone, hide = p.hide, names = p.data.names, arts = p.data.arts, cards = p.cards, delay = p.data.delay, seed = p.data.seed, done = function(winner, reason)
        dropClone()
        if reason == 'lost' then say(T.lost) end
        if reason == 'end' and not p.data.ranked then say(T.free) end
        if reason == 'end' then TriggerEvent('kakuge:finished', { npc = false, won = winner == p.data.me, ranked = p.data.ranked }) end
    end })
    for _, e in ipairs(p.early) do Match.input(e[1], e[2]) end
end)

RegisterNetEvent('kakuge:input', function(id, from, list)
    if not waiting or waiting.id ~= id then return end
    -- 相手のほうが先に始まると、こちらの準備の前に届くので、ためておく
    if Match.active() then Match.input(from, list) else waiting.early[#waiting.early + 1] = { from, list } end
end)

RegisterNetEvent('kakuge:stopped', function(id, key)
    hold()
    if waiting and waiting.id == id then
        Match.stop('stopped')
        dropClone()
        if T[key] then say(T[key]) end
    end
end)

-- ox_target(心の目)の項目
local function addTarget()
    if not Config.UseTarget or GetResourceState('ox_target') ~= 'started' then return end
    local function option(name, icon, label, allowed, ranked)
        return {
            name = name, icon = icon, label = label, distance = Config.Range,
            canInteract = function(entity)
                if busy or Match.active() or not challengeable(entity) or allowed and not allowed(entity) then return false end
                look(entity)
                return true
            end,
            onSelect = function(d) challenge(d.entity, ranked) end,
        }
    end
    exports.ox_target:addGlobalPlayer({ option('kakuge_rank', 'fa-solid fa-trophy', T.askRank, rankable, true), option('kakuge', 'fa-solid fa-hand-fist', T.askFree) })
    if Config.Npc then exports.ox_target:addGlobalPed({ option('kakuge', 'fa-solid fa-hand-fist', T.fight) }) end
end
CreateThread(addTarget)
AddEventHandler('onClientResourceStart', function(name)
    if name == 'ox_target' then SetTimeout(500, addTarget) end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    Match.stop('stopped')
    dropClone()
    if Config.UseTarget and GetResourceState('ox_target') == 'started' then
        exports.ox_target:removeGlobalPlayer({ 'kakuge_rank', 'kakuge' })
        exports.ox_target:removeGlobalPed('kakuge')
    end
end)
