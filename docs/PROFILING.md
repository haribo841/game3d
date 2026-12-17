# Profiling the 1500 v 1500 battle (stage 4)

Stage 4 of Dominika's spec "Docelowy model postaci w Game3D". Stage 1 (the
models and their levels of detail) is in `docs/MODEL_LOD.md`, stage 2
(injuries and the cutting rules) in `docs/INJURIES_3D.md`, stage 3 (textures
1024 x 512) in `docs/TEXTURES.md`.

What the spec asks:

> Bitwa 1500 na 1500 sprawdza regularne sytuacje i serię odłączeń w tej samej
> chwili. Profilowanie mierzy osobno reguły walki, przebudowę siatek, fizykę
> odłamków i GPU. Budżet cięcia stroimy na percentylach klatek z urazami.

In plain words: a battle of 1500 against 1500 tries both the ordinary moments
and a series of limbs coming off at the same moment. The profile measures four
things **separately**: the combat rules, rebuilding meshes, the physics of the
debris, and the graphics card (GPU). The cutting budget (section 5 of the spec:
2 ms of processor time in a frame with cutting, at most 2 solids rebuilt per
frame, the ready-made variant after 2 frames without room, at most 32 moving
debris pieces) is then tuned on the **percentiles of the frames with
injuries**.

A percentile, quickly: "p95 = 5.8 ms" means 95 frames out of 100 took 5.8 ms or
less, and the slowest 5 took more. p50 is the middle frame, p99 shows the rare
slow frames that you feel as stutter.

## How to run it on your PC

1. Open the game (or press F5 in Godot) and choose **Quick battle**.
2. Click **New battle...**, then **Profile 1500 v 1500** at the bottom of that
   panel.
3. Don't touch anything for about 2.5 minutes. The camera moves by itself
   (Esc stops the profile early). The game turns vsync off during the run, so
   it can go faster than your screen, and turns it back on afterwards.
4. The report fills the screen at the end. It is also saved as two files in
   `%APPDATA%\Game3D\profile\` (the button **Open the report folder** opens
   it): `profile_<date>.txt` (the report) and `profile_<date>_frames.csv` (one
   line per frame, opens in Excel or LibreOffice).
5. The last section suggests cutting limits for your PC. **Use the suggested
   limits on this PC** saves them (in `%APPDATA%\Game3D\cut_limits.cfg`), and
   every battle after that uses them. **Back to the spec's limits (2, 2 ms)**
   deletes that file again.

The bursts in the run are real for the rules too (those soldiers really lose
those limbs), so a profile battle ends differently from a normal one with the
same seed.

From the command line: `godot --path . res://scenes/battle.tscn -- --profile`
starts the same run straight away.

## What it measures

Every frame gets one row. The time parts are measured where they happen in
`scenes/battle.gd` (the profiler is `profiling/frame_profiler.gd`):

| Report line | The spec's word | What it is |
|---|---|---|
| combat rules | reguły walki | the field simulation and the dice (`FieldBattle.advance`) |
| acting out events | (rules) | turning the dice results into 3D: hits, wounds, stumps, starting the cutting jobs |
| mesh rebuilds: cutting | przebudowa siatek | the cutting queue: planning, live cuts through the solids, ready-made variants |
| mesh rebuilds: close-up models | przebudowa siatek | building the full LOD0 models when soldiers come close to the camera |
| moving models + crowd data | (animation) | posing the close-up models, filling the crowd's per-soldier data |
| debris physics | fizyka odłamków | Godot's physics step (the moving debris) and the 32-piece limit |
| GPU (drawing) | GPU | how long the graphics card worked on the frame (Godot's measured GPU time) |
| CPU side of drawing | (GPU) | the processor's part of drawing (preparing the draw calls) |
| processor work | | all the processor parts above added together (no waiting) |
| whole frame | | from one frame to the next, waiting included |

It also counts, per frame: close-up (LOD0) models, moving debris, live cuts,
variants, limbs lost on close-up soldiers, draw calls, triangles, cutting jobs
waiting, and whether the queue went over its budget. A frame **with injuries**
is one where a close-up soldier lost a limb or gear, or the cutting queue
worked.

## The script

The run follows a fixed script (`profiling/profile_run.gd`), always with the
same armies (mixed A and B) and the same seed 1500:

1. **The armies marching, seen from above**, until they meet.
2. **The melee up close**, 20 s: the camera follows the busiest spot, so about
   16 soldiers are full LOD0 models.
3. **Four bursts**: every close-up soldier loses a limb at the same moment, and
   100 soldiers of the crowd too. That is the spec's "series of separations at
   the same moment". Each burst uses other cutting limits (solids per frame /
   budget): **2 / 2 ms** (the spec's), **1 / 1 ms**, **3 / 3 ms** and
   **4 / 4 ms**, so the report shows what each limit costs. Then 6 s of
   watching the debris fall.
4. **The melee from the middle distance**, 15 s (LOD1 and LOD2 models).
5. **The whole field from high up**, 10 s (only the crowd).
6. **The melee up close again**, 25 s.

The report has 8 sections: every frame, each part of the script, frames with
injuries next to calm close-up frames, cutting, the bursts, debris physics,
GPU, and the suggested cutting budget.

## How the cutting budget is tuned

The suggestion in section 8 works like this:

1. Take the calm close-up frames (parts 2 and 6, no injuries) and their **p95
   processor work**.
2. The frame target is 60 fps (16.7 ms) if that p95 is at most 85% of 16.7 ms,
   otherwise 30 fps (33.3 ms).
3. The room for cutting is the target minus that p95, rounded to 0.25 ms and
   kept between 1 and 4 ms. That is the **budget**.
4. The **solids per frame** are the budget divided by the p95 cost of
   rebuilding one solid (from the live cuts in the frames with injuries), kept
   between 1 and 4.

## Results on the build machine

Two runs, both in `docs/` so you can compare them with your own:

* `PROFILE_RESULTS_CPU.txt`: without a window (nothing drawn), so the
  processor's side alone. This is the one to trust for the rules, the cutting
  and the physics.
* `PROFILE_RESULTS_WINDOW.txt`: with a window, but the build machine has no
  graphics card (Mesa's llvmpipe draws in software), so it runs at about 3
  fps and its "GPU" numbers are really processor numbers. It still counts the
  draw calls and triangles correctly.

Without a window (Xeon 2.3 GHz, 4 threads):

| | p50 | p95 | p99 | max |
|---|---|---|---|---|
| processor work, every frame (15,772 frames) | 0.49 | 5.78 | 23.91 | 34.97 ms |
| combat rules | 0.00 | 3.40 | 5.18 | 9.42 ms |
| processor work, frames with injuries (28) | 8.69 | 19.16 | 31.91 | 31.91 ms |
| cutting queue in those frames | 2.66 | 4.75 | 5.34 | 5.34 ms |
| one live cut (limb + its armour) | 1.25 | 1.68 | 1.69 | 1.69 ms |
| physics with debris moving | 0.00 | 0.55 | 0.84 | 7.22 ms |

The bursts (16 or 14 close-up limbs plus 100 in the crowd at once):

| Limits | Cut live | Variant | Frames until done | Worst cutting frame |
|---|---|---|---|---|
| 2 / 2 ms (spec) | 6 | 8 | 7 | 3.79 ms |
| 1 / 1 ms | 3 | 11 | 13 | 2.09 ms |
| 3 / 3 ms | 7 | 9 | 7 | 4.17 ms |
| 4 / 4 ms | 11 | 3 | 5 | 5.34 ms |

At most 16 debris pieces moved at once (the limit is 32).

With the window (software drawing, 857 frames, about 2 fps): the parts of
the script differ most in **draw calls**: about 225 while marching and 390 for
the whole field from high up (the crowd is drawn in a few calls), but 1,200 to
2,100 as soon as the close-up soldiers are on screen. Triangles reach 2.2
million per frame. Physics with debris moving: 4.6 ms at p95, at most 22
pieces. One live cut: 2.4 ms at p95 (this processor is slower and shared with
the software drawing). In the first burst one frame shows 13.9 ms for the
cutting queue although its measured parts (planning 0.7 ms, cutting 2.4 ms)
add up to 3.1 ms; that did not happen in the other bursts or without a
window, so most likely the processor was busy with the software drawing at
that moment (a guess, not proven). Its suggestion (1 solid, 1 ms) only says
that a 2 fps machine has no room at all.

## The decision

**The spec's limits stay the default: 2 solids per frame, 2 ms.** On the build
machine one solid costs about 1.7 ms at p95, so the "2 solids" limit is reached
first and the 2 ms budget is about right for it. The suggestion for this
machine was 2 solids and 4 ms (calm close-up frames need 6.9 ms at p95, so a
60 fps frame has 9.7 ms of room), and with 2 solids per frame a bigger budget
changes little. Your PC is different (a real graphics card, another
processor), so the profile button tunes it there and saves the result for
that PC only.

The queue may go over its budget by one job: it always does at least one job
per frame (otherwise a job dearer than the budget would wait forever), so in
the 1 / 1 ms burst a 1.7 ms cut goes over. The report counts those frames (6
in the run without a window).

## What changed in the game

* **The budget covers all of the cutting queue's work.** Before, only the
  live cuts counted; planning and the ready-made variants were free, and in a
  burst the queue's frame took 10 to 12 ms despite the 2 ms budget. Now
  planning, live cuts and variants all count, and the worst burst frame with
  the spec's limits is 3.8 ms (`fighter/cut_queue.gd`, rule 4).
* **The 32-piece debris limit is checked every frame**, right after the
  cutting. Before, it was only checked in the physics step, and a burst could
  have 38 pieces moving for a moment.
* **Fixed a crash risk:** if a close-up model was taken away (the soldier went
  back to the crowd) while a cut for it was waiting, the queue touched the
  freed model. Now it notices and keeps the cut in the injury record only.
* **Limits per PC:** each battle's cutting queue reads the saved limits
  (`FrameProfiler.saved_limits()`), so the profile's suggestion can be used.
* The quick battle has the **Profile 1500 v 1500** button and the report
  screen.

## What the profile found

Cutting is not the expensive part. These are, in order:

1. **Building the close-up models.** When a soldier comes close to the camera,
   the full LOD0 model (body, face, hands, every armour piece) is built in one
   frame: 20 ms at p50, 25 ms at p95, up to 30 ms. That causes 347 of the 348
   frames (2.2%) whose processor work was over 16.7 ms. It is the stutter you
   may notice when the camera swoops in. Fix for later: build at most one model
   per frame, or prepare models ahead of time and reuse them.
2. **Draw calls with close-up models.** Every piece of a close-up model is
   drawn on its own, so 16 close-up soldiers push the draw calls from about
   225 (marching) and 400 (the whole field) to about 2,300 per frame, with up
   to 2.2 million triangles. A real graphics card handles that, but it is the
   biggest drawing cost. Fix for later: merge each model's pieces into one mesh
   until something is cut off.
3. **Acting out a burst's events**: about 116 limbs lost in the same moment
   cost 5 to 7 ms of event work in the first frame (wound marks, stumps,
   records, starting the jobs). The cutting itself is then spread over the
   next frames by the queue.

## Files

| File | What |
|---|---|
| `profiling/frame_profiler.gd` | the per-frame measurements, percentiles, tables, the CSV, saved limits |
| `profiling/profile_run.gd` | the 1500 v 1500 script, the bursts, the report and the suggestion |
| `scenes/battle.gd` | where each part is timed; the Profile button and the report screen |
| `fighter/cut_queue.gd` | rule 4: limits per queue, the budget covers planning, cuts and variants |
| `tests/profile_smoke.gd` | quick check: a short 100 v 100 profile with all parts and 4 bursts (headless) |
| `tests/profile_battle.gd` | the full 1500 v 1500 profile (`-- write` saves the results file in `docs/`) |
| `docs/PROFILE_RESULTS_CPU.txt`, `docs/PROFILE_RESULTS_WINDOW.txt` | the build machine's reports |
