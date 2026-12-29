-- NPC の強さと使う必殺技。見た目(モデル)で決まるので、同じ見た目の人はいつも同じ。サーバーも同じ計算で確かめる
Npc = { order = { 'cast', 'upper', 'flurry', 'counter', 'tackle', 'slam', 'ground' } }

function Npc.level(model)
    return Config.NpcLevel > 0 and Config.NpcLevel or (model & 0xFFFFFFFF) % 3 + 1
end

function Npc.arts(model)
    local left, k, mask = { table.unpack(Npc.order) }, (model & 0xFFFFFFFF) // 3, 0
    for _ = 1, math.min(Config.NpcArts[Npc.level(model)] or 0, #left) do
        mask = mask | Arts[table.remove(left, k % #left + 1)]
        k = k // (#left + 1)
    end
    return mask
end
