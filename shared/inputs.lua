-- 必殺技の出し方(Config.ArtInputs)を読む。判定・NPC・画面の説明が、すべてこの表を使う
Inputs = {}
local DEFAULT = { cast = 'down forward punch', upper = 'down down punch', flurry = 'down forward kick', counter = 'down back punch', tackle = 'down back kick', slam = 'down down kick', ground = 'down forward throw' }
local STEP = { down = 'd', forward = 'f', back = 'b' }
local BUTTON = { punch = true, kick = true, throw = true }

-- 戻り値: 技ごとの { art, path = 方向の並び(d f b), button, words }。書きまちがいがあれば nil と、その理由
function Inputs.read(spec)
    local list, used = {}, {}
    for art in pairs(spec) do
        if not Arts[art] then return nil, ('「%s」という技はありません'):format(tostring(art)) end
    end
    for art, bit in pairs(Arts) do
        local text = spec[art] or DEFAULT[art]
        local words, path = {}, ''
        for word in tostring(text):lower():gmatch('%S+') do words[#words + 1] = word end
        local button = words[#words]
        for i = 1, #words - 1 do
            if not STEP[words[i]] then return nil, ('%s: 「%s」は使えません(方向は down forward back)'):format(art, words[i]) end
            path = path .. STEP[words[i]]
        end
        if not BUTTON[button] then return nil, ('%s: 最後は punch kick throw のどれかにしてください'):format(art) end
        if #path < 2 or #path > 4 then return nil, ('%s: 方向は 2〜4 個にしてください'):format(art) end
        if used[path .. button] then return nil, ('%s と %s が同じ出し方です'):format(used[path .. button], art) end
        used[path .. button] = art
        list[#list + 1] = { art = art, bit = bit, path = path, button = button, words = words }
    end
    -- 長い並びを先に調べる
    table.sort(list, function(a, b) if #a.path ~= #b.path then return #a.path > #b.path end return a.bit < b.bit end)
    return list
end

function Inputs.use(spec)
    local list, why = Inputs.read(spec or {})
    if not list then
        print('^3[kakuge] Config.ArtInputs にまちがいがあるので、最初の出し方を使います: ' .. why .. '^7')
        list = Inputs.read({})
    end
    Inputs.list, Inputs.of = list, {}
    for _, c in ipairs(list) do Inputs.of[c.art] = c end
    return why
end

function Inputs.match(path, button, arts)
    for _, c in ipairs(Inputs.list) do
        if c.button == button and arts & c.bit ~= 0 and path:sub(-#c.path) == c.path then return c end
    end
end

Inputs.use(Config.ArtInputs)
