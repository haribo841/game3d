# Textures 1024 x 512 (stage 3)

Stage 3 of Dominika's spec "Docelowy model postaci w Game3D" (section 3,
"Tekstury"). Stage 1 (the models and their levels of detail) is in
`docs/MODEL_LOD.md`, stage 2 (injuries and the cutting rules) in
`docs/INJURIES_3D.md`, stage 4 (profiling 1500 against 1500) in
`docs/PROFILING.md`.

Every soldier, his gear and the props are still painted from **one shared
sheet** (an "atlas"), so the whole army is still drawn in a few draw calls. What
changed is how much the sheet holds and what it knows about each pixel.

## The three textures

| File | Size | What it holds |
|---|---|---|
| `art/textures/fighter_albedo.png` | 1024 x 512, RGBA8 | the colours of every field (face, chest, arm, helmet, blade, shield...) |
| `art/textures/fighter_mask.png` | 1024 x 512, RGBA8 | for every pixel: **R** the colour group (none, skin, hair, cloth, cloth2, leather, metal, wood; value = index x 32), **G** roughness (0 shiny .. 255 matt), **B** metallic (0 .. 255), **A** tint strength (0 = keep the colour as painted, 255 = fully take the soldier's colour) |
| `art/textures/wounds.png` | 256 x 256, RGBA8 | the small atlas: the cut-through faces (cross-sections) and the 16 wound and damage marks of stage 2 |

Before stage 3 the sheet was 512 x 256 with only the colour group in the mask,
and the cut faces sat on the big sheet.

**Video memory** (measured by `AtlasTextures.memory_bytes()` and checked in
`tests/texture_tests.gd`): 2 MiB + 2 MiB + 0.25 MiB = **4.25 MiB**, and
**5.67 MiB** with all the smaller copies (mip levels), exactly the numbers in
the spec.

## The fields

All sizes are the spec's. Each field has a **4-pixel margin that repeats its
own edge pixels**, and every field with its margin starts and ends on a
multiple of 8 pixels. 129 fields fill 97% of the sheet since the clothes
(15 December 2026) and the hanging cloth (16 December, `docs/CLOTHING.md`)
were added: the sheet is packed tighter now (`pack_tight`: each field in the
highest free place on an 8-pixel grid, trying a few orders, `PACK_ORDERS`,
until one fits), and the old fields kept every pixel (they only moved). The
sheet is nearly full: the next batches need smaller copies of rarely seen
fields or a second sheet.

| What | Field | Notes |
|---|---|---|
| Face | 64 x 64 front | 13 faces: plain, beard, and with leather cap, coif, helm, hood or turban (with and without beard), great helm |
| Profile (side of the head) | 32 x 64 | 7, one per head style; the left side is the right one mirrored |
| Back and top of the head, helmets | 64 x 64 | 7 + 7; helmets, hoods and turbans are painted on the head fields of their style |
| Eyes, ears | 16 x 16, one shared field each | worn by every eye and ear solid (the eye now stands a little out of the face so it shows) |
| Chest, back, sides | 64 x 64 per garment | tunic, gambeson, leather jerkin, mail; shirt, coat (back = sides), vest front (back and sides are the jerkin's), bare chest (back: plain skin) |
| Belly and seat | 64 x 48, front **and** back | new: the back has no belt buckle |
| Upper arm, forearm, thigh, shin | 32 x 64 per type | shared by left and right; an uneven wound on one side is a mark (stage 2) |
| Hand, foot | 32 x 32 per type | with their own soles: `boot_sole`, and new `sole_bare` for bare feet |
| Breastplate | 128 x 128 front, 64 x 128 back | ridge, rivets, a rolled rim at the neck, lames at the waist |
| Blade | 32 x 96 | fuller, bright sharpened edges, grinding marks |
| Weapon head | 64 x 32 | the axe head (from the concept art) |
| Shield side | 64 x 64 | round shield, kite shield, the back of both |
| Cut faces (small atlas) | 64 x 64 body (limb, torso, head), 32 x 32 metal, wood, leather, cloth, straw | leather and cloth are new; leather armour pieces now show leather when cut |
| Marks (small atlas) | 32 x 32 each | the stage 2 drawings, unchanged |

The exact places are in `data/atlas_layout.gd` and `data/wound_layout.gd`;
both are written by the generator, never by hand.

## Smaller copies further away (mip levels)

The GPU keeps each texture at 1024 x 512, 512 x 256, 256 x 128, 128 x 64 and
smaller, and reads the copy that fits how big the soldier is on screen. The
same texture coordinates work on every copy, so all four levels of detail use
the same UVs:

| Level of detail | Smallest copy it may read... | ...and the biggest |
|---|---|---|
| LOD0 | 1024 x 512 | 128 x 64 |
| LOD1 | 512 x 256 | 128 x 64 |
| LOD2 | 256 x 128 | 128 x 64 |
| LOD3 | 128 x 64 | 128 x 64 |

Inside those limits the GPU picks by size on screen (a face seen from the side
reads a smaller copy than one seen from the front). Nothing reads a copy
smaller than 128 x 64: there one pixel would cover 16 x 16 pixels of the full
sheet, more than the margins, and fields would start to mix.

How the copies are made:

- **Colours** (and the small atlas): each pixel of a smaller copy is the
  average of the 2 x 2 pixels above it (Godot makes these when it imports
  the PNG).
- **The mask** brings its own copies (`art/textures/fighter_mask_mips.png`,
  stacked from the top, made by the generator): the colour group is the group
  **most** of the covered pixels have, never an average, because the average
  of skin (32) and metal (192) would be a third, wrong group. Roughness,
  metallic and tint strength are averaged. `AtlasTextures.mask()` puts the
  levels together when the game starts.

So where skin meets metal (a helm over a face), the far copies still colour
skin as skin and metal as metal: the test checks it on the helm's face field
at 512 x 256, 256 x 128 and 128 x 64, and checks that at 128 x 64 no field
shows a group that is not its own.

## How the shaders use it

`fighter/atlas.gdshaderinc` is included by the three shaders that draw
soldiers: close-up fighters (`fighter/fighter.gdshader`), the crowd
(`army/crowd.gdshader`) and resting debris (`slicing/baked.gdshader`).

- colour x the soldier's tint for the pixel's group, mixed by the tint
  strength (so eye whites, the great helm's slit and the cut flesh keep their
  own colour);
- roughness and metallic from the mask (metal now catches the light);
  `metal_amount` (0.3) says how much of the metallic channel is used, because
  the battlefield has plain ambient light and full metal would look dark;
- texture coordinates from -2 to -1 point at the small atlas: that is how a
  cut face finds its cross-section (`ShapeKit.tile_uv` gives cut tiles those
  coordinates). On the small atlas a cut face's alpha is its colour group
  (255 - index x 8), so the skin rim of a cut limb takes the soldier's skin
  colour and a cut breastplate its metal's colour;
- `show_mips` colours each level (grey 0, green 1, yellow 2, red 3), for test
  pictures.

## Files

| File | What |
|---|---|
| `tools/make_textures.py` | draws every field at the new size, packs them with margins, writes the colour sheet, the mask and its copies, the small atlas and both layout files. Run it again only if you change the drawings: `python tools/make_textures.py`. The arena and battlefield textures it also makes come out exactly as before. |
| `tools/make_wounds.py` | the 16 mark drawings (running it runs make_textures.py) |
| `fighter/atlas_textures.gd` | `AtlasTextures`: loads the three textures once, builds the mask with its own copies, puts them on a material (`apply`) and counts the memory |
| `fighter/atlas.gdshaderinc` | reading the sheets in the shaders (above) |
| `data/atlas_layout.gd`, `data/wound_layout.gd` | where each field is (generated) |
| `tests/texture_tests.gd` | 56 checks: sizes, formats, the spec's field sizes, margins and alignment, the mask's copies (group = most pixels, the rest averaged), the colour copies (averages), skin and metal far away, the small atlas, every tile name the models use, cut-face coordinates, memory |
| `tests/shot_textures.gd` | the pictures below |

## Pictures

In `screenshots/textures/`:

- `compare_closeup.png`, `compare_faces.png`, `compare_knight.png`: before
  (512 x 256) above, after (1024 x 512) below.
- `tex_closeup.png`: spearman, swordsman and knight close up.
- `tex_faces.png`: no helmet, leather cap, coif, helm, great helm.
- `tex_mips_plain.png` and `tex_mips.png`: the knight at LOD0-LOD3, each as
  far away as the LOD rules put him (556, 119, 45 and 20 pixels tall on a
  720p screen), then the same with the levels coloured.
- `tex_cuts.png`: the eight cut faces of the small atlas.
- `tex_battle.png`: a battle from the usual camera.
- `atlas_albedo.png`, `atlas_mask_groups.png`, `atlas_mips.png`,
  `small_atlas.png`: the sheets themselves (the mask with a colour per group;
  the four copies side by side).

## Limits and notes

- The marks are still drawn at 16 x 16 and stored at 32 x 32; the spec does
  not ask for more.
- Weapons other than swords and axes (mace, hammer, spear) still use the plain
  and dark metal fields; there is room on the sheet for their own head fields.
- The live battle's result can differ a little from run to run (and between
  versions) because a simulation step is spread over frames by how much time
  each frame has left; the 1000 v 1000 test battle without pictures ends
  exactly as before (same census, same 371 limbs).
