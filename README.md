# Kakuge

A **2D fighting game played with your own character**, for FiveM. Challenge a player or a street NPC and the camera moves to the side: two fighters, best of three rounds, right where you stand. Special moves are learned by beating NPCs who use them.

> **Status: early version (v0.1.3).** The author tested it in the game against NPCs, and with two players on two PCs. Checked by calculation only: what a third player sees, records and ranks. Not tested: gamepads, servers with many players.

It needs OneSync. `ox_lib` is needed for the `/fight` screen, `ox_target` (optional) adds "Challenge" when you look at someone. No framework and no database: records are kept in the resource's own storage on the server.

## Setup
1. Put the folder in `resources/`, **named `kakuge`**.
2. Add `ensure kakuge` to `server.cfg`, after `ox_lib` and `ox_target`.
3. For English, set `Config.Locale = 'en'` in `config.lua`.

## How to play
- Look at a person with `ox_target` and choose "Challenge", or use `/fightnow` next to them. With a player you choose a **ranked match** or a **practice match**. Only ranked matches count for ranks and records; you can ask someone of your own rank or one rank above (`RankUp`, `RankDown`). It needs a flat, open place about 10 m wide.
- A challenged player answers with **Y** (accept) or **N** (decline).
- `/fight` opens your record and rank, the special move slots, the moves you know and the key settings.

| | Default key |
|---|---|
| Move (away from the opponent = block, twice = dash) | A / D |
| Jump / crouch | W / S |
| Punch light / heavy | U / I |
| Kick light / heavy | J / K |
| Throw, and escape from a throw | L |
| Settings, give up | Esc |

Each player can change the keys on the `/fight` screen and reset them there.

### Special moves
You start with none. An NPC with two stars uses one, an NPC with three stars uses two; beating them gives a chance to learn a move you do not know yet. Two can be equipped at a time, and each use costs one energy bar.

| Move | Default input |
|---|---|
| Energy shot | down, forward, punch |
| Flying headbutt | down, down, punch |
| Flurry kicks | down, forward, kick (mash to extend) |
| Counter | down, back, punch |
| Rushing tackle | down, back, kick |
| Command throw | down, down, kick |
| Ground wave | down, forward, throw |

For the two that use "back", let go of down before pressing the button.

## Settings (`config.lua`)
| Setting | Meaning |
|---|---|
| `Command` / `ChallengeCommand` | Commands for the info screen / a quick challenge |
| `Npc`, `NpcLevel`, `NpcMission` | Fight NPCs; their strength (0 = depends on the person); also NPCs made by other resources |
| `Ranked`, `RankUp`, `RankDown`, `RankStart`, `RankSwing`, `Ranks` | Ranked matches; how many ranks above / below you can ask. Add, remove or rename ranks freely, lowest points first |
| `LearnArts`, `StartArts`, `MaxArts` | Learn moves from NPCs (`false` = everyone knows all); moves known from the start (sum of 1 shot, 2 headbutt, 4 flurry, 8 counter, 16 tackle, 32 command throw, 64 ground wave); number of slots |
| `ArtInputs` | Input of each special move: two to four of `down` `forward` `back`, then `punch`, `kick` or `throw`. The same for everyone on the server |
| `NpcArts`, `LearnChance` | Number of moves / chance to learn, for NPCs with 1, 2 and 3 stars |
| `Hazards`, `CarelessDrivers` | Traffic and passers-by affect the match; share of drivers who do not swerve |
| `Crowd`, `CrowdRange` | Show matches to people nearby; how far (m) |
| `InputDelay` | Frames (about 0.017 s each) by which your keys are held back in player matches. Lower = quicker response, higher = the opponent jumps less. Raised automatically on slow connections |
| `LostSeconds`, `LostIsLoss` | Seconds without a signal before a player match ends, and whether the player who lost the connection loses (`false` = no result). Quitting is always a loss |
| `EffectSize`, `WinEmotes` | Size of the hit effects; emotes for the winner |

## For other resources
- `exports.kakuge:IsFighting()` (client): `true` during a match.
- `exports.kakuge:teachArt(source, name)` / `knowsArt(source, name)` (server). Names: `cast` `upper` `flurry` `counter` `tackle` `slam` `ground`.
- Events: `kakuge:finished` (client, `{ npc, won, ranked }`), `kakuge:result` (server, both player ids and the winner: 0, 1 or 2, and whether it was ranked).
- `/fightforget [player id]` (admin, ACE `command.fightforget`) clears the learned moves.

## Known issues
- In a match between players, a key takes effect about 0.07 to 0.2 seconds later, to keep both screens equal.
- People nearby see the match with a short delay and without the gauges.
- Whether an NPC was beaten is reported by the player's own game. Records count ranked matches between players only, and only when both games agree on the result.

## Rebuilding the animations (optional)
The built file is in `stream/`. To change the motions you need Python with NumPy and Pillow, a skeleton exported from your own copy of the game (`FIGHT_SKELETON`, not included) and an `xml2bin` converter built on CodeWalker.Core (`FIGHT_XML2BIN`, not included). Edit `tools/motions.py`, raise the number in `NAME` in `tools/build_anim.py`, then run it. `tools/check_ui.py` tests the screen, `tools/make_release.py` builds the release zip. `dev/` holds test commands; it is not loaded.

## License
MIT (see `LICENSE`). Copyright (c) 2026 N.GORO & Claude.

The fighting motions, effects, sounds, screens and scripts were made for this resource. The winner's emotes are the game's own; they are only referenced by name and are not included.
