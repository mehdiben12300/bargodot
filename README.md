# Bar — first-person café/bar simulator (Godot 4.7)

You are both waiter and bartender: one person running the bar and the tables.
Open the project in **Godot 4.7** (Forward+, Jolt physics) and press **F5**.

## Controls

| Key | Action |
|---|---|
| W A S D / arrow keys | Move |
| Shift | Hurry (forward only) |
| Mouse | Look |
| E | Interact: pick up an item, place it on the counter/a table, use the coffee machine |
| H | Toggle head bob / strafe lean |
| Esc | Release the mouse (click the game window to recapture it) |

You carry at most **2 items** (one per hand, shown bottom-right). E places the
item you picked up most recently; a gold ring shows where it will land.

All keys are Input Map actions (Project Settings → Input Map), not hard-coded.

## Folder structure

```
assets/map/                Original bar model (FBX/OBJ/3DS/STL/MAX) + Textures/Maps. Never modified.
scenes/
  main/Main.tscn           Main scene: level + player.
  level/bar_level.tscn     Instances the map; lights, environment, reflection probe,
                           interactables, placement surfaces and spots.
  level/bar_collisions.tscn  Generated box/cylinder collisions (see scripts/tools).
  player/player.tscn       First-person player: camera, interaction ray, hands, HUD.
  items/                   Holdable items (glass.tscn, cup.tscn).
scripts/
  player/                  player.gd (movement/look), hands.gd (two hand slots).
  interaction/             interactable.gd (base component), interactor.gd (camera ray),
                           message_interactable.gd (prototype helper).
  items/                   holdable_item.gd (pick up / carry / place).
  placement/               placement_surface.gd, placement_spot.gd.
  props/                   coffee_machine.gd (example stateful interactable).
  level/                   bar_level.gd (applies rebuilt materials, hides heavy decor).
  tools/                   Headless generators (re-run if the map changes):
                           build_bar_collisions.gd, build_map_materials.gd.
resources/
  materials/map/           196 rebuilt map materials (one .tres per original material).
  materials/items/         Glass/ceramic for items. Plus outline + placement preview.
  shaders/                 Foliage cut-out shader, interaction outline shader.
  bar_environment.tres     WorldEnvironment settings.
ui/                        HUD: crosshair, prompt, hands display, messages.
licenses/                  Third-party license texts.
git-resources/             Reference repos only (has .gdignore, so Godot ignores it).
```

Re-run a generator with:
```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://scripts/tools/build_bar_collisions.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://scripts/tools/build_map_materials.gd
```
`build_map_materials.gd` overwrites manual edits to `resources/materials/map/*.tres`.

## How to add things

- **Interactable object:** add an `Interactable` (Area3D + CollisionShape3D), set
  `prompt_text`, and connect `interacted`, or extend it and override `_interact()`.
- **Holdable item:** new scene with a `HoldableItem` root (origin = the item's base).
- **New place to put items:** add a `PlacementSurface` with `PlacementSpot` children;
  set a spot's `initial_item` to spawn something there at start.
- **HUD message:** `get_tree().call_group("hud", "show_message", "Text")`.

## Third-party code and assets

| What | Used for | License |
|---|---|---|
| [opencity](https://github.com/webgl-games) (`git-resources/opencity`) by Charan Raj Kandula | Movement model in `scripts/player/player.gd` (gravity + acceleration toward a target velocity), adapted and rewritten for first person | MIT — see `licenses/opencity-MIT-LICENSE.txt` |
| Bar model "ProVis3D 034 - Restaurant" + its textures (`assets/map/`) | The level geometry and textures | Supplied by the project owner — **check the seller's license before distributing** the game. Contains a dining table credited "model by Nguyen Minh Khoa". |
| Godot Engine | Engine | MIT |

Not used (reference only, nothing copied): Godot-Cogito (MIT), godot-demo-projects
(MIT), godot-dialogue-quest-system / godot-inventory-system / godot-save-system
(MIT, art CC0), npc-talkkit (MIT), godot-survival-starter (MIT, art CC0),
awesome-godot (CC-BY 4.0, link list). **Godot-Simulator is GPL-3.0 — do not copy
code from it**, or the whole game would have to be released under the GPL.

## Known issues

- On exit, Godot 4.7.2 prints `7 RIDs of type "Texture" were leaked`. This is an
  engine bug in ReflectionProbe cleanup (it happens with a bare probe in an empty
  scene, on D3D12 and Vulkan). Harmless.
- The map is a ~36M-triangle render model. The decorative ceiling and hanging plants
  are hidden (`hide_heavy_decor` on BarLevel); ~14.5M triangles remain, mostly
  in the four dining sets. Decimating those is the main performance task left.
- Map materials are a rebuild (the FBX lost the original Corona materials): bottle
  labels are plain colours, and the doorways in the front/left walls lead to nothing.
