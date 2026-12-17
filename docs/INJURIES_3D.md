# Injuries in 3D and the cutting rules (stage 2)

Stage 2 of Dominika's spec "Docelowy model postaci w Game3D" (section 5 and
its acceptance trials). Stage 1 (the models and their levels of detail) is in
`docs/MODEL_LOD.md`, stage 3 (the 1024x512 textures) in `docs/TEXTURES.md`,
stage 4 (profiling 1500 against 1500, tuning the cutting budget) in
`docs/PROFILING.md`.

The rule of thumb is the same as everywhere else in the game: **the dice
decide, the 3D only shows it.** The combat rules write what happened into
the soldier's *injury record*; every level of detail reads the same record and
shows it its own way.

## The injury record (`combat/injury_record.gd`)

Every soldier has one (`soldier.injuries`). The resolver fills it after every
blow and gear event, in the duel, the battle and the text simulator alike:

| What | Kept as | Shown close up (LOD0) |
|---|---|---|
| A wound that takes nothing off (graze, cut, gash, stab, bruise) | a mark: body area, how far along it (0..1), how far round it (degrees, 0 = front), kind, size | a small picture laid on that part's solid |
| A blow a metal plate turned aside, a dent, a hole, torn mail or cloth | the same kind of mark, on the armour solid | the picture on the plate or helmet |
| A finger, an eye, an ear, the nose or the jaw lost | the anatomy id | its solid is gone, a ready-made stump (or an empty eye socket) where it was |
| A limb cut off | the plane of the cut (angle, place along the limb, turn round it) or "at the joint" | cut through its solid there, or taken off at the joint with a stump on both ends |
| Gear dropped, broken, fallen off, torn | the gear id and what happened | the weapon, shield or armour piece is not there |

Where a mark sits is worked out from the blow's tick and the two soldiers' ids,
**not from the dice**, so writing the record changes no fight: the 1000 v 1000
test battle ends exactly as before (same census, same 371 limbs), and the same
seed always gives the same record. At most 16 marks are kept per soldier (the
oldest go first). Every `CombatEvent` now has an `id`, so the record knows
which blow did what.

## The four trials of the spec

All four are checked by `tests/injury_tests.gd` and shown in
`screenshots/injuries/injury_trials.png`:

1. **A deep wound without separation.** The thigh gets a gash mark on its own
   solid (it moves with the leg). The leg works worse (`BodyFunctions`), so he
   spares it: the knee stays bent, the hips drop a little, he leans over the
   good leg. An arm that can't move hangs down.
2. **A finger lost at its joint.** The finger's solid drops off and the hand
   shows a ready-made stump where it hung. His grip gets weaker (rules).
3. **A forearm cut through inside its solid.** The plane from the record cuts
   the forearm and the vambrace on it (two solids). The near half stays tied to
   the upper arm; the far half falls with physics and takes the hand, the
   gauntlet and the sword along. The cut face lies exactly on the recorded plane.
4. **A shield board breaks.** The board is cut in two where the rules say; the
   halves fall, the hand that held it stays whole.

## The cutting rules (`fighter/cut_queue.gd`)

A cut is made live, through the solid, only if **all** of these hold:

1. the event describes a separation, names the part, and the record holds its plane;
2. the model is close up (LOD0) and the part's larger side is at least
   **12 pixels** tall on a 720-pixel screen;
3. the plane goes through the closed solid, every solid has at most
   **64 triangles**, at most **2 solids** per event (the part and the armour on
   it), and neither side is a sliver (thinner than 6% of the solid);
4. there is room this frame: at most **2 solids rebuilt per frame**, and about
   **2 ms** of the queue's work (since stage 4 that counts everything the queue
   does: planning, live cuts and the ready-made variants; at least one job a
   frame). A cut that finds no room within **2 frames** uses the variant, as soon
   as there is room. Stage 4's profiler can tune both limits for a PC.

Otherwise the **ready-made variant** is used: a limb comes off whole at its
joint (stumps on both ends), a broken weapon or shield just falls, an axe or
mace head tears off its haft (a link lets go). The record then says "at the
joint", so a model made later shows the same thing. Every event is acted out
**once**: the record remembers it (`shown`), so zooming in again never drops a
second arm or a second sword.

Numbers from the tests: one forearm and its vambrace take about 1.5-2.5 ms to
cut; in a 300 v 300 battle the worst frame of cutting was 1.4 ms.

## Debris (`slicing/slice_world.gd`)

In a battle, cut-off pieces follow Dominika's debris rules:

- at most **32 debris bodies** move with physics at once; past that the oldest
  goes to shared drawing where it lies;
- each body has at most **3 collision shapes** (for its 3 biggest pieces; the
  small ones, like fingers, are only drawn);
- a body that has come to rest goes to **shared drawing**: its pieces (and their
  wound marks) are copied into a few big meshes that hold everyone's debris
  (`slicing/baked.gdshader`, each fighter's colours sit in a small colour
  texture). 40 cut forearms end up as one mesh, one draw call.

Blade mode and the duel keep the old behaviour (every piece can be cut again).

## Zooming out and back in (LOD0 -> LOD3 -> LOD0)

A close-up model is thrown away when the camera leaves and built again when it
comes back. The new one calls `FighterModel.apply_record()`: the cut limb ends
at the **same plane** (the same cross-section, checked corner by corner
against the live cut), the lost finger and the dropped shield stay gone, the
marks come back where they were, and the limp is the same. Nothing falls: no
second debris. Blows still on their way (the simulation runs a step ahead of
the picture) are left out and acted out live when they land.

Further away the crowd shows the record its own way: lost parts are hidden at
every level (as before), and at **LOD1 a wounded part is drawn with blood**
(`army/crowd.gdshader`, `CrowdRenderer.add_wound`).

## Where things are

| Want to change | Where |
|---|---|
| Mark sizes, which mark each armour shows when damaged, how many marks are kept | `MARK_SIZE`, `ARMOUR_MARK`, `MAX_MARKS` in `combat/injury_record.gd` |
| Which mark a blow leaves | `wound_kind()` in `combat/injury_record.gd` |
| The mark pictures (16x16 pixels each) | `tools/make_wounds.py`; since stage 3 `tools/make_textures.py` puts them on `art/textures/wounds.png` (with the cut faces) and writes `data/wound_layout.gd` |
| The cutting rules (12 px, 64 triangles, 2 solids, 2 per frame, 2 ms, 2 frames, slivers) | constants at the top of `fighter/cut_queue.gd` |
| How a hurt arm hangs and a hurt leg limps, and when | `HANG`, `LIMP` and `set_hurt()` in `fighter/fighter_model.gd` |
| Stump sizes for fingers, eyes, ears... | `STUMP_SIZE` in `fighter/fighter_model.gd` |
| Debris limits | `max_active`, `max_shapes`, `bake_asleep` (set in `scenes/battle.gd`), `BATCH_TRIS` in `slicing/slice_world.gd` |
| How much blood a wounded crowd figure shows | the end of `army/crowd.gdshader` |

## Checks and pictures

```
godot --headless --path . --script res://tests/injury_tests.gd
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
    --resolution 1280x720 --script res://tests/shot_injuries.gd -- <folder>
```

`injury_tests` (80 checks): the record (no dice, same spot every time, planes,
gear), the four trials, every cutting rule and its variant, the frame limits
(5 forearms at once: 3 cut live one per frame, 2 come off at the elbow), the
rebuild after zooming out, the debris limits and shared drawing, the crowd's
wound bits, and that a real fight writes the same record every time.

## Limits (honest list)

- Marks are flat squares laid on one face of a solid. A mark near an edge can
  hang over it a little (its edges are see-through, so this rarely shows), and
  a mark never wraps round a corner.
- The record writes a mark for every hit, also off-screen. In the 1000 v 1000
  test this costs about 0.3-1 ms per simulation step (about 2-7%).
- At LOD1 the whole wounded part gets blood spots, not just the spot that was hit.
- LOD2 and LOD3 crowd figures show lost parts but no wounds.
- The duel shows the limp and hanging arm from the state after each tick.
