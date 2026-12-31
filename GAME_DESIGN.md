# Design notes

The full vision is a separate design document (working title "Blood & Laurel"). This file records what is built and why.

- **Skill first.** There are no dice rolls.
- **The blade is the hitbox.** `scripts/sim/blade.gd` works out where the weapon is from the same poses the animation shows. Players' blades are 8 cm more generous than enemies'.
- **Weapon identities.** The trident sets the bar for fun; lift the others to it rather than cutting it back.
  - Sword and shield: the easiest. Blocks are cheap and cover almost all round, and any block or parry arms a riposte that floors the enemy. The shield is also a weapon: thrown (it ricochets) or slammed down from a leap.
  - Dual swords: momentum. Each hit adds frenzy (4% speed and damage, up to 6 stacks), lost on taking a hit. Pounce pins, the whirlwind is steerable, and a perfect dodge resets Viper step.
  - Trident and net: reach and control.
  `--only=identity` checks these with bots, including a clumsy beginner bot.
- **Trails** are drawn from the hit test's own path, in the air and on the sand. **Marks on the sand** (`scripts/view/zone.gd`) show exactly the ground the next attack will hit, including which version of the swing comes next, and enemy attacks on their way. `Blade.zone` uses the same shapes as the hit test; a test compares the two at about 1,500 random positions.
- **Impale** holds a victim on the spear (`held_by`), then slams them. It is freed if the spearman is interrupted.
- **Slot machine.** After each first win on a lap, the host rolls three effects per player and each keeps one. The host does all rolling, so results cannot be faked. The next fight waits for everyone; after 45 s the host keeps the rarest for anyone who has not chosen. Rewards reset when a new run starts from the title or lobby.
- **Laps.** Going again after the Bull adds 40% enemy health and 15% enemy damage per lap.
- **Knockdowns** last about 2 seconds for enemies, who can be hit while down. Players are safe while down. A launched enemy knocks over companions they crash into.
- **Commitment.** After the first moment, an attack cannot be steered or cancelled, and it steps the fighter forward.
- **Give and take.** Every hit staggers. After 2-3 in a row the target braces (blue) for about a second: hits still hurt but no longer interrupt, and enemies use it to answer. A perfect parry removes it. Players get the same protection.
- **Ultimates** charge from perfect parries and dodges (40% each), blocks, kills, damage and slowly with time. The aim is several per fight. They cannot be interrupted.
- **Animation variety.** Each move has several versions, chosen from the attack counter so every player sees the same one.
- **Everyone starts together.** Online, a fight begins only when every connected player reports it has loaded (20 s limit, and dropped players are not waited for), then counts down.
- **One rule set.** Enemies send the same inputs as players and obey the same stamina, posture and recovery rules.
- **Simulation is separate from display.** `scripts/sim` takes inputs and produces state and events. Online play will have the host run it while clients send `FighterInput` and receive snapshots.
- **Hit-stop and camera shake are display only**, so they can never slow another player's game.
- **Enemies follow a fixed cycle.** Each type repeats its own ordered combos so players can learn them. A reaction (for example, bashing someone who only blocks) can cut in, but never twice in a row.
- **Slow motion** (perfect parry, perfect dodge, critical, kill) lives in `scripts/game/slowmo.gd` and scales local time only. Online, only the final kill slows time, for everyone at once; other moments keep the camera push-in at full speed.
- **Online play.** The host runs the fight. Each client predicts its own fighter and sees others about 70 ms in the past. Enemy swings at a remote player are judged once that player has seen them (up to 300 ms), so a parry that was on time on their screen counts.
- **Group scaling.** The first two fights add an enemy per extra player; the Bull gains 75% health per extra player. More players also means more enemies attacking at once.
- **Ragdolls and hit jolts are display only.** Sword swings track the simulation exactly so they stay readable.
