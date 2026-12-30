fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'kakuge'
author 'N.GORO & Claude'
description 'Kakuge - a 2D fighting game played with your own character. / 自分のキャラで戦う、横から見た 2D の格闘ゲーム。'
version '0.1.3'
license 'MIT'

ui_page 'web/index.html'
files { 'web/index.html', 'web/style.css', 'web/sound.js', 'web/fx.js', 'web/app.js' }

shared_scripts { 'config.lua', 'shared/clips.lua', 'shared/moves.lua', 'shared/inputs.lua', 'shared/engine.lua', 'shared/cpu.lua', 'shared/npc.lua', 'shared/rank.lua' }
client_scripts { 'client/stage.lua', 'client/view.lua', 'client/hazard.lua', 'client/sync.lua', 'client/match.lua', 'client/crowd.lua', 'client/info.lua', 'client/main.lua' }
server_scripts { 'server/record.lua', 'server/arts.lua', 'server/crowd.lua', 'server/main.lua' }
