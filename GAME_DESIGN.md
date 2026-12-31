# Design notes

The full vision is a separate design document (working title "Blood & Laurel"). This file records what is built and why.

- **Skill first.** Hits come from weapon reach, arc and timing. There are no dice rolls.
- **One rule set.** Enemies send the same inputs as players and obey the same stamina, posture and recovery rules.
- **Simulation is separate from display.** `scripts/sim` takes inputs and produces state and events. Online play will have the host run it while clients send `FighterInput` and receive snapshots.
- **Hit-stop and camera shake are display only**, so they can never slow another player's game.
- **Stun chains are capped.** After two staggers a fighter becomes steady for a moment.
