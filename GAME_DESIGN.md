# Design notes

The full vision is a separate design document (working title "Blood & Laurel"). This file records what is built and why.

- **Skill first.** There are no dice rolls.
- **The blade is the hitbox.** `scripts/sim/blade.gd` works out where the weapon is from the same poses the animation shows. Players' blades are 8 cm more generous than enemies'.
- **Weapon identities.** Sword and shield: average damage, sturdy, wide parry timing, cheap blocks, the shield can come up late in a windup, but perfect play pays less. Dual swords: most damage, least health, worst block. Trident and net: least damage, longest reach, most control. `--only=identity` checks these with bots, including a clumsy beginner bot.
- **Trails** are drawn from the hit test's own path, in the air and on the sand. The reach line marks where a light attack can land and turns gold when one would.
- **Impale** holds a victim on the spear (`held_by`), then slams them. It is freed if the spearman is interrupted.
- **Slot machine.** After each first win on a lap, the host rolls three effects per player and each keeps one. The host does all rolling, so results cannot be faked. The next fight waits for everyone; after 45 s the host keeps the rarest for anyone who has not chosen. Rewards reset when a new run starts from the title or lobby.
- **Laps.** Going again after the Bull adds 40% enemy health and 15% enemy damage per lap.
- **Commitment.** After the first moment, an attack cannot be steered or cancelled, and it steps the fighter forward.
- **Give and take.** Every hit staggers. After 2-3 in a row the target braces (blue) for about a second: hits still hurt but no longer interrupt, and enemies use it to answer. A perfect parry removes it. Players get the same protection.
- **Ultimates** charge mostly from perfect parries and perfect dodges (22% each), a little from damage. They cannot be interrupted.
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
