# Work plan: "Tram Boulevard" mod for Transport Fever 3

You (Claude Code) are building a Transport Fever 3 mod on the user's PC. The user has the game installed and does all in-game testing. You write the files, read the game's own files and logs, and hand the user a short test checklist at the end of every milestone. Work milestone by milestone and stop after each one for the user's test result before you go on.

## 1. Goal

A new street type for German-style right-hand traffic:

- 2 car lanes per direction on the outside.
- 1 lane per direction in the middle, reserved for buses and trams, with electric tram track built in.
- Stops for buses and trams on the middle lanes. Where a stop is placed, a raised curb (waiting island) appears between the tram/bus lane and the car lanes. The game's existing stop shelter can optionally be placed on it.
- Crosswalks so pedestrians can reach the island from the sidewalks.
- Tram doors are on the right side, so each direction's platform sits to the **right of its tram lane in the direction of travel**. Both platforms are therefore on the outside of the tram lanes, between the trams and the car lanes.

### Cross-section (looking in direction A, right-hand traffic)

```
Normal section:
| sidewalk | car B | car B | strip B | tram/bus B | tram/bus A | strip A | car A | car A | sidewalk |
                             ^ painted/hatched buffer      painted/hatched buffer ^

At a stop:
| sidewalk | car B | car B | PLATFORM B | tram/bus B | tram/bus A | PLATFORM A | car A | car A | sidewalk |
                             (shelter opt.)  <- B travels this way   A travels this way ->  (shelter opt.)
```

Direction A runs "up" the screen on the right half and B on the left half. Platform A is right of tram A, and platform B is right of tram B in B's direction of travel.

**Assumption to confirm with the user if unclear:** "one tram track in the middle" means one tram/bus lane per direction (two in total). That is the only layout where both directions get a right-hand platform.

### Design decision (default; revisit only if Phase 0 shows it can't work)

**Constant road width.** The street template always contains a buffer strip (about 3 m) between the tram/bus lane and the car lanes on each side, shown as hatched paint or a low separator. At a stop, the stop construction replaces that strip with a raised platform. The road never has to widen, so joins and junctions stay simple, and the result matches real German boulevards.

Starting dimensions, to tune against the vanilla Large Street (32 m):
car lanes 3.0–3.25 m, tram/bus lanes 3.25 m, buffer/platform 3.0 m, sidewalks 4.0 m, total about 34 m.

## 2. Ground rules

1. **Never modify the game's own files.** Read them only. Write only inside the mod folder.
2. **Location:** local mods load from `<Steam>/userdata/<user id>/3493540/local/mods/`. Folder name pattern `<name>_<major version>`, e.g. `tram_boulevard_1`. Verify the exact convention from an existing local mod or the docs before relying on it.
3. **Version control:** `git init` the working copy. Commit at every milestone and before every risky change.
4. **Logs:** after every user test, read the game's `stdout.txt` (find its path in Phase 0) and fix errors before asking for another test.
5. **References:**
   - Official docs at https://tf3-docs.transportfever.net, the community wiki at https://wiki.transportfever3.com, and the game's base content.
   - The open-source mod https://github.com/hummer98/tpf3-road-tunnel-approach. Its median construction is a close pattern.
   - Other authors' installed mods, such as Street Lab, may be **read for learning only**. Do not copy their code or assets.
6. **Assets:** reuse vanilla models, materials and shelters by reference. Do not copy game asset files into the mod.
7. **Notes:** keep `notes/findings.md` (what you learned, with file paths) and `notes/decisions.md` (choices and why) up to date.
8. **Test checklists:** at the end of each milestone, give the user a numbered list of 5–10 concrete in-game steps and expected results. Keep it short and exact.

## 3. Phase 0: Discovery (no mod code yet)

Find and record in `notes/findings.md`:

- Game install path, the base `content` folder, the local mods folder, and the path to `stdout.txt`.
- The TF3 mod skeleton: `mod.lua` fields, folder layout, how to set severity and tags, and how to add translations (en/de).
- **Street templates and styles** (`*.street_template.lua`, `*.street.lua`): the vanilla large town street, the bus-lane variant and the tram variant. Note exactly how `laneConfigs`, `transportModes`, `forward`, `width`, `offset`, `busAndTramRight` and tram track and catenary are expressed.
- **Street stops:** the vanilla bus and tram stop construction(s). How do they attach to a street edge? How are terminals (stop positions) defined? Which lane do they use? Which side do doors and passengers use? How do person paths connect to the sidewalk?
- **Shelter models** that ship with the game for street stops. List their paths and eras.
- **Crosswalks:** how vanilla creates them (junction crossings, street style materials such as `crossingCrosswalk`, or person-path edges in constructions).
- **Construction scripting:** `updateScript`, `edgeLists` (including `tramTrackType`), snap points, `upgradeScript` and `isAffectedByToolScript`, and how a construction can replace a section of an existing street.

Then answer these feasibility questions explicitly, with evidence:

1. Can a street template restrict the inner lanes to BUS plus ELECTRIC_TRAM only, with outer lanes CAR/BUS/TRUCK and no trams?
2. Can a lane (the buffer strip) carry no vehicles at all, or is it better done as an offset gap with a median material?
3. Does the vanilla stop tool place a stop on an inner lane of a street? If not, the island stop must be our own construction (expected).
4. Can a construction create terminals on the inner lanes with the platform on the correct side for each direction?
5. Can pedestrians get from the sidewalk to the island through a construction-defined crosswalk or person path?

**Stop and report to the user** with a short summary, any blockers and the chosen approach before starting Milestone 1.

## 4. Milestone 1: The street type

Build the "Tram Boulevard" street:

- Lanes, from the outside in per direction: car, car, buffer strip, bus/tram (electric tram track and catenary built in).
- Inner lanes: buses and trams only. Outer lanes: normal road traffic.
- Buffer strip: visible hatched or painted marking. No vehicles drive on it.
- Sidewalks with the vanilla town look, era-appropriate where cheap to do.
- Available from a sensible year (trams exist; suggest from the era where the vanilla large street with tram is available). Cost similar to the vanilla large street plus the tram share.
- Build menu name: "Tram Boulevard (2+1 | 1+2)" (en) / "Straßenbahn-Boulevard" (de).

**User test checklist (to hand over):** build a straight piece, a curve and a junction with a vanilla street. Run a car, a bus line and a tram line along it. Check that cars never use the inner lanes and that trams and buses never leave them, then upload a screenshot of `stdout.txt` errors if any.

## 5. Milestone 2: Center island stop

A construction, "Tram Boulevard stop", placed onto a straight boulevard section. It replaces that section of road with the stop version:

- Platforms in place of the buffer strips, raised curb height.
- Terminals for both directions on the inner lanes, with passengers boarding from the right in each direction of travel.
- Both buses and trams can use it.
- **Parameters:**
  - Platform length: 30 / 45 / 60 / 75 m. Trams at least 45 m by default.
  - Directions served: both / A only / B only.
  - Shelter: none / vanilla shelter (era-matched if possible).
  - Crosswalk: at one end / both ends.
- **Crosswalks:** from each sidewalk across the two car lanes to the matching platform, and across the tram lanes between the platforms if it's simple. Pedestrians must actually route through them, so check the person paths.
- The ends connect seamlessly to the boulevard on both sides (same width, same lanes).
- Lines must be able to select the stop as a station in the line manager, like a vanilla stop.

**User test checklist:** place a stop on an existing boulevard. Create a tram line and a bus line through it. Check that passengers walk from the town to the platform via the crosswalk, wait on the platform and board on the correct side. Change the parameters after placing it. Delete it and check the road is restored or can be rebuilt cleanly.

## 6. Milestone 3 (optional): "Curb appears when a stop is added"

Goal: using the normal stop tool on the boulevard's middle lane produces the island stop automatically.

Investigate, in this order, and pick the simplest that works:

1. Make the island stop available in the same build-menu category as street stops, so it feels native. This is the minimum.
2. `isAffectedByToolScript` / `upgradeScript` hooks, if they let our construction respond to the stop tool.
3. A game script (`.gs.lua`) that detects a vanilla stop placed on a Tram Boulevard edge and swaps it for the island stop construction.

Only proceed past option 1 if it's robust. Report what you found before building option 3.

## 7. Milestone 4: Polish and release

- Translations (en/de), build-menu icons, mod description and preview image with the user.
- Variants if cheap: a 1+1 | 1+1 narrow version, and a stop with only bus or only tram use.
- Performance check: reasonable LODs, no excessive models.
- Save compatibility: removing the mod from a save that uses it must at least warn (set severity correctly).
- Package for mod.io: folder structure, `mod.lua` metadata, version number.

## 8. Risks to watch

- The engine may refuse stops or terminals on inner lanes. That is the reason for Phase 0 question 4, and the main fallback is the construction approach above.
- Opposing-direction lanes plus stops have caused crashes in other mods (reported for Better Road Tools). Test both directions early.
- Junctions: the inner tram lanes must connect sensibly to vanilla tram streets and to plain streets at intersections.
- Vanilla street stops may try to snap onto the boulevard's outer lanes. That's acceptable, but note the behaviour.

## 9. Definition of done (first release)

The street can be built and joined to vanilla roads. Cars stay outside and trams and buses stay inside. The island stop can be placed, serves both directions with boarding on the right, and has working crosswalks and the optional shelter. Lines run through it without errors in `stdout.txt`, and a save survives reload.

## 10. Side project, Milestone S: "Tram Island Station" for normal streets (separate mod)

Added 2026-12-02 after the M1 probe showed the island stop works (trams and buses stop, passengers board from the platform side).

**Goal:** a separate mod with its own `modId` (proposal: `tram_island_station`, folder `tram_island_station_1`) that places a tram/bus island stop **into ordinary vanilla streets**. It does not depend on the Tram Boulevard mod. Both mods are developed in this repo. The stop code is our own, so it can be shared by copying it into each mod or by a small shared script folder that is copied at build time.

**Name (user decision 2026-12-02): "Tram Island Station"**, the same name as the boulevard's stop.

**Priority (user decision 2026-12-02): Milestone S comes first.** It is published first, and work on the full Tram Boulevard (finish M1, then M2–M4) continues afterwards. The things S needs that were planned for M2 move into S: placing the stop into an existing street, rendered crosswalks, stop parameters (length, directions, shelter). M2 will then reuse S's stop.

Publishing: GitHub repo `luca-preibsch/TPF3-tram-boulevard-mod` (source), mod.io (release package, to be prepared like M4: metadata, preview image, `severityRemove`).

### Features
1. **Connects to normal streets of all sizes:** small, medium and large town streets, with and without tram, at both ends. Today a small street at the probe stop's end gives "Bau nicht möglich", while medium and large streets connect.
2. **Variants by street size:**
   - 4-lane street: one car lane per direction passes the stop.
   - 6-lane street: two car lanes per direction pass the stop.
   - Maybe a 2-lane street, where cars pass between the platforms or wait behind the tram (investigate what looks sensible).
3. **Transition into the stop:** today the lane that becomes the platform simply runs into the platform end. Wanted: a proper taper where that lane ends, with road markings for a lane end and an enforced merge. Investigate:
   - whether the lane count can change at a node of the construction's own edges (the engine handles different lane counts at junctions);
   - the highway style's `goreBorder` / `goreFill` hatching, which vanilla draws at merges;
   - arrow markings (`streetArrow`, `arrowIndices`);
   - a short transition street template where the outer lane narrows.
4. **"Umkehrweiche" (crossover) option:** a switch between the two tram tracks at one or both ends, so trams can change direction there. Investigate first:
   - how TF3 trams reverse: do they need a loop, or can bidirectional trams reverse at a crossover or a dead end?
   - whether a crossover can be built as the construction's own lanes (`laneLists` between the two tram lanes) or as a junction of edges.
5. **Rendered crosswalk** at the stop ends (painted zebra, not just an invisible path). Investigate node crosswalk config (`BaseNodeConfig.crosswalks`) for construction nodes, and decal-like vanilla models.
6. **Platform furniture:** benches and a fence towards the car lanes (vanilla `::/assets/stations/street/bench_era_*`, fence assets to be found), and an era-matched shelter (`small_old` / `small_mid` / `small_new` or the `shelter_era_*` pieces).
7. **Placement into an existing street** (cut-in), shared with M2.

### Test checklist for S (to hand over when done)
1. Place the stop into a small, a medium and a large vanilla street, each with and without tram. Expected: it connects at both ends.
2. Drive cars through each variant. Expected: cars merge before the stop and use the right lanes; no vehicles drive through the platforms.
3. Look at the transition. Expected: lane-end markings before the stop.
4. Run a tram line that reverses at a stop with a crossover. Expected: the tram changes track and returns.
5. Pedestrians use the painted crosswalk to reach the platforms.
6. Benches, fence and shelter appear on the platforms and match the era.
7. Save, reload, and remove the stop. Expected: the street can be rebuilt cleanly.

## 11. Status log
- 2026-12-02: Phase 0 and Milestone 1 done (street and station tested in game). Open polish: curb width and slope ("steps"). Next session: Milestone S investigation (small-street connection, placement into an existing street, tram reversing / crossover, painted crosswalks), then build.

## 12. Milestone S update (2026-12-17): "Luca's Tram Stops"
- **Name (user decision):** "Luca's Tram Stops", modId `luca_tram_stops`, folder `luca_tram_stops_1`. A collection of tram/light-rail stops for vanilla streets. It replaces the working title "Tram Island Station" for the side project; the boulevard's own stop keeps that name.
- **Order (user decision):** the side project continues first. It includes what was M2 for the boulevard (placement into an existing street, crosswalks, options). M3 (normal stop tool) waits.
- **Competition checked (notes/findings.md §17, §18):**
  - Street Lab's island stops come with their own short 4-lane street and have no 6-lane version.
  - The light rail mod (user screenshot) already has an off-street terminus with a crossover.
- **Stop types, in order:**
  1. **Round 1, built 2026-12-17:** centre island for large (6-lane) and medium (4-lane) vanilla tram streets.
  2. Kerbside bulb-out ("Haltestellenkap"): the platform extends from the sidewalk to the outer track, and cars wait behind the tram.
  3. Placement into an existing street, painted crosswalk, lane-end markings, furniture (benches, fence).
  4. In-street terminus with crossover (last; only for reversible trams; an off-street version exists in the light rail mod).

## 13. Luca's Tram Stops: catalogue and scope (user list 2026-12-17)

Principle: **only useful things, no bloat.** Variants are **options of one stop**, not separate menu entries. **All known bugs must be fixed before release.**

### Stop types (menu entries)
1. **Island stop** (centre island between track and car lanes). Street sizes and car lanes passing the stop:
   - 6-lane street: 2 or 3 car lanes per direction pass the stop;
   - 4-lane street: 1 or 2 pass;
   - 2-lane street: 0 pass (cars share the tram lane and wait behind a stopping tram) or 1 passes.
   - Option: **one or two stops per direction**, one after another, for multi-line setups.
   - Round 1 built: 6-lane with 2 passing, 4-lane with 1 passing.
2. **Side stop** (user: layout b): both tram tracks run on their own lane beside the street. One platform lies between track and road, one next to the sidewalk. Comes with a matching street type, "Street with side tram". **Experimental:** its lanes are not grouped by direction, which vanilla never does.
3. **Terminal loop**: 2 to 4 stops one after another in one direction, then the track loops back. Built with the vanilla two-track tram track as a balloon loop.
- Dropped by the user: Kap (the vanilla kerbside tram stop already covers it), centre platform (needs doors on both sides, bad for playability).
- Not planned (exists elsewhere or not possible): underground/elevated stops (vanilla, Hary's mod), off-street light rail station with crossover (light rail mod), "Zeitinsel" (needs signal control).

### Options (where they make sense)
- Platform length (30/45/60/75 m).
- Car lanes passing the stop (see above).
- Stops per direction: 1 or 2.
- **Reversing**: none, start, end or both. Adds a crossover and some length. **For all trams** (user decision): trams that cannot drive backwards are turned in place by the game, as trains are; reversible trams just drive back.
- **Buses**: share the tram lanes and use the island, or tram-only.
- Directions served: both, A only, B only (from the boulevard M2 list).
- Shelter: none or era-matched vanilla (done: `small_mid` before 1980, `small_new` from 1980).

### Look
- Like now, plus **painted pedestrian crossings** at the stop ends.
- On tram-only track: a **pedestrian crossing over the tracks** (paved crossing / curbs to walk on that trams can drive over).
- **Fences** on island platforms facing the car lanes.
- **Benches** on island platforms (vanilla `::/assets/stations/street/bench_era_*`).
- A clean **transition** into the stop: lane-end markings and an enforced merge, not a lane running into the platform end.

### Known bugs to fix before release
1. A small street can't be connected to a stop's end ("Bau nicht möglich").
2. A stop can't be placed into an existing street (collision); only at street ends.
3. Waiting passengers' facing direction is still unconfirmed on both platforms (fixed in code, not yet seen in game).
4. Round 1 (large/medium islands) is untested in game.
5. Tram Boulevard only: the curb is too narrow and forms "steps" on slopes (not part of this mod, but must be fixed before the boulevard release).

### Status 2026-12-17 (round 2 built, untested)
- One menu entry each: "Tram Island Stop" (all island options), "Tram Terminal Loop", "Side Tram Stop (experimental)", plus the two "Street with side tram" street types.
- All option combinations pass the offline test (`node tools/test_stops.js`).
- Not done yet: painted crosswalk (only tried: section split at the crossing so the engine may paint one); placement into an existing street; crossover track rendering (the crossover lanes are invisible); look of the transition into the stop.

### Update 2026-12-17 (round 3, after the user's round-2 test)
Decisions from the test:
- **Island stop:**
  - One "Layout" option (TF3 options cannot change their values based on another option): 2 lanes tram only, 2 lanes + 1 car lane, 4 lanes + 1 or 2, 6 lanes + 2 or 3.
  - The connecting street has the tram **in the middle** (our "Street with centre tram" types, 4 and 6 lanes, with or without buses).
  - Crossings with painted zebras at **both ends always**; fences always (not an option).
  - "Tracks per direction" 1 or 2 means **separate parallel tracks, each with its own stop** (2 = 4 stops).
  - The 2-lane tram-only layout has no cars and uses the vanilla tram-track look. Mixed streets cannot get a track-bed look in the middle, because textures are per street type, not per lane.
- **Reversing:** must be a real track crossing, not a loop. Not possible between lanes of one street edge, and the invisible crossover didn't work in game. It is possible on rail-type tracks (vanilla rail stations do it, trains/trams reverse there). Waiting for the head-terminal rail test (street-to-rail connection) before building it into the island stop.
- **Terminal loop:** 2-4 parallel stop tracks, merged into a single track that turns in a half circle back to the entry.
- **New: head-end terminal (Kopfendstelle):** 1-4 stop tracks fanned out from one entry track, ending at a head platform; no car lanes. Track type option: tram street (two-way dead ends) or tram rail (reverse like trains).
- Side stop removed for now.

### Ideas parked (2026-12-17)
- "Grass through tracks": bare vanilla rails (single_rail.mdl) without paving, as the round-4 terminals looked by accident. Possible later as a look option.
- Catenary over drawn tracks (terminals, second tracks, crossovers): not drawn yet; electric trams still run (electrification comes from the lane modes).
- Tram street tool on our centre-tram streets: removing works, adding back does not; outer-lane tracks via the tool should render properly. To investigate with screenshots.

### Known limitations / open questions (2026-12-17, after round 6)
- Vanilla tram track and bus lane tools on our "Street with centre tram": not supported (engine logic unknown; the lane-variant experiment failed). Stops ignore the tools.
- "Street markings" for the Bus/Tram Island Stop: user asked, skipped for now; which markings exactly (lane-end/merge arrows, tram lane markings)?

### Future work (Luca's / KITRIK's Tram Stops)
- Highways cannot be connected directly to the island stops (user report 2026-12-18): investigate snapping/width/sidewalk mismatch between highway templates and the stop's end pieces.
- 2 tracks per direction: rebuild the second track from rail-like lanes (routing crash, D29), test on a separate map.
