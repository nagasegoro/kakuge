-- 開発用の記録。使うときは fxmanifest.lua の client_scripts に足す(ふだんは読み込まない)
local lines = {}
function DevLog(t)
    lines[#lines + 1] = t
    while #lines > 60 do table.remove(lines, 1) end
end
CreateThread(function()
    local sent = 0
    while true do
        Wait(1500)
        local s = Match.debug and Match.debug()
        if s then DevLog(s) end
        if #lines > 0 and (s or sent ~= #lines) then
            sent = #lines
            TriggerServerEvent('dev_tools:report', 'autotest', table.concat(lines, '\n'))
        end
    end
end)
