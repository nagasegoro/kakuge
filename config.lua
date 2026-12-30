Config = {}

Config.Command = 'fight'          -- 情報画面(戦績・必殺技スロット・操作ボタン)を開くコマンド(キーは、各自がゲームの設定画面で割り当てる)
Config.ChallengeCommand = 'fightnow' -- 近くの人にすぐ挑むコマンド(同上)
Config.Locale = 'ja'              -- ja / en
Config.Range = 3.5                -- 申し込める距離(m)。ox_target の項目に使う
Config.CommandRange = 7.0            -- コマンドで挑める人の距離(m)
Config.AcceptSeconds = 15         -- 返事を待つ時間
Config.InputDelay = 1             -- プレイヤーどうしの試合で、キーの効きをわざと遅らせるコマ数(1 コマ = 約 0.017 秒。0〜11)。小さいほど反応が速く、大きいほど相手の動きが飛びにくい。回線が遅いときは自動で増える
Config.LostSeconds = 8            -- プレイヤーどうしの試合で、通信がこの秒数を超えて途絶えたら試合を終える(3 以上。短いほど、一時的な乱れでも終わる)
Config.LostIsLoss = true          -- 上のとき、途絶えた人を負けにする。false = 記録なし(自分で抜けた人・降参した人は、どちらでも負け)
Config.UseTarget = true           -- ox_target があれば、人を見たときの項目にも出す
Config.Npc = true                 -- 街の NPC にも挑めるようにする
Config.NpcLevel = 0               -- NPC の強さ。1 弱い・2 ふつう・3 強い・0 人によって違う
Config.Ranked = true              -- ランク戦を使う。戦績とランクに残るのはランク戦だけ(練習試合と NPC 戦は数えない)。false なら練習試合だけ
Config.RankStart = 1000           -- はじめの点
Config.RankUp = 1                 -- ランク戦を申し込める相手。自分より何個上のランクまでか(同じランクには、いつでも申し込める)
Config.RankDown = 0               -- 同じく、何個下のランクまでか
Config.RankSwing = 32             -- 1 試合で動く点の大きさ。同じ点どうしなら、この半分だけ動く
-- ランク。必要な点の低い順に書く。数は増やしても減らしてもよい。points = 必要な点(最初は 0)・color = 札の色
Config.Ranks = {
    { points = 0, ja = 'ブロンズ', en = 'Bronze', color = '#c98a55' },
    { points = 1050, ja = 'シルバー', en = 'Silver', color = '#c9d2d8' },
    { points = 1150, ja = 'ゴールド', en = 'Gold', color = '#ffcf3a' },
    { points = 1270, ja = 'プラチナ', en = 'Platinum', color = '#8fe0d2' },
    { points = 1400, ja = 'ダイヤ', en = 'Diamond', color = '#8fc4ff' },
    { points = 1550, ja = 'マスター', en = 'Master', color = '#e59bff' },
}
Config.LearnArts = true           -- 必殺技を、使ってくる NPC に勝って覚える。false なら、はじめから全員が全部覚えている
-- 必殺技の出し方。方向を 2〜4 個と、最後にボタンを、空白で区切って書く(サーバーの全員に共通)
-- 方向: down 下・forward 前(相手のほう)・back 後ろ / ボタン: punch パンチ・kick キック・throw 投げ
-- どの技も違う出し方にする。まちがいがあれば、サーバーの画面に知らせを出して、最初の出し方を使う
Config.ArtInputs = {
    cast = 'down forward punch',    -- 飛び道具
    upper = 'down down punch',      -- 跳び頭突き
    flurry = 'down forward kick',   -- 連続蹴り
    counter = 'down back punch',    -- 当て身
    tackle = 'down back kick',      -- 突進タックル
    slam = 'down down kick',        -- つかみ投げ
    ground = 'down forward throw',  -- 地をはう衝撃波
}
Config.StartArts = 0              -- はじめから覚えている必殺技(下と同じ、足し算の数)
Config.MaxArts = 2                -- 必殺技スロットの数
Config.NpcArts = { 0, 1, 2 }       -- NPC が持つ必殺技の数。強さ 1〜3 の順。どの技かは、見た目によって決まる
Config.LearnChance = { 0.0, 0.25, 0.40 } -- 勝ったとき、まだ覚えていない技を 1 つ覚える確率。強さ 1〜3 の順
Config.EffectSize = 0.6           -- 当たり・ガードのエフェクトの大きさ(1.0 が元の大きさ)
Config.Hazards = true             -- 戦っている所を通る車や通行人の影響を受ける
Config.CarelessDrivers = 0.5      -- 戦っている人をよけない車の割合(0〜1)。近くにほかのプレイヤーがいるときは 0 になる
Config.Crowd = true               -- 近くにいる人の画面にも、試合の動き・エフェクト・音を出す
Config.CrowdRange = 60.0          -- 見える距離(m)
-- 勝ったときの動き(ゲームの標準エモートの 辞書・名前)。毎回この中から選ぶ
Config.WinEmotes = {
    { 'anim@mp_player_intcelebrationmale@knuckle_crunch', 'knuckle_crunch' },
    { 'anim@mp_player_intcelebrationmale@thumbs_up', 'thumbs_up' },
    { 'anim@mp_player_intcelebrationmale@shadow_boxing', 'shadow_boxing' },
    { 'anim@mp_player_intcelebrationmale@air_guitar', 'air_guitar' },
    { 'anim@mp_player_intcelebrationmale@salute', 'salute' },
    { 'rcmfanatic1celebrate', 'celebrate' },
}
Config.NpcMission = false         -- ほかのリソースが出した NPC(店員など)にも挑めるようにするか
