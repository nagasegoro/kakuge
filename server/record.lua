-- プレイヤーどうしの戦績とランク。サーバーの中(リソースの保存場所)に残し、見せる分だけを全員に配る
Record = {}

local function key(src)
    local id = GetPlayerIdentifierByType(src, 'license2') or GetPlayerIdentifierByType(src, 'license')
    return id and 'record:' .. id
end

function Record.rank(points)
    local n = 1
    for i, r in ipairs(Config.Ranks) do
        if points >= r.points then n = i end
    end
    return n
end

function Record.get(src)
    local k = key(src)
    local saved = k and GetResourceKvpString(k)
    local r = saved and json.decode(saved) or { points = Config.RankStart, win = 0, lose = 0, draw = 0, streak = 0 }
    return r, k
end

function Record.show(src)
    if not Config.Ranked then return end
    local r = Record.get(src)
    Player(src).state:set('kakuge', { rank = Record.rank(r.points), points = r.points, win = r.win, lose = r.lose, draw = r.draw, streak = r.streak }, true)
end

-- 点の動き。強い相手に勝つほど多く、弱い相手に負けるほど多く減る。score: 1 勝ち・0.5 引き分け・0 負け
function Record.change(mine, theirs, score)
    return math.floor(Config.RankSwing * (score - 1 / (1 + 10 ^ ((theirs - mine) / 400))) + 0.5)
end

function Record.finish(a, b, winner)
    if not Config.Ranked then return end
    local ra, ka = Record.get(a)
    local rb, kb = Record.get(b)
    if not ka or not kb or ka == kb then return end
    local move = Record.change(ra.points, rb.points, winner == 1 and 1 or winner == 0 and 0.5 or 0)
    for i, e in ipairs({ { a, ra, ka, move }, { b, rb, kb, -move } }) do
        local src, r, k, d = e[1], e[2], e[3], e[4]
        local before = Record.rank(r.points)
        r.points = math.max(0, r.points + d)
        local result = winner == 0 and 'draw' or winner == i and 'win' or 'lose'
        r[result] = r[result] + 1
        r.streak = result == 'win' and r.streak + 1 or 0
        SetResourceKvp(k, json.encode(r))
        if GetPlayerName(src) then
            Record.show(src)
            TriggerClientEvent('kakuge:record', src, result, d, r.points, before, Record.rank(r.points))
        end
    end
end

AddEventHandler('playerJoining', function() Record.show(source) end)
CreateThread(function()
    for _, src in ipairs(GetPlayers()) do Record.show(tonumber(src)) end
end)
