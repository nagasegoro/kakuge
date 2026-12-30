# Changelog

## [0.1.1] - 2026-12-30
- A player whose connection is lost during a match now loses, instead of the match having no result. `LostSeconds` (time limit) and `LostIsLoss` (loss or no result) can be set in `config.lua`. / 試合中に通信が途絶えた人は負けになる(前は記録なし)。秒数と、負けにするか記録なしにするかは `config.lua` で変えられる。
- Other matches cannot be started while a challenge is waiting for a reply. / 申し込みの返事を待つ間は、ほかの試合を始められない。
- A frozen opponent no longer blocks your next match. / 相手のゲームが固まっても、次の対戦ができる。

## [0.1.0] - 2026-12-30
First public version. / 最初の公開版。
- A 2D fighting game played on the spot with your own character, against players or street NPCs. Best of three rounds, side camera, life / guard / energy gauges.
- Punches, kicks, throws, crouching, jumping, dashes, guarding, combos and guard breaks. Cars and passers-by can get in the way.
- Seven special moves, learned by beating NPCs who use them (two stars: one move, three stars: two moves). Two slots to equip them.
- Move inputs can be changed in `config.lua`; each player can change their own keys on the `/fight` screen.
- Ranked and practice matches between players. Only ranked matches count for the record and ranks; you can ask your own rank or one above. The ranks can be changed in `config.lua`.
- People nearby see the match too: the same motions, effects and sounds.
- Japanese and English.
