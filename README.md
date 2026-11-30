# Smackyard

A 1v1 ladder-style slapstick brawler for Roblox. MVP scope: Levels 1–3 in a single
Backyard Arena, Mortal Kombat-style enemy walkouts, core combat and basic weapon
progression (see the requirements doc for the full spec).

Everything is built from code: the arena, the buff trash enemies, the HUD and all
animations are generated at runtime, so the repo is the whole game. No meshes,
animations or images need uploading.

## Run it

1. Install the toolchain with [Rokit](https://github.com/rojo-rbx/rokit): `rokit install`
   (installs Rojo, Selene and StyLua at the versions in `rokit.toml`).
2. Install the [Rojo Studio plugin](https://rojo.space/docs/v7/getting-started/installation/).
3. `rojo serve` in this folder.
4. Open a new **Baseplate** place in Roblox Studio, click **Connect** in the Rojo plugin, then **Play**.

To test saving in Studio, publish the place and enable
*Game Settings → Security → Enable Studio Access to API Services*. Without it the game
still runs; progress just isn't saved (you'll see a warning in Output).

## Controls

| Input | Action |
| --- | --- |
| Left click (M1) | Light Smack, 3-hit combo |
| E | Heavy Smack: 0.4s wind-up, huge knockback + ragdoll, 3s cooldown |
| R | Uppercut: quick launcher that pops enemies into the air, 1.2s cooldown |
| Q | Dodge/dash with i-frames, 2s cooldown |
| 1 / 2 / 3 | Equip Bare Hands / Rolled-Up Newspaper / The Flip-Flop |

Touch devices get on-screen SMACK / HEAVY / UPPER / DODGE buttons; gamepads use R2 / X / Y / B.

Animations are procedural keyframe clips (`src/shared/Modules/Animations.luau`) played on the client by
`src/client/ProcAnimator.luau`, which writes `Motor6D.Transform` every frame for smooth eased motion.

## How a level plays

`Idle → Intro → Fighting → Victory / Defeat`

1. Pick a level on the backyard panel (levels unlock in order).
2. The camera locks to a low angle on the garage, the door rolls up, the enemy struts out,
   does its signature move, and the title card slams in. `[Skip Intro]` jumps straight to the fight.
3. "FIGHT!" — beat the enemy to earn Plastic Caps and unlock the next weapon (auto-equipped).
4. Victory / Defeat modal: Next Level, Replay, Retry or Back to Yard.

| Level | Enemy | Attacks | Reward |
| --- | --- | --- | --- |
| 1 | Buff Water Bottle | Rapid Chops, Plastic Bounce | 50 caps + Newspaper |
| 2 | Jacked Milk Carton | Spinning Kick (0.8s tell), Jab, Sour Splash slowing puddles | 100 caps + Flip-Flop |
| 3 | Sensei Trash Can | Lid Block (flank or Heavy to break), Flying Dropkick (>20 studs), Lid Slam stun | 250 caps |

## Code layout

```
src/shared/Modules        -> ReplicatedStorage.Modules
  EnemyConfigs            stats, taglines, attacks, rewards, colours for levels 1-3
  WeaponConfigs           damage / knockback multipliers, reach, swing speed, SFX
  GameConfig              all combat, intro-timing and arena tuning numbers
  SoundIds                every SFX id in one place (swap in your own audio here)
  Remotes                 the remote events and their payloads

src/server                -> ServerScriptService
  Main.server             bootstrap
  LevelManager            per-player state machine, garage door, walkout, rewards
  EnemyAI                 state-based AI for each enemy + authoritative hit/ragdoll/death
  CombatService           validates player attacks: cooldowns, wind-up, reach, facing, weapons
  PlayerSessions          per-player fight state, player damage / knockback / stun / slow
  ArenaBuilder            builds the fenced backyard, garage and invisible bouncy walls
  EnemyBuilder            builds the buff enemy rigs and shatters them on defeat
  EnemyAnimator           procedural Motor6D poses and the signature intro moves
  WeaponVisuals           the newspaper / flip-flop models in the player's hand
  DataService             DataStore save/load (caps, highest level cleared, equipped weapon)
  Physics                 knockback maths

src/client                -> StarterPlayer.StarterPlayerScripts
  Main.client             bootstrap
  IntroController         Scriptable camera, title card, Skip button, FIGHT! flash
  CombatController        M1 / E / Q / 1-3 input, dash, aim assist, knockback + stun on self
  HudController           fight bars, hotbar + cooldowns, caps, level select, result modal
  FxController            SFX, particles, screen shake, hit-stop, damage numbers, telegraphs
  CharacterAnim           procedural arm swings for the player's avatar (R15 and R6)
  ClientState             shared client-side cooldown/cutscene flags
```

### Design notes

- **Server-authoritative.** Clients only send intents (`Attack "Light"/"Heavy"/"Uppercut"`, `Dodge`, `Equip`,
  `StartLevel`). The server enforces cooldowns, the heavy wind-up, reach and facing, i-frames,
  weapon ownership and level unlocks, and runs all enemy AI and damage.
- **One backyard per player.** Each player gets a private arena (spaced 500 studs apart, 100 studs
  up), so fights are always 1v1 even on a full server.
- **Sounds** default to sounds that ship with Roblox so the game isn't silent. For the real
  bonk / splat / CLANG / WHAP / SLAP, put Creator Store audio ids into `SoundIds.luau`.

## Checks

```
stylua --check src
selene src
```

CI runs both on every push.
