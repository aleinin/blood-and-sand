# Design notes

The full vision is a separate design document (working title "Blood & Laurel"). This file records what is built and why.

- **Skill first.** Hits come from weapon reach, arc and timing. There are no dice rolls.
- **One rule set.** Enemies send the same inputs as players and obey the same stamina, posture and recovery rules.
- **Simulation is separate from display.** `scripts/sim` takes inputs and produces state and events. Online play will have the host run it while clients send `FighterInput` and receive snapshots.
- **Hit-stop and camera shake are display only**, so they can never slow another player's game.
- **Enemies follow a fixed cycle.** Each type repeats its own ordered combos so players can learn them. A reaction (for example, bashing someone who only blocks) can cut in, but never twice in a row.
- **Slow motion** (perfect parry, perfect dodge, critical, kill) lives in `scripts/game/slowmo.gd` and scales local time only. Co-op needs a shared or display-only version.
- **Ragdolls and hit jolts are display only.** Sword swings track the simulation exactly so they stay readable.
- **Stun chains are capped.** After two staggers a fighter becomes steady for a moment.
