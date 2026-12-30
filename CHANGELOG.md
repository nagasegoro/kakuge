# Changelog

## [0.1.4] - 2026-12-31
- You are always on the left of your own screen, with your name and gauges on the left. Before, the challenged player was on the right. / 自分の画面では、いつも自分が左(名前とゲージも左)。前は、申し込まれた人が右だった。
- Traffic and passers-by no longer affect a match, so nobody can use a car to disturb it. Vehicles and people that enter the fighting space are hidden on the fighters' screens. `Hazards` and `CarelessDrivers` were removed from `config.lua`. / 車と通行人の影響をなくした(車での嫌がらせを防ぐため)。戦う場所に入った車と人は、戦っている人の画面では見えない。`config.lua` の `Hazards` と `CarelessDrivers` は廃止。

## [0.1.3] - 2026-12-31
- In player matches, a move that arrives late is shown from its start, slightly sped up, instead of jumping into the middle. / プレイヤーどうしの試合で、遅れて届いた技を、途中からではなく、出だしから少し早回しで見せる。

## [0.1.2] - 2026-12-31
- Player matches respond much faster: your own move is shown at once while the opponent's input is predicted, and corrected if the prediction was wrong (rollback). `InputDelay` in `config.lua` sets the remaining delay. / プレイヤーどうしの試合の反応を速くした。相手の入力を予想して先に進め、違っていたら直す(ロールバック)。残りの遅れは `config.lua` の `InputDelay` で変えられる。
- After a player match, one line about the connection (rollbacks, waiting time, fps) is written to the F8 console. / 試合のあと、通信の様子を F8 の画面に 1 行出す。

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
