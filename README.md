# Blood and Sand

A real-time gladiator action roguelite for Windows, built in Godot 4.8. Current state: **combat prototype**.

## Play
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
| Q / E / F | Shield bash / shield charge / kick (breaks blocks) |
| Middle click, wheel | Lock on, switch target |
| Esc | Pause and options |

Warning symbols: white circle = block, parry or dodge; yellow triangle = heavy, wrecks your guard; red cross = unblockable, dodge it.

## Test
```
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/run_input.gd
godot --path . -- --demo=2 --shots=C:/some/folder
```
Add `-- --only=rules` (or `first_blood`, `pair`, `bull`) to run one part of the main suite; the parts can run side by side.
The last command has a bot play fight 2 and saves screenshots.

To run every part at once in Git Bash: `./run_checks.sh <path to the Godot console exe>`. To render the dodges and a knockdown in stages: `godot --path . --script res://tests/pose_sheet.gd -- <folder>`.

## Add content
Edit the JSON in `data/`: `attacks.json` (timing, reach, damage), `fighters.json` (stats, look, AI patterns), `fights.json` (encounters).

## Replace the generated art
`scripts/view/rig.gd` builds the body from shapes. A real model needs a node with the same surface: `build`, `set_pose`, `jolt`, `fall`, `rise`, `step_ragdoll`, `flash`, `blade_tip`, `blade_base`. Combat never reads anything from the visuals.
