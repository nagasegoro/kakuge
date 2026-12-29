-- 開発用。/fightcrowd の 2 人(どちらも NPC)を、呼んだ本人にも見せる
RegisterNetEvent('kakuge:devcrowd', function(stage, one, two)
    if Shows.fits(stage, source) then Shows.open(source, stage, { net = one }, { net = two }, true) end
end)
