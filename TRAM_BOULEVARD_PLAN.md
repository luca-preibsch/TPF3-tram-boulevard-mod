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
