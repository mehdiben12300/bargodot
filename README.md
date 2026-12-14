# Café Bar — first-person waiter & barista simulator (Godot 4.7) · v1.0.0

You are both waiter and bartender: one person running the bar and the tables.
Open the project in **Godot 4.7** (Forward+, Jolt physics) and press **F5**: the main
menu opens (Continue / New career / Quick play / Settings / Quit).

## The career

- **Opening up.** Each day starts with the café **closed** and the clock stopped at
  08:00: make coffee, set out glasses, wipe tables. When you are ready, **register >
  Business > Open the café** (the register opens on that page while you are closed, and
  the top of the screen says CLOSED): the clock starts and guests come in.
- **Days.** The café opens at 08:00 and closes at 20:00 (one real minute = one hour,
  12 minutes a day; the clock is at the top of the screen). At closing time no new
  guests come in and nobody can order any more: guests still waiting to order go home,
  and tables that wanted another round ask for the bill instead. Serve the last tables;
  once the café is empty the shift ends by itself (or **register > Business > Close the
  day**): the takings are cashed up into the drawer, the day report (it scrolls; **Next day** and **Main menu**
  are always at the bottom) shows takings, tips, tables, rating, the **top 3 drinks**, the **guests' reviews**, goals and XP, the game
  **saves**, and the next day starts.
- **Goals.** Three goals every day (take €X, serve N drinks, a 4★ rating, break
  nothing, earn €X in tips...) plus your next career goal, always on screen.
- **Levels.** XP for every drink served, table paid, good rating, goal and chore.
- **Licences and upgrades** (register > Business), paid from the drawer:

  | Upgrade | Price | Level | Does |
  |---|---|---|---|
  | Card terminal | €250 | 1 | Guests can pay by card (otherwise they grumble and pay cash) |
  | Alcohol licence | €900 | 2 | Sell wine, sparkling wine and spirits |
  | More tables | €600 | 2 | More tables busy at once |
  | Premium beans | €400 | 3 | Coffee guests tip about 30 % more |
  | Cocktail course | €700 | 3 | Sell cocktails (needs the alcohol licence) |
  | Evening licence | €1200 | 5 | Open until 22:00 |

  You start as a café: coffee and soft drinks only. Locked drinks show in the POS and
  the recipe book with the licence they need.
- **Saving.** `user://save.json` (Windows: `%APPDATA%\Godot\app_userdata\Cafe Bar\`):
  money, stock (every bottle's fill level), the fridge, grinder and milk machine, the
  wallet, the bag, level, XP, licences, skills, the day. Saved at the end of each day and
  on *Save & main menu*. A save in the middle of a shift keeps **the whole café**: the
  time of day, today's stats and goals, the guests at their tables (who they are, what
  they ordered, what is served, the bill), the cups and glasses where they stand (full,
  empty, dirty, hot or cold), the trays, what is in your hands and the printed bills in
  your bag - *Continue* picks up exactly where you left off. (Machines mid-shot and
  bottles' exact places are not kept: bottles keep their fill level.) Quick play never saves.
- **Skills** (register > Business > *Your skills*), paid from the drawer, three levels
  each (€200 / €450 / €800): *Quick feet* (walk 8 % faster per level), *Barista training*
  (grinder, shots, steam wand, milk machine 18 % faster per level), *Fast hands* (fridge,
  hot water, glass washer 20 % faster per level).

## The register (POS)

- **Tables**: a floor plan of the room, every table coloured by what its guests are
  doing ("! tap in" when an order isn't entered yet); click one to see only it. Tap in
  orders, print bills.
- **Quick sale, Stock** (ordering; wine and spirits need the licence), **Report**
  (cash, takings, wallet, dropping takings, changing notes), **Business** (day, level,
  goals, upgrades, *Close the day*).
- **Fixing a wrong bill**: tapped in the wrong drink, or forgot one? The table's card
  says *Wrong bill* when the tab doesn't match what they had. **Fix the bill** opens the
  tab: void the wrong lines, add the missing drinks, save. A bill already printed is
  cancelled (from your bag, your hands or their table) - print the corrected one. If
  they had already seen a bill charging them for something they didn't have, fixing it
  wins most of their goodwill back.
- **Card payments**: when a guest says *"By card, please"*, E on the bill opens the
  portable terminal (it must be in your bag): key in the bill amount and OK; the guest
  adds a tip and taps the card: APPROVED, receipt. Typing too much is refused by the
  guest; too little costs the bar the difference.

## Guests

- **Kinds.** Every party has a kind, shown in the arrival message and on the guest
  (“Giulia (regular)”):

  | Kind | How often | What changes |
  |---|---|---|
  | Ordinary | ~50 % | — |
  | Regular | ~17 % | Named regulars; more patient, tip 25 % more, order *“the usual”* (the drink they had on an earlier visit this session) |
  | In a hurry | ~15 % | Patience cut almost in half, drink fast, never order another round, hate small talk |
  | Chatty | ~11 % | Talk a lot, sit longer, more rounds, love a chat |
  | Food critic | ~7 % | Stricter about bad drinks and wrong glasses, tip less; their review shows up and counts **double** in the day’s rating |

  All the numbers and lines are in `scripts/service/guest_types.gd`.
- **Small talk.** Seated guests chat among themselves now and then (speech bubbles),
  say hello when you first come near their table, and react to how you serve them
  (fast service, bad drinks, leaving happy or not).
- **Chatting.** E on a seated guest when there is nothing to take or serve: *Chat with …*.
  The first chat cheers most guests up a little; after a few they would rather be left
  alone (and a guest in a hurry doesn’t want to chat at all).
- **Camera.** Using the register or the recipe book on the counter turns you smoothly
  towards it and leans in before the screen opens, and eases back when you close it.

## Every day is different

The morning briefing (and the line under the goals) tells you what today brings
(`scripts/game/day_plan.gd`):

- **Weather**: sunny, cloudy, rainy, cold or hot. Cold and rainy days sell coffee,
  hot days sell soft drinks and cocktails; sunny days bring more guests; on rainy days
  fewer come but they stay longer (and you hear the rain).
- **Drink of the day**: about one guest in four orders it; each one served right gives
  +5 XP, a happier table and a bigger tip.
- **Rush hours**: *Morning rush* 08:15-09:45 (commuters: alone, often in a hurry),
  *Lunch rush* 12:30-14:00, *Aperitivo* 17:30-19:00 (with the alcohol licence). Guests
  arrive about 2.5x faster and one more table can be busy. The quiet hours in between
  are the time to wipe, wash and restock.
- **Special guests** (from day 2; one event a day, sometimes two from day 5), announced
  in the morning:
  - *Birthday party*: takes the biggest free table, full; orders more rounds, tips double.
  - *Health inspector* (from day 3): when they pay, they check the room: spills on the
    floor, unwiped free tables, dirty glasses left on free tables. Spotless = €60 bonus,
    +50 XP, reputation up; one or two problems = a warning; three or more = a fine
    (€40 + €15 a problem) and reputation down.
  - *Influencer*: strict and impatient; their rating counts three times and their post
    moves your reputation at once (5★ = +0.3, 1★ = -0.3; walking out = -0.4).
- **Reputation** (1-5★, starts at 3, saved): moves towards each day's average rating;
  walk-outs and failed inspections cost some. It sets how many guests come in
  (1★ = 40 % fewer, 5★ = 30 % more).
- **Streak**: tables in a row that pay 4★ or more. Each adds 2 % of the bill to the tips
  (up to 12 %), with XP at x3, x5, x8, x12, x20. A walk-out or an unhappy table ends it.
- **Popups** float over the table: the tip and stars when they pay, *Quick service!*,
  *Drink of the day!*, or what was wrong with a drink.
- **Ambience** (`scripts/audio/ambience.gd`): a real café crowd recording whose volume
  grows with the number of guests, faint street noise through the windows (loud for a
  moment when the door opens), rain on rainy days. Loops live in `assets/audio/ambience/`
  (`cafe_crowd.wav` 60 s, `street.wav` 40 s; a `rain.ogg/.wav` there replaces the
  synthesised rain). They were cut from freesound recordings (originals in
  `git-resources/ambience-originals/`) with a seamless crossfade.

## The guests' looks

Guests are people with faces, eyes, eyebrows and hair: Quaternius **Universal Base
Characters** (CC0, `assets/models/characters/people/`), on the same skeleton as the
animation library, so every walk / sit / talk clip works. `scripts/service/guest_look.gd`
puts a male or female body on the animated rig (matching the guest's name), with a random
hairstyle and hair colour (some men get a beard), skin tone, and an outfit: the free pack
has no clothes, so a shirt (short or long sleeves, plain, striped, checked or dotted),
trousers and shoes are painted over the body by `resources/shaders/guest_clothes.gdshader`
from masks baked into the body's vertex colours. Without the pack the old mannequins are
used. Preview renders: `scripts/tools/preview_guests.gd` (line-up) and
`scripts/tools/preview_in_bar.gd` (a party at a table), not headless.

## Chores

Hold **E** (with the bar cloth in your bag and empty hands):
- **Wipe tables**: guests leave crumbs and coffee rings; new guests only sit at a wiped
  table.
- **Mop spills**: broken glasses and bottles leave a puddle.

## Music

Three built-in jazz loops (made by `scripts/tools/build_music.gd`: swing, bossa nova,
ballad). The **radio** on the back cabinet (left end) skips to the next song. Add your
own: drop `.ogg` / `.mp3` files into `%APPDATA%\Godot\app_userdata\Cafe Bar\music\`
(or a `music` folder next to the exported .exe). Volume in Settings.

## Building the game (Windows)

1. Install the export templates once: in the Godot editor, **Editor > Manage Export
   Templates > Download and Install** (4.7.2).
2. **Project > Export... > Windows Desktop > Export Project**, or from the project folder:
   ```
   Godot_v4.7.2-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" build/windows/CafeBar.exe
   ```
   The preset (`export_presets.cfg`) makes one self-contained `CafeBar.exe` and leaves out
   the tests, tools and reference repos. **Check the licences of the purchased/downloaded
   models (bar map, Sketchfab props) before you publish it.**

## Controls

| Key | Action |
|---|---|
| W A S D / arrow keys | Move |
| Shift | Hurry (forward only; not with a loaded tray) |
| Mouse | Look |
| E | Interact: pick up / place, take a table's order (on the table or a guest), every part of the coffee station (group heads, grinder, knock box, hot water, steam wands), the fridge, the glass washer, the bin, the cash register, load / carry / serve from a tray, collect a payment |
| F | Pour: one measure from the bottle into the glass, or steamed milk from the pitcher into the cup (one in each hand) |
| Q | Put the item in your hand into the bag (only light things: pad, pen, bills) |
| Tab | Open/close the bag |
| B | Open/close the recipe book (also E on the book on the counter) |
| G | Tap: drop what's in your hand. Hold and release: throw it (harder the longer you hold) |
| F2 | Graphics quality: Ultra / High / Low |
| H | Toggle head bob / strafe lean |
| Esc | Close a window, or pause (resume, recipe book, settings, save & main menu, quit) |
| E (hold) | Chores: wipe a table, mop a spill |

All keys are Input Map actions (Project Settings → Input Map), not hard-coded.

## A shift at the café

You serve real guests: animated people (Quaternius characters) walk in through the
right-hand doorway in the front wall, find a clean table, sit down and raise a "!"
when they're ready. They order from the whole menu: coffees, wine (by the glass or
the bottle), spirits, cocktails (margarita, gin & tonic, sidecar, espresso martini,
white Russian...) and soft drinks. Every recipe, with its glass, measures and method,
is in the **recipe book** (B). Coffees only: `coffee_only` in `scripts/service/service.gd`.

**Bar drinks.** A bottle in one hand and the right glass in the other, **F** pours one
measure: the bottle tips over the glass and the drink runs into it with a splash.
Mixers (tonic, cola, milk) and still water come from the fridge. Wine bottles go to the
table sealed, carried by hand.

1. **Take the order.** Walk to the table and press E on the table or on a guest. Your
   **order pad and pen** must be in your bag and your hands must be free. The waiter
   takes the pad out, each guest says what they'd like (speech bubble) and you write it
   down (pad page bottom-right, pen sounds). You can look around but not walk away
   until it's written.
2. **Tap it into the register.** Cash register → *Tables* → *Tap in the order*, then
   tap each drink exactly as it is on your pad and *Send to table N*. A forgotten drink
   is lost money; a drink they didn't order upsets them when they read the bill.
3. **Make the coffee by hand** (aim at the part of the machine you want to use: it
   glows, with its name - *Group 1/2/3*, *Hot water*, *Steam wand* - and the tags 1, 2, 3
   on the front of the drip tray; a ring shows where a cup will go or which cup E takes):
   - *Group head*: E with empty hands **unlocks the portafilter** (metal latch sound).
   - **Knock box** (beside the grinder): knock out a used puck.
   - **Grinder**: hold the empty portafilter, E, choose a *single* or *double* dose.
     The portafilter sits in the grinder's fork while it grinds (motor and burr sound,
     grounds falling, the coffee mound grows); E again to take it. The grinder doses
     and levels the coffee itself: there is no separate tamping step.
   - *Group head*: E **locks it back in**; hold a clean cup (cup warmer on top of the
     machine) and E puts it **under the spouts**; E **starts the shot**: pump buzz,
     pre-infusion, then the espresso runs and rises in the cup (about 15 s). Single dose
     = espresso, double = double espresso. **Two cups under one head** (put a second cup
     under it: the first slides to the left spout) with a double dose = two espressos at
     once. Afterwards the puck is spent.
   - **Americano**: put the espresso cup under the **hot water tap** (middle of the
     machine).
   - **Milk machine** (back corner, next to the grinder): hold the cup with the espresso,
     E, and choose what it's for: *cappuccino* (125 ml foam) or *caffe latte* (250 ml
     hot milk). It steams and pours by itself (about 5 s), then E takes the drink. Fill
     its tank from the milk stock with E and empty hands (the display shows the litres).
     The steam wands still work if you add a milk pitcher (`pitcher_spots` in
     `coffee_service_setup.gd`).
   - **Water**: guests expect a glass of water with each coffee. Hold a clean glass
     (tumblers on the counter), fridge → *Still water*. Filling at the fridge takes a
     few seconds (water 2 s, a mixer 2.5 s, milk for the pitcher 2-3 s): a progress bar
     shows under the crosshair and your hands are busy meanwhile.
4. **Serve.** Put the cups and glasses on a **tray** (on the counter by the register,
   and at the machine end of the counter): hold a drink and E on the tray. How many fit
   depends on their size: **5 coffee cups**, **8 tumblers**, 6 wine or cocktail glasses,
   or a mix; they spread out on the tray by themselves. Pick the tray up (it rests on
   your flat left hand; you can't hurry with a loaded tray), walk to the table and press
   **E once**: every drink on the tray that the table ordered goes down in front of the
   guest who ordered it, with their glasses of water. Looking at one guest and pressing
   E serves just theirs. **One or two drinks can go by hand** too: hold the drink and E
   on the table or the guest. At a table **without guests**, E with the tray puts the
   tray itself down (handy while clearing up).
   **Water for a whole table:** carry a tray of empty glasses to the fridge and E fills
   them all at once; or fill a **carafe** at the fridge (5 glasses) and press **F** with
   the carafe in one hand and the tray in the other.
   **Coffee gets cold**: a coffee is *hot* for 2 minutes, *warm* for 1½ more, then
   *cold* (the name says which) - guests don't like a cold coffee. Cups standing on the
   **cup warmer** on top of the machine stay hot.
   A table that has everything it ordered drops off the order board (top left) while
   they drink.
5. **They drink**, chatting at the table. Clear empty cups and glasses back onto the
   tray (look at them with the tray in hand, E) and take them to the glass washer:
   with the tray in hand, **one E loads every dirty glass and cup on it**, E again starts
   the wash, and when it is done one E puts the clean ones back on the tray.
   Sometimes a table orders another round (back to 1).
6. **The bill.** *"Could we have the bill, please?"* → register, *Print bill* (printer
   sound; the bill goes in your bag). Tab, click it, put it on their table.
7. **Cash and change.** When they're ready ("€"), E on the bill or a guest. They hand
   you notes (into your **wallet**) and tell you what to keep, e.g. *"Here's €10. Make
   it €8, please."* = €2 change, €1.70 tip on a €6.30 bill. Count the change out of
   the wallet (click notes and coins, click them in your hand to put them back) and hand
   it over. Short change: they ask for the rest. Too much: it comes out of your wallet.
8. They get up and leave through the door. Clear the table: new guests only sit at
   clean tables.

**Putting things down.** Items go exactly where you aim on any counter, shelf or
table (the ring shows the spot and the item's size). If that point is taken, the item
goes to the nearest free place beside what's there; "No space there" means the surface
is full around that point. Cups and glasses stay level in your hand when you look down,
and the tray is carried level at chest height on the flat left hand.

**Physics.** G drops or throws what you hold: it becomes a real rigid body (Jolt)
that tumbles, bounces and comes to rest, and can be picked up again. Glass, cups and
bottles that land hard (a drop from hand height onto the floor) **shatter**: physics
shards scatter, the drink splashes and leaves a puddle that dries after a few minutes,
and the stock is gone. Set down gently from low, they survive (a glass off the floor
counts as dirty). Drinks slosh in the glass when you start and stop walking.

**Graphics.** SDFGI global illumination (light bouncing off the wood and marble),
volumetric fog with light cones under the lamps, soft shadows from every lamp over the
bar and tables, AgX tonemapping, screen-space reflections, SSAO/SSIL, MSAA 2x + SMAA,
16x anisotropic filtering, LED-strip area lights (Godot 4.7 `AreaLight3D`) over the glass
stock, the coffee station and the counter, a reflection probe for the glass, steel and
marble, dust floating in the light. Drinks show crema on espresso and microfoam on milk
coffees, and steam while they're hot. About 80 FPS at 1600x900 on an RTX 4050 laptop
on Ultra; **F2** switches to High (no GI) or Low for weaker PCs
(`scripts/level/bar_lighting.gd`, `resources/bar_environment.tres`).

**The waiter's kit.**
- **Bag** (Tab): only small, light things: the order pad, the pen, printed bills.
  Cups, glasses, bottles, trays, portafilters and pitchers are carried in the hands.
- **Wallet** (always on you, top right): starts with a €70.60 float in notes and coins.
  The bills' cash and your tips go in. Register → *Report*: *Drop takings into the
  drawer* (keeps the float and your tips), or *change a note* into smaller notes and
  coins from the drawer when you run out of change.

**Tips and rating.** Every table starts happy. A quick first drink, the right cup, a
proper shot, steamed milk, water with the coffee and a quick bill raise it; waiting to
order, slow drinks, watery shots, cold milk, no water, wrong drinks, being charged for
something they didn't order and a slow bill lower it. Happier tables round up more
generously. Tables left 7 minutes without a drink walk out without paying.

**Sounds.** Footsteps (yours, in step with the head bob, and the guests'), cups on
saucers, the tray, paper, metal latches, the door chime, coins and notes, POS beeps,
the receipt printer and the till are Kenney CC0 sounds (from Cogito in
`git-resources`) or synthesised by `scripts/tools/build_sounds.gd`: grinder motor and
burrs, vibratory pump and 3-way valve, steam wand, hot water, pouring, tamping and the
pen on the pad.

Start: €1000 in the drawer, a clean portafilter in each group head, 8 cups on the cup
warmer, the milk machine with 2 L, 2 trays, water glasses, 3 bags of beans + a part-full grinder,
6 L of milk. Tune the guests in `scripts/service/service.gd` (arrival interval, busy
tables, `time_scale`, `coffee_only`, `water_with_coffee`) and the machine's timings in
`scripts/stations/espresso_machine.gd` / `grinder.gd`.

## Folder structure

```
assets/map/bar_map.glb     The bar map: room + bar station only (~0.78M tris), built by
                           scripts/tools/build_optimized_map.gd.
assets/map/Textures/Maps/  Map textures (7 are used, by resources/materials/map/*.tres).
assets/models/new/         Drop zone for freshly added models (moved out once placed).
assets/models/coffee/      Espresso machine, grinder, coffee bag (+ items/ generated meshes).
assets/models/bottles/     20 liquor bottles (+ items/).
assets/models/glassware/   Glass pack (+ items/). Its glass uses resources/materials/items/glass.tres.
assets/models/furniture/   Long high table, tables, chairs (+ items/).
assets/models/props/       Cash register.
assets/models/characters/hands/  First-person hands (glTF, rigged).
assets/models/characters/guest/  Guest mannequin with animations (Quaternius UAL, CC0).
assets/models/characters/people/ Guest bodies + hairstyles (Quaternius Universal Base Characters, CC0).
assets/audio/ambience/     Café crowd and street loops.
assets/audio/sfx/          kenney/ (CC0 sounds) and synth/ (generated by build_sounds.gd).
assets/models/unused/      bar_venue.glb (a whole second bar; has .gdignore).
scenes/
  main/Main.tscn           Main scene: level + player.
  level/bar_level.tscn     Map, collisions, furnishing, lights, environment.
  level/furnishing.tscn    Everything placed in the bar (generated, see tools).
  level/bar_collisions.tscn  Generated box collisions of the room and the bar.
  player/player.tscn       Player: camera, interaction ray, hands, bag, HUD, bag + POS windows.
  items/<kind>/            Holdable items: glassware, bottles, coffee (+ cup), service (bill). Generated.
  props/                   cash_register.tscn, furniture/ chairs + tables (generated).
scripts/
  player/                  player.gd, hands.gd (2 hand slots + bag), waiter_hand.gd (visible hand).
  interaction/             interactable.gd, interactor.gd (camera ray), message_interactable.gd.
  items/                   holdable_item.gd (pick up / carry / place / bag).
  inventory/               item_data.gd, inventory.gd, inventory_slot.gd (the bag's data).
  economy/                 economy.gd (autoload "Economy": cash, tips, stock, recipes, sales, orders),
                           stock_item.gd, menu_item.gd.
  placement/               placement_surface.gd, placement_spot.gd.
  props/                   cash_register.gd.
  stations/                grinder, espresso_machine, fridge, glass_washer, bottle_bin (+ station.gd base).
  service/                 service.gd (autoload "Service": guests, orders, bills, cash payment),
                           guest.gd + guest_body.gd (animated guests), guest_nav.gd (navmesh,
                           door, chairs), guest_table.gd (numbered table), tray.gd, bill.gd.
  level/                   bar_level.gd (applies rebuilt materials), coffee_service_setup.gd
                           (adds portafilters, prep station, pitchers, trays, guest nav, pad + pen).
  tools/                   Generators, see below.
resources/
  items/                   ItemData per holdable item (+ icons/ bag icons).
  stock/, menu/            Stock items and menu drinks.
  materials/               Map materials (rebuilt), item glass, outline, placement preview.
  shaders/, bar_environment.tres
ui/                        hud (order board, wallet, notifications), ui_style.gd, choice_menu.gd,
                           order_pad_ui.gd, inventory/ (bag window), register/ (POS screen),
                           payment/ (cash and change window).
licenses/                  Third-party license texts.
git-resources/             Reference repos (has .gdignore, so Godot ignores it).
```

## Generators (`scripts/tools/`)

Run from the project folder with `Godot_v4.7.2-stable_win64_console.exe`:

| Tool | Command | Does |
|---|---|---|
| build_optimized_map.gd | `--headless --path . -s res://scripts/tools/build_optimized_map.gd` | Rebuilds `bar_map.glb` (keeps room + bar station). Uses the original FBX if present, else the GLB itself. |
| build_bar_collisions.gd | `--headless --path . -s res://scripts/tools/build_bar_collisions.gd` | Room/bar collisions from the map. |
| build_map_materials.gd | `--headless --path . -s res://scripts/tools/build_map_materials.gd` | Map materials (overwrites edits to `resources/materials/map/`). |
| build_items.gd | `--path . -s res://scripts/tools/build_items.gd` (no `--headless`: it renders icons) | Splits the downloaded models into items/props, ItemData and bag icons. New icons need an `--import` and a second run. |
| build_shop_data.gd | `--headless --path . -s res://scripts/tools/build_shop_data.gd` | Creates missing stock/menu files; on existing ones only updates serving volume/colour, glasses, drinking time (prices and recipes are kept). |
| build_furnishing.gd | `--headless --path . -s res://scripts/tools/build_furnishing.gd` | Places everything (furniture, numbered tables, coffee station, fridge/washer/bin, register, stock) and writes `furnishing.tscn` + `cash_register.tscn` (overwrites them). |
| build_sounds.gd | `--headless --path . -s res://scripts/tools/build_sounds.gd` | Synthesises the coffee-bar sounds into `assets/audio/sfx/synth/` (grinder, pump, steam, tamp, pen, POS, printer, till, door chime...). |
| build_coffee_props.gd | `--headless --path . -s res://scripts/tools/build_coffee_props.gd` | Removes the portafilters baked into the espresso machine mesh (`sanremo_body_no_portafilters.res`) and draws the pad/pen bag icons. |

Adding a model: drop it in `assets/models/new/`, move it to its folder, add it to
`PACKS` in `build_items.gd`, then place it in `build_furnishing.gd`.

## Tests

Exit code 0 = pass.

- `tests/test_coffee.gd` aims the camera like the player at each part of the coffee
  station and presses E: unlock the portafilter, grind, lock, cup, shot, take it.
- `tests/test_fixes.gd`: fridge filling time, serving a particular guest from the tray,
  the tray on an empty table, a card tip landing in the wallet.
- `tests/test_save.gd`: save mid-shift, back to the menu, Continue: the time, the guests
  and their order, drinks on the table, a dirty glass, a carafe in the hand, a bill in the bag.
- `tests/test_requests.gd`: tray capacity by size, filling a tray of glasses (fridge and
  carafe), serving a whole tray with one E, serving by hand, coffee temperature, the
  order board, no orders after closing, latte in a cup, no POS code, skills, the day
  report's top drinks and reviews, and a mid-day save keeping the time.
- `tests/test_service_flow.gd` plays a whole table: order with the pad, tap it into the
  POS, espresso and cappuccino by hand (knock box, steamed milk, F to pour), two glasses
  of water, everything on a tray, serve from the tray, clear the table, bill from the
  bag, cash and change from the wallet, takings dropped into the drawer; and checks a
  cup can't go in the bag.
- `tests/test_physics.gd`: the full menu and recipe book, a dropped glass shattering
  into shards, a cup set down from low surviving and picked up off the floor, a throw.
- `tests/test_day_plan.gd`: the day plan (weather, drink of the day, rushes, events), reputation and arrivals, the streak and its tips, the inspector, influencer and birthday party, popups, the report.
- `tests/test_guests.gd`: guest kinds (patience, strictness, the critic's double rating,
  a regular's usual), chatting and greetings, the camera leaning in to the register.
- `tests/test_career.gd`: licences gating the menu, buying upgrades, levelling up, the POS
  staff PIN, a card payment on the terminal, wiping a table, closing the day and a
  save / load round trip (uses its own save file).

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_coffee.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_service_flow.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_physics.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_career.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_guests.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_requests.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_save.gd
Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_day_plan.gd
```

## How to add things

- **Interactable object:** add an `Interactable` (Area3D + CollisionShape3D), set
  `prompt_text`, and connect `interacted`, or extend it and override `_interact()`.
- **Holdable item:** a scene with a `HoldableItem` root (origin = the item's base)
  and an `ItemData` in `data` so it can go in the bag.
- **Take a drink off the menu:** untick *On menu* on its `resources/menu/*.tres`
  (the cocktails are off for now).
- **Stock item / drink:** a `StockItem` .tres in `resources/stock/` (give it an
  `ItemData` with the same `stock_id` for a physical unit) / a `MenuItem` .tres in
  `resources/menu/`. The register picks them up automatically.
- **New place to put items:** a `PlacementSurface` with `PlacementSpot` children;
  set a spot's `initial_item` to spawn something there at start.
- **HUD message:** `get_tree().call_group("hud", "show_message", "Text")`.

## Third-party code and assets

| What | Used for | License |
|---|---|---|
| [opencity](https://github.com/webgl-games) (`git-resources/opencity`) by Charan Raj Kandula | Movement model in `scripts/player/player.gd`, adapted for first person | MIT — `licenses/opencity-MIT-LICENSE.txt` |
| godot-inventory-system by CodingQuests (`git-resources/godot-inventory-system`) | Bag data and window: `scripts/inventory/*`, `ui/inventory/*` are adapted from its Item / Inventory / InventorySlot / InventoryUI / InventoryUISlot | MIT — `licenses/godot-inventory-system-MIT-LICENSE.txt` |
| Godot demo projects, OpenXR hand tracking demo (`git-resources/godot-demo-projects/xr/openxr_hand_tracking_demo/assets/gltf`) | First-person hand meshes + texture (`assets/models/characters/hands/`) | MIT — `licenses/godot-demo-projects-MIT-LICENSE.txt` |
| Bar model "ProVis3D 034 - Restaurant" + textures (`assets/map/`) | Level geometry and textures | Supplied by the project owner — **check the seller's license before distributing** the game. |
| Downloaded models in `assets/models/` (espresso machine, grinder, bottles, glass pack, coffee bag, register, tables, chairs) | Props and items | Supplied by the project owner (Sketchfab) — **check each model's license before distributing**. Bottle brands are renamed to generic names in the game, but the labels on the meshes are real brands. |
| Quaternius Universal Animation Library, from opencity (`git-resources/opencity/assets/characters/UAL1_Standard.glb`) | Guests: mannequin + walk, sit, talk animations (`assets/models/characters/guest/`) | CC0 — `licenses/LICENSE-Quaternius-UAL.txt` |
| Quaternius Universal Base Characters (free Standard version) | Guests' bodies, faces, eyes, hair (`assets/models/characters/people/`) | CC0 — `licenses/LICENSE-Quaternius-Universal-Base-Characters.txt` |
| freesound.org: "Brussels street ambience" by qubodup (no. 193792), "National Library Adelaide cafe downstairs crowd" by sparxx001 (no. 684381) | Street and café crowd loops (`assets/audio/ambience/`) | See `licenses/ambience-sounds.txt` — **check each sound's licence on freesound before publishing** |
| Kenney sound packs, from Godot-Cogito (`git-resources/Godot-Cogito/addons/cogito/Assets/Audio/Kenney`) | Footsteps, cups, tray, paper, coins, latches, door (`assets/audio/sfx/kenney/`) | CC0 — `licenses/kenney-audio-CC0.txt` |
| Kenney Interface Sounds (from `new asset/kenney_interface-sounds.zip`) | Menu clicks, hover ticks, HUD alert chimes (`assets/audio/sfx/ui/`) | CC0 — `licenses/kenney-interface-sounds-CC0.txt` |
| Godot Engine | Engine | MIT |

Not used (reference only, nothing copied): Godot-Cogito code (only its Kenney CC0 sounds are used), KayKit packs, beehave, limboai, godot-dialogue-quest-system,
godot-save-system (MIT), npc-talkkit (MIT), godot-survival-starter (MIT, art CC0),
awesome-godot (CC-BY 4.0). **Godot-Simulator is GPL-3.0 — do not copy code from it**,
or the whole game would have to be released under the GPL.

## Known issues

- On exit, Godot 4.7.2 prints `7 RIDs of type "Texture" were leaked` (engine bug in
  ReflectionProbe cleanup). Harmless.
- Map materials are a rebuild (the FBX lost the original Corona materials), and the
  doorways in the front/left walls lead to nothing.
- First-person hands can poke into walls/counters when you stand right against them.
- Stock, cash and tips are not saved between sessions yet (the cloned godot-save-system
  would fit for that).
- Guests are plain mannequins (one colour per guest); liquids are drawn as a simple level
  inside each glass.
- The furnishing generator doesn't know about the coffee/service kit: it is added at
  runtime by `scripts/level/coffee_service_setup.gd` (positions are exported there).
