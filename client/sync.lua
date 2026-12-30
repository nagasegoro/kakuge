-- 通信対戦の同期。相手の入力を予想して先に進め、予想が外れたら、確かなコマからやり直す。ゲームの命令は使わない
-- sure = 両方の入力が届いたコマまでの確かな形・world = 予想で先に進めた形(画面に出すほう)
Sync = {}
local AHEAD = 10 -- 予想で先に進めるコマ数の上限。これを超えたら待つ
local FORGET, NEAR = 12, 8
-- 予想で出すとまぎらわしいので、確かになってから知らせるもの
local SURE = { ko = true, timeup = true, finish = true, round = true, fight = true }

-- hooks.swings(world, 覚え) = 空を切る音の知らせ・hooks.sure(world, 左の入力, 右の入力) = 確かなコマが進んだ
function Sync.new(world, me, delay, hooks)
    local s = { sure = world, world = Engine.copy(world), me = me, delay = delay, hooks = hooks, mine = {}, theirs = {}, guess = {}, got = delay, last = 0, written = delay, sent = delay, out = {}, shown = {}, seen = {}, sureSeen = {}, fix = { { 0, 0 }, { 0, 0 } }, lead = 0, theirLead = 0, bits = 0, backs = 0, deepest = 0, wait = 0, stall = 0, longest = 0, early = 0, draws = 0, time = 0, slow = 0 }
    for f = 1, delay do s.mine[f], s.theirs[f] = 0, 0 end
    return s
end

local function step(s, w, f, theirs)
    if s.me == 1 then Engine.step(w, s.mine[f], theirs) else Engine.step(w, theirs, s.mine[f]) end
end

local function events(s, w, seen)
    local list = {}
    for _, e in ipairs(w.events) do list[#list + 1] = e end
    for _, e in ipairs(s.hooks.swings(w, seen)) do list[#list + 1] = e end
    return list
end

local function key(e) return e.kind .. (e.target or e.side or 0) end

-- もう出した知らせの中から、同じものを探す
local function find(s, e, frame, skip)
    local best
    for i, v in ipairs(s.shown) do
        if v.key == key(e) and not (skip and skip[v]) and math.abs(v.frame - frame) <= NEAR and (not best or math.abs(v.frame - frame) < math.abs(s.shown[best].frame - frame)) then best = i end
    end
    return best
end

-- 自分の入力を、delay コマ先の分として書く。変わったら true
function Sync.write(s, bits)
    local changed = false
    while s.written < s.world.frame + s.delay do
        changed, s.bits = changed or s.bits ~= bits, bits
        s.written = s.written + 1
        s.mine[s.written] = bits
        s.out[#s.out + 1] = bits
    end
    return changed
end

function Sync.take(s)
    local from, list = s.sent + 1, s.out
    s.sent, s.out = s.sent + #list, {}
    return from, list
end

-- at = 送ったときの相手のコマ・lead = 相手から見た、相手の進み具合
function Sync.receive(s, from, list, at, lead)
    if from ~= s.got + 1 then return end
    for i, v in ipairs(list) do
        local f = from + i - 1
        s.theirs[f] = v
        if s.guess[f] and s.guess[f] ~= v then s.wrong = true end
        s.last = v
    end
    s.got = s.got + #list
    s.lead = s.lead + (s.world.frame - at - s.lead) * 0.1
    s.theirLead = s.theirLead + (lead - s.theirLead) * 0.1
end

-- 届いた入力で確かなコマを進め、予想が外れていたらやり直す。画面と音に出す知らせを返す
function Sync.settle(s)
    local fire, w, sure = {}, s.world, s.sure
    while sure.frame < w.frame and s.theirs[sure.frame + 1] do
        local f = sure.frame + 1
        local theirs = s.theirs[f]
        step(s, sure, f, theirs)
        for _, e in ipairs(events(s, sure, s.sureSeen)) do
            local i = not SURE[e.kind] and find(s, e, f)
            if i then table.remove(s.shown, i) else fire[#fire + 1] = e end
        end
        s.hooks.sure(sure, s.me == 1 and s.mine[f] or theirs, s.me == 1 and theirs or s.mine[f])
        s.mine[f], s.theirs[f], s.guess[f] = nil, nil, nil
    end
    if s.wrong then
        s.wrong = false
        local again, used = Engine.copy(sure), {}
        s.seen = { s.sureSeen[1], s.sureSeen[2] }
        s.backs, s.deepest = s.backs + 1, math.max(s.deepest, w.frame - sure.frame)
        while again.frame < w.frame do
            local f = again.frame + 1
            s.guess[f] = s.theirs[f] or s.last
            step(s, again, f, s.guess[f])
            for _, e in ipairs(events(s, again, s.seen)) do
                if not SURE[e.kind] then
                    local i = find(s, e, f, used)
                    if i then
                        s.shown[i].frame = f
                        used[s.shown[i]] = true
                    else
                        local v = { key = key(e), frame = f }
                        s.shown[#s.shown + 1], used[v] = v, true
                        fire[#fire + 1] = e
                    end
                end
            end
        end
        -- 位置のずれは、一度に飛ばさず、なめらかに消す
        for i = 1, 2 do
            local fix = s.fix[i]
            local x, y = fix[1] + w[i].x - again[i].x, fix[2] + w[i].y - again[i].y
            if math.abs(x) > 1.2 or math.abs(y) > 1.2 or again.round ~= w.round then x, y = 0, 0 end
            fix[1], fix[2] = x, y
        end
        s.world, s.fix.again = again, true
    end
    for i = #s.shown, 1, -1 do
        if s.shown[i].frame < sure.frame - FORGET then table.remove(s.shown, i) end
    end
    return fire
end

-- 1 コマ進めて、知らせを返す。相手の入力が遅れすぎているときは nil
function Sync.step(s)
    local w = s.world
    local f = w.frame + 1
    if f - s.got > AHEAD then return end
    s.guess[f] = s.theirs[f] or s.last
    step(s, w, f, s.guess[f])
    local fire = {}
    for _, e in ipairs(events(s, w, s.seen)) do
        if not SURE[e.kind] then
            s.shown[#s.shown + 1] = { key = key(e), frame = f }
            fire[#fire + 1] = e
        end
    end
    return fire
end

-- 2 台の進み具合をそろえる。先に進んでいる側だけ、わずかにゆっくり進める
function Sync.rate(s)
    local over = (s.lead - s.theirLead) / 2
    return over > 0.5 and 1.0 - math.min(0.08, over * 0.03) or 1.0
end

-- やり直しで途中から始まった動きを、出だしから早回しで見せて追いつかせる。v = 1 人分の覚え・again = いまやり直したか
function Sync.ease(v, name, t, elapsed, again, dt)
    local c = Clips[name]
    if v.name ~= name then
        -- 攻撃は、当たるコマまでに追いつく速さにする
        local due = Moves[name] and Moves[name].startup - elapsed or 99
        v.name, v.late = name, again and due > 0 and not c[2] and elapsed > 1 and math.min(6, elapsed - 1) or 0
        v.pace = math.max(1.0, v.late / due)
    elseif v.late > 0 then
        v.late = math.max(0, v.late - dt * 60 * v.pace)
    end
    return math.max(0, t - v.late / c[1])
end

-- 通信の様子を数える。dt = 前の画面からの ms・stuck = 相手の入力を待って止まったか
function Sync.count(s, dt, stuck)
    s.draws, s.time = s.draws + 1, s.time + dt
    if dt > 40 then s.slow = s.slow + 1 end
    s.stall = stuck and s.stall + dt or 0
    if not stuck then return end
    s.wait, s.longest = s.wait + dt, math.max(s.longest, s.stall)
    if s.sure.round == 1 and s.sure.phase == 'intro' then s.early = s.early + dt end
end

function Sync.report(s)
    return ('frames %d / input delay %d / rollbacks %d (longest %d) / waited %d ms (longest %d, before the first round %d) / fps %d (slow frames %d)'):format(s.sure.frame, s.delay - 1, s.backs, s.deepest, s.wait, s.longest, s.early, s.draws * 1000 // math.max(1, s.time), s.slow)
end

-- 画面に出す位置の差。again は 1 度だけ渡す。flip = 左右を入れ替える
function Sync.fixes(s, flip)
    local a, b, again = s.fix[1], s.fix[2], s.fix.again
    s.fix.again = false
    if flip then return { { -b[1], b[2] }, { -a[1], a[2] }, again = again } end
    return { a, b, again = again }
end

function Sync.fade(s, dt)
    local k = math.exp(-dt * 18.0)
    for i = 1, 2 do s.fix[i][1], s.fix[i][2] = s.fix[i][1] * k, s.fix[i][2] * k end
end
