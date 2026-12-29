-- 情報画面(/fight)。戦績とランク・必殺技スロット・覚えた技・操作ボタン。ox_lib の標準メニューを使う
local TEXT = {
    ja = { title = 'カクゲ', slot = 'スロット %d: %s', empty = '空き', pick = 'スロット %d に入れる技', clear = '空にする', swap = 'スロット %d と入れ替え', set = 'スロット %d に入っています',
        arts = '覚えた必殺技', count = '%d 個', none = 'まだありません', hint = '必殺技を使ってくる NPC に勝つと、覚えることがあります', keys = '操作ボタン', keysHint = '見る・変える・最初に戻す', near = '近くの人に挑戦する',
        rank = '%s %d 点', record = '%d勝 %d敗 %d分', streak = '・%d連勝中', nextRank = '次の「%s」まで %d 点', top = 'いちばん上のランクです', ranks = 'ランクの一覧', reach = 'ランク戦は、%s の人に申し込めます', from = '%d 点から', now = '(いまここ)', noRecord = '戦績を読み込めませんでした', noLib = 'この画面には ox_lib が必要です', fighting = '試合中は開けません',
        release = '。下のボタンは離してから', fwd = '前', back = '後ろ', to = ' → ', either = ' か ',
        how = { cast = '離れた相手に飛ばす。ジャンプか、ガードで防がれる', upper = '前へ跳び上がって頭をぶつける。跳んでくる相手に強い。外すと隙が大きい', flurry = '続けて蹴る。出している間にキックを連打すると伸びる', counter = '構えている間に攻撃を受けると、返して吹き飛ばす。投げと飛び道具には負ける', tackle = '走って近づき、当たると倒す。防がれると反撃を受ける', slam = '防いでいる相手もつかんで、たたきつける。ジャンプでよけられる', ground = '低い所を進む。しゃがみガードでだけ防げる' },
        edit = { ja = true, title = '操作ボタン', hint = '変えたい動きを選んで、新しいボタンを押してください。使用中のボタンを選ぶと入れ替わります', press = 'ボタンを押す', reset = '最初の設定に戻す', done = '決定',
            names = { left = '左へ', right = '右へ', up = 'ジャンプ', down = 'しゃがむ', lp = '弱パンチ', hp = '強パンチ', lk = '弱キック', hk = '強キック', throw = '投げ・投げ抜け' } } },
    en = { title = 'Kakuge', slot = 'Slot %d: %s', empty = 'Empty', pick = 'Move for slot %d', clear = 'Clear', swap = 'Swap with slot %d', set = 'In slot %d',
        arts = 'Learned special moves', count = '%d', none = 'None yet', hint = 'Beat an NPC who uses a special move for a chance to learn it', keys = 'Controls', keysHint = 'View, change or reset', near = 'Challenge someone nearby',
        rank = '%s %d pts', record = '%dW %dL %dD', streak = ' - %d win streak', nextRank = 'Next: %s in %d pts', top = 'Highest rank', ranks = 'Ranks', reach = 'You can ask for a ranked match: %s', from = 'From %d pts', now = ' (you)', noRecord = 'Could not load your record', noLib = 'This screen needs ox_lib', fighting = 'Not during a match',
        release = '. Release down first', fwd = 'forward', back = 'back', to = ' > ', either = ' or ',
        how = { cast = 'A shot for distant opponents. Jump over it or block it', upper = 'Leap forward head first. Beats jumpers, very unsafe if it misses', flurry = 'A string of kicks. Mash kick to extend it', counter = 'Turns a strike back on the attacker. Loses to throws and shots', tackle = 'Rush in and knock down. Unsafe if blocked', slam = 'Grabs even a blocking opponent. Can be jumped', ground = 'Travels along the floor. Only a crouching block stops it' },
        edit = { title = 'Controls', hint = 'Pick an action, then press the new key. A key already in use is swapped', press = 'Press a key', reset = 'Reset to default', done = 'Done',
            names = { left = 'Left', right = 'Right', up = 'Jump', down = 'Crouch', lp = 'Light punch', hp = 'Heavy punch', lk = 'Light kick', hk = 'Heavy kick', throw = 'Throw / escape' } } },
}
local T = TEXT[Config.Locale] or TEXT.en
local GROUP = { punch = 'lp hp', kick = 'lk hk' }

Info = {}
local binds, waiting = {}, nil

RegisterNUICallback('binds', function(d, cb)
    cb('ok')
    if waiting then waiting:resolve(d) waiting = nil end
end)

-- ボタンの割り当ては画面の側が覚えているので、開くたびに聞く
local function readBinds()
    local p = promise.new()
    waiting = p
    SendNUIMessage({ type = 'binds' })
    SetTimeout(1000, function() if waiting == p then waiting = nil p:resolve(binds) end end)
    binds = Citizen.Await(p)
end

local function names(list, join)
    local out = {}
    for a in list:gmatch('%S+') do out[#out + 1] = a == 'forward' and T.fwd or a == 'back' and T.back or binds[a] or a end
    return table.concat(out, join)
end

local function inputOf(art)
    local out = {}
    for i, a in ipairs(Inputs.of[art].words) do out[i] = names(GROUP[a] or a, T.either) end
    return table.concat(out, T.to)
end

-- 画面(web/)の説明に渡す出し方
function Info.inputs()
    local out = {}
    for art, c in pairs(Inputs.of) do out[art] = c.words end
    return out
end

function Info.rank(n)
    local r = Config.Ranks[n]
    return r and (r[Config.Locale] or r.en or r.ja) or '', r and r.color
end

local function known(art) return (LocalPlayer.state.kakuge_known or 0) & Arts[art] ~= 0 end

local function slotsNow()
    local out = {}
    for art in (LocalPlayer.state.kakuge_slots or ''):gmatch('[^,]+') do out[#out + 1] = art end
    return out
end

local function put(slot, art)
    local before = LocalPlayer.state.kakuge_slots
    TriggerServerEvent('kakuge:slot', slot, art)
    local limit = GetGameTimer() + 1500
    while LocalPlayer.state.kakuge_slots == before and GetGameTimer() < limit do Wait(50) end
end

local function show(id, title, parent, options)
    exports.ox_lib:registerContext({ id = id, title = title, menu = parent, options = options })
    exports.ox_lib:showContext(id)
end

-- まだ覚えていない技は、名前も数も出さない
local function openPick(slot)
    local slots, options = slotsNow(), {}
    for _, art in ipairs(Npc.order) do
        if known(art) then
            local where
            for n, a in ipairs(slots) do if a == art then where = n end end
            options[#options + 1] = {
                title = Info.arts[art], description = inputOf(art) .. (where and where ~= slot and '  \n' .. T.swap:format(where) or ''), disabled = where == slot, icon = where == slot and 'circle-check' or 'hand-fist',
                onSelect = function() put(slot, art) Info.open() end,
            }
        end
    end
    if #options == 0 then options[1] = { title = T.none, description = T.hint, icon = 'lock', readOnly = true } end
    if Arts[slots[slot]] then options[#options + 1] = { title = T.clear, icon = 'xmark', onSelect = function() put(slot, '-') Info.open() end } end
    show('kakuge_pick', T.pick:format(slot), 'kakuge_info', options)
end

local function openArts()
    local options, slots = {}, slotsNow()
    for _, art in ipairs(Npc.order) do
        if known(art) then
            local where
            for n, a in ipairs(slots) do if a == art then where = n end end
            options[#options + 1] = { title = Info.arts[art], description = inputOf(art) .. '  \n' .. T.how[art] .. (Inputs.of[art].path:find('d.*b$') and T.release or '') .. (where and '  \n' .. T.set:format(where) or ''), icon = 'hand-fist', readOnly = true }
        end
    end
    if #options == 0 then options[1] = { title = T.none, icon = 'lock', readOnly = true } end
    options[#options + 1] = { title = T.hint, icon = 'circle-info', readOnly = true }
    show('kakuge_arts', T.arts, 'kakuge_info', options)
end

-- ボタンの変更だけは標準メニューではできないので、専用の画面(web/)を出す
local editing
local function openKeys()
    editing = true
    SendNUIMessage({ type = 'keys', words = T.edit, inputs = Info.inputs(), known = LocalPlayer.state.kakuge_known or 0 })
    SetNuiFocus(true, true)
end

RegisterNUICallback('keysDone', function(_, cb)
    cb('ok')
    if not editing then return end
    editing = nil
    if Match.active() then return end
    SetNuiFocus(false, false)
    CreateThread(Info.open)
end)

local function openRanks(mine)
    local options = {}
    for i = #Config.Ranks, 1, -1 do
        local name, color = Info.rank(i)
        options[#options + 1] = { title = name .. (i == mine and T.now or ''), description = T.from:format(Config.Ranks[i].points), icon = 'medal', iconColor = color, readOnly = true }
    end
    local names = {}
    for i = #Config.Ranks, 1, -1 do if Rank.allows(mine, i) then names[#names + 1] = (Info.rank(i)) end end
    options[#options + 1] = { title = T.reach:format(table.concat(names, ' / ')), icon = 'circle-info', readOnly = true }
    show('kakuge_ranks', T.ranks, 'kakuge_info', options)
end

function Info.open()
    if Match.active() then return Info.say(T.fighting) end
    if GetResourceState('ox_lib') ~= 'started' then return Info.say(T.noLib) end
    readBinds()
    local options, r, count = {}, LocalPlayer.state.kakuge, 0
    if Config.Ranked and r then
        local name, color = Info.rank(r.rank)
        local this, up = Config.Ranks[r.rank], Config.Ranks[r.rank + 1]
        options[1] = {
            title = T.rank:format(name, r.points), icon = 'trophy', iconColor = color, arrow = true, onSelect = function() openRanks(r.rank) end,
            description = T.record:format(r.win, r.lose, r.draw) .. (r.streak >= 2 and T.streak:format(r.streak) or '') .. '  \n' .. (up and T.nextRank:format((Info.rank(r.rank + 1)), up.points - r.points) or T.top),
            progress = up and math.max(0, math.min(100, (r.points - this.points) * 100 // (up.points - this.points))) or 100,
        }
    elseif Config.Ranked then options[1] = { title = T.noRecord, icon = 'trophy', readOnly = true } end
    for i, art in ipairs(slotsNow()) do
        options[#options + 1] = { title = T.slot:format(i, Info.arts[art] or T.empty), description = Arts[art] and inputOf(art) or nil, icon = Arts[art] and 'hand-fist' or 'plus', arrow = true, onSelect = function() openPick(i) end }
    end
    for art in pairs(Arts) do if known(art) then count = count + 1 end end
    options[#options + 1] = { title = T.arts, description = count > 0 and T.count:format(count) or T.none, icon = 'book-open', arrow = true, onSelect = openArts }
    options[#options + 1] = { title = T.keys, description = T.keysHint, icon = 'keyboard', arrow = true, onSelect = openKeys }
    options[#options + 1] = { title = T.near, icon = 'user-group', onSelect = function() ExecuteCommand(Config.ChallengeCommand) end }
    show('kakuge_info', T.title, nil, options)
end

RegisterCommand(Config.Command, function() CreateThread(Info.open) end, false)
RegisterKeyMapping(Config.Command, T.title, 'keyboard', '')
