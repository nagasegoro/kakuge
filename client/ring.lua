-- 試合の邪魔をさせない。戦う線の上と、カメラとの間に入った車と人を、戦っている人の画面でだけ見えなくする(当たりにも影響しない)
Ring = {}
local R

function Ring.open(stage, skip)
    R = { stage = stage, at = vector3(stage.x, stage.y, stage.z), skip = skip, list = {}, size = {}, next = 0 }
end

function Ring.close() R = nil end

-- s = 戦う線にそった位置・d = カメラの側への距離・r = 物の大きさ
function Ring.inside(stage, s, d, r)
    return math.abs(s) < stage.wall + 2.5 + r and d > -1.0 - r and d < stage.room + 1.0 + r
end

local function radius(e)
    local model = GetEntityModel(e)
    if not R.size[model] then
        local a, b = GetModelDimensions(model)
        R.size[model] = math.max(b.x - a.x, b.y - a.y) / 2
    end
    return R.size[model]
end

local function scan()
    R.list = {}
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if #(GetEntityCoords(v) - R.at) < 60.0 then R.list[#R.list + 1] = { v, radius(v) } end
    end
    for _, p in ipairs(GetGamePool('CPed')) do
        if not R.skip[p] and #(GetEntityCoords(p) - R.at) < 60.0 then
            local v = GetVehiclePedIsIn(p, false)
            R.list[#R.list + 1] = { p, v ~= 0 and radius(v) or 0.4, v ~= 0 and v or nil }
        end
    end
end

function Ring.update()
    if not R then return end
    local now, st = GetGameTimer(), R.stage
    if now >= R.next then
        R.next = now + 250
        scan()
    end
    for _, e in ipairs(R.list) do
        if DoesEntityExist(e[1]) then
            local at = GetEntityCoords(e[3] and DoesEntityExist(e[3]) and e[3] or e[1])
            local x, y = at.x - st.x, at.y - st.y
            if math.abs(at.z - st.z) < 12.0 and Ring.inside(st, x * st.dx + y * st.dy, x * st.dy - y * st.dx, e[2]) then SetEntityLocallyInvisible(e[1]) end
        end
    end
end
