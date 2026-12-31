# Blood and Sand

A real-time gladiator action roguelite for Windows, built in Godot 4.8. Current state: **combat prototype**.

## Play
Download **BloodAndSandLauncher.exe** from the [latest release](https://github.com/aleinin/blood-and-sand/releases/latest) and run it. It installs the game to `%LOCALAPPDATA%\BloodAndSand`, updates it whenever you open it, and starts it.

**Together (2-4 players):** one person hosts and shares the five-letter code, and the others join with it. The host's PC runs the fight, so if the host leaves, the game ends. Anyone else can drop and rejoin with the same code.

## Run from source
1. Install Godot 4.8 (`winget install GodotEngine.GodotEngine`).
2. Open `project.godot` and press F5, or run `godot --path .` in this folder.

## Controls
| Input | Action |
|---|---|
| WASD / mouse | Move / aim |
| Left click (hold) | Light attack chain (heavy or charged attack) |
| Right click | Block. Tap just before impact to parry |
| Space | Dodge: forward roll, back-flip or side spin, depending on direction |
| Shift | Sprint |
| Q / E / F | Your weapon's three abilities |
| R | Ultimate, once charged. Perfect parries and perfect dodges charge it fastest |
| Middle click, wheel | Lock on, switch target |
| Esc | Pause and options |

**After each fight you win**, pull the slot machine: three reels, each with a common, rare, epic or legendary effect. Keep one. Effects last for the whole run, and beating the Bull lets you go again against tougher foes.

Warning symbols: white circle = block, parry or dodge; yellow triangle = heavy, wrecks your guard; red cross = unblockable, dodge it; blue square = braced, so hits will not stagger them and it is their turn.

| Weapon | Q | E | F | R |
|---|---|---|---|---|
| Sword and shield | Shield throw | Mars descends (leaping slam) | Spartan kick | Wrath of Capua |
| Dual swords | Pounce | Whirling blades | Viper step | Hundred cuts |
| Trident and net | Net throw | Impale | Reaping sweep | Neptune's wrath |

## Test
```
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/run_input.gd
godot --path . -- --demo=2 --shots=C:/some/folder
```
Add `-- --only=rules` (or `first_blood`, `pair`, `bull`) to run one part of the main suite; the parts can run side by side.
The last command has a bot play fight 2 and saves screenshots.

To run every part at once in Git Bash: `./run_checks.sh <path to the Godot console exe>`. Balance parts also take `--style=player`, `dual` or `net`. `tests/swing_sheet.gd` renders stances and swings. To render the dodges and a knockdown in stages: `godot --path . --script res://tests/pose_sheet.gd -- <folder>`.

Online tests: `tests/net_test.sh <Godot console exe> <players> <fight> <delay ms> [log folder] [drop|slowload|next]` plays a full fight between separate copies of the game. The last word adds a dropped player, a slow loader, or a second fight straight after.

## Release
Update `RELEASE_NOTES.md` and the version in `project.godot`, then push a tag such as `v0.3.0`. The tutorial lives in `scripts/game/tutorial.gd` and the guide text in `scripts/ui/menu.gd`; update both when a sign or word changes. GitHub builds and publishes the game, the launcher and `manifest.txt`, which tells launchers what changed. `launcher/build.ps1` builds the launcher locally with the compiler included in Windows. If network messages change, raise `VERSION` in `scripts/net/session.gd`.

## Add content
Edit the JSON in `data/`: `attacks.json` (timing, steps, damage; reach comes from the animation), `fighters.json` (stats, look, AI patterns), `fights.json` (encounters), `boons.json` (slot machine effects and odds).

## Replace the generated art
`scripts/view/rig.gd` builds the body from shapes. A real model needs a node with the same surface: `build`, `set_pose`, `plant`, `unwind`, `jolt`, `fall`, `rise`, `step_ragdoll`, `flash`, `glow`, `blades`, `net_bundle`. The hit test follows the poses in `poses.gd` and the weapon lengths in `scripts/sim/blade.gd`, so keep those in step with any new animation (a test compares them).
