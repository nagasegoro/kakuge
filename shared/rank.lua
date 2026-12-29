-- ランク戦を申し込める相手か。ランクは Config.Ranks の何番目か
Rank = {}

function Rank.allows(mine, theirs)
    local up = theirs - mine
    return up <= Config.RankUp and -up <= Config.RankDown
end
