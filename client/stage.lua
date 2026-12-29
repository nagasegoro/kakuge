-- その場で戦える向きを探す。平らで、戦う線の上と、横から見るカメラとの間に、物が無い所を、できるだけ広く取る
Stage = {}
local FLAGS = 1 | 2 | 16 | 256
local STEP, REACH, SPARE, SHIFT, N = 0.75, 12.0, 0.4, 3.0, 24
local WIDEST, NARROWEST, GAP = 9.0, 4.3, 6.5

local function clear(ax, ay, az, bx, by, bz)
    local _, hit, at = GetShapeTestResult(StartExpensiveSynchronousShapeTestLosProbe(ax, ay, az, bx, by, bz, FLAGS, 0, 7))
    if hit == 1 or hit == true then return #(at - vector3(ax, ay, az)) end
end

local function ground(x, y, z)
    local ok, g = GetGroundZFor_3dCoord(x, y, z + 1.2, false)
    return ok and g or nil
end

-- 中心から片側へ、段差や坂が大きくなるか、物に当たるまでの長さ
local function extent(cx, cy, cz, dx, dy)
    local last, free = cz, 0.0
    while free < REACH do
        local s = free + STEP
        local g = ground(cx + dx * s, cy + dy * s, last)
        if not g or math.abs(g - last) > 0.18 or math.abs(g - cz) > 0.9 then break end
        last, free = g, s
    end
    if free < 1.5 then return 0.0 end
    for _, h in ipairs({ 0.45, 1.5 }) do
        local d = clear(cx, cy, cz + h, cx + dx * free, cy + dy * free, last + h)
        if d then free = math.min(free, d - 0.3) end
    end
    return free
end

-- 戻り値: 場所の表。p1 が左になる。wall = 中心から端まで・gap = 2 人が離れられる幅(カメラに収まる分)
function Stage.find(p1, p2)
    local mid = (p1 + p2) / 2
    local base = ground(mid.x, mid.y, mid.z)
    if not base then return end
    local toward = p2 - p1
    local start = math.atan(toward.y, toward.x)
    local best, bestScore
    for _, off in ipairs({ { 0, 0 }, { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 4, 0 }, { -4, 0 }, { 0, 4 }, { 0, -4 } }) do
        local ox, oy = mid.x + off[1], mid.y + off[2]
        local oz = ground(ox, oy, base)
        for k = 0, oz and math.abs(oz - base) < 0.9 and 11 or -1 do
            local a = start + math.pi * k / 6
            local dx, dy = math.cos(a), math.sin(a)
            local right, left = extent(ox, oy, oz, dx, dy), extent(ox, oy, oz, -dx, -dy)
            local shift = math.max(-SHIFT, math.min(SHIFT, (right - left) / 2))
            local half = math.min(WIDEST + SPARE, left + shift, right - shift)
            if half >= NARROWEST + SPARE then
                local cx, cy = ox + dx * shift, oy + dy * shift
                local heights, last = {}, oz
                for i = 0, N do
                    local s = -half + half * 2 * i / N
                    last = ground(cx + dx * s, cy + dy * s, last)
                    if not last or math.abs(last - oz) > 0.95 then heights = nil break end
                    heights[i + 1] = last
                end
                if heights then
                    -- カメラは、左の人から見て右手の側(dy, -dx)
                    local room = 10.0
                    for i = 2, N - 2, 5 do
                        local s, g = -half + half * 2 * i / N, heights[i + 1]
                        room = math.min(room, clear(cx + dx * s, cy + dy * s, g + 1.2, cx + dx * s + dy * 10, cy + dy * s - dx * 10, g + 1.6) or 10.0)
                    end
                    if room >= 5.2 then
                        local score = half * 1.2 + math.min(room, 8.0) - (math.abs(off[1]) + math.abs(off[2])) * 0.5 - math.abs(shift) * 0.3 - math.min(k, 12 - k) * 0.12
                        if not bestScore or score > bestScore then
                            room = room - 0.5
                            best, bestScore = { x = cx, y = cy, z = oz, dx = dx, dy = dy, room = room, heights = heights, wall = half - SPARE, gap = math.max(3.2, math.min(GAP, room * 1.224 - 2.4)) }, score
                        end
                    end
                end
            end
        end
        if best and best.wall > 8.0 and best.room > 7.0 then break end
    end
    if best and DevLog then DevLog(('広さ 左右 %.1f m 離れられる幅 %.1f m 奥 %.1f m'):format(best.wall * 2, best.gap, best.room)) end
    return best
end

function Stage.point(st, x, y)
    local half = st.wall + SPARE
    local i = math.max(0, math.min(N - 0.001, (x + half) / (half * 2) * N))
    local n = math.floor(i)
    local z = st.heights[n + 1] + (st.heights[n + 2] - st.heights[n + 1]) * (i - n)
    return vector3(st.x + st.dx * x, st.y + st.dy * x, z + (y or 0))
end
