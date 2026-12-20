# Tram Boulevard — Transport Fever 3 mod

Two mods in one repo. **KITRIK's Tram Stops** (shown name since 2026-12-18; internal name "Luca's Tram Stops", modId `luca_tram_stops`, folder `luca_tram_stops_1/`, current priority): tram/bus stops for vanilla streets. **Tram Boulevard** (`tram_boulevard_1/`): a 38 m town boulevard for right-hand traffic: 2 car lanes per direction outside, 1 bus/tram lane per direction in the middle (electric tram track), and an island stop construction with platforms between the tram lanes and the car lanes (doors on the right).

**Read first:** [TRAM_BOULEVARD_PLAN.md](TRAM_BOULEVARD_PLAN.md) (milestones and ground rules; §10 = side project "Tram Island Station", a separate mod), [notes/findings.md](notes/findings.md) (what the game files say, with paths), [notes/decisions.md](notes/decisions.md) (choices and why). Keep both notes files current.

## Working rules
- The user does all in-game testing. Work milestone by milestone. End each milestone with a numbered test checklist (5–10 steps with expected results) and **stop** for the result.
- **Never modify game files.** Read them only. Base content is zipped. Extract text files to a scratch folder to read them, e.g. `unzip -qo "<install>/base/content/stations/street.zip" -d <scratch>`.
- Reuse vanilla models, materials and icons by reference (`::/path`). Don't copy game assets. Other mods (e.g. Street Lab) are for learning only: never copy their code.
- After every user test, read the log and fix errors before asking for another test.
- Commit at every milestone and before risky changes. The user confirmed: one bus/tram lane per direction.

## Paths
| What | Path |
|---|---|
| Game | `D:\Spiele\Steam\steamapps\common\Transport Fever 3` |
| Type definitions | `<game>\api\tealdef\api\type.d.tl`, `<game>\base\tealdef\scripts\construction\construction_util_serialized.d.tl` |
| Log | (exact paths for this PC: `CLAUDE.local.md`, not committed) `C:\Program Files (x86)\Steam\userdata\<steam-id>\3493540\local\crash_dump\stdout.txt` (filter for `[TramBoulevard]`, `tram_boulevard`, `ERROR`, `Lua`) |
| Local mods | `...\3493540\local\mods\tram_boulevard_1` and `...\3493540\local\staging_area\luca_tram_stops_1` are **directory junctions** to the folders of the same name in this repo (Luca's Tram Stops lives in the staging area for mod.io uploads; never also link it into `mods`, duplicate modId). The game reads the working copy directly, so restart the game or reload the save after changes. |
| mod.io mods (read only) | `C:\Users\Public\mod.io\10640\mods\<id>\` |

## Repo layout
```
luca_tram_stops_1/                mod "Luca's Tram Stops" (modId "luca_tram_stops")
  content/infrastructure/street/luca_tram_stops/*.street_template.lua  GENERATED (centre_*, island_c*_t*, tram_track_1, tram_rail)
  content/models/luca_tram_stops/  crosswalk.mdl + crosswalk_lod0.msh(.blob) GENERATED mesh
  content/stations/luca_tram_stops/island|island_tram|head_terminal.con.lua + stops.script.lua (ALL logic, one file: no mod-file require)
parked/                           content kept out of the mods (terminal_loop.con.lua, see parked/README.md)
tram_boulevard_1/                 the mod (modId "tram_boulevard"; folder keeps the _1 suffix)
  mod.json                        severityRemove "Critical"
  strings.json                    en + de; keys used with _("KEY")
  _metadata/modinfo.json
  content/infrastructure/street/tram_boulevard/*.street_template.lua   GENERATED
  content/stations/tram_boulevard/*.con.lua, *.script.lua
tools/gen_streets.py              generates the street templates (edit this, not the output)
tools/check_lua.js                Lua syntax check (cd tools && npm install once)
tools/test_stops.js + .lua        offline run of stops.script.lua for every option combination (fengari Lua VM, stubbed game helpers)
tools/check_resources.py          checks every template/model the stops use exists (pipe test_stops output into it)
tools/gen_mesh.py                 generates our own meshes (.msh + .msh.blob)
tools/make_icons.py               screenshots in art/ -> menu icons + previews (.tga) next to the .con files (needs Pillow)
notes/                            findings + decisions
```

## Commands
- Regenerate streets: `python tools/gen_streets.py`
- Syntax check before every hand-over: `find tram_boulevard_1 luca_tram_stops_1 -name "*.lua" -print0 | xargs -0 node tools/check_lua.js`
- Offline stop test before every hand-over: `node tools/test_stops.js > out.txt; python -I tools/check_resources.py < out.txt` (must end with "0 failed" and "0 missing")
- **Save-game compatibility (released mod):** `python -I tools/check_compat.py` must report 0 problems before every upload (no removed content files, option keys or option values; new values only at the end). After a release: `--update` the baseline.
- Before every mod.io upload: `python tools/gen_content_json.py` (writes `_content.json`; files not listed there are not loaded from staging/mod.io), raise `revision` in `mod.json` for updates, keep `_metadata/mod.io_fileid.txt` (link to the mod on mod.io; commit it). Upload from the in-game Mod Manager > My Mods; for updates the dialog must say "The existing mod on mod.io will be updated".
- Regenerate meshes: `python tools/gen_mesh.py` (also verifies all our meshes: uint32 indices within range; a bad mesh crashes the game when the stop is selected)

## TF3 facts that bite (details in notes/findings.md)
- Mods use `mod.json` + `_metadata/modinfo.json` + `content/` + `strings.json` (not TF2's `mod.lua`). Own resources: `tram_boulevard::/path/without/.lua`. Script refs: `tram_boulevard::/stations/tram_boulevard/tram_island_station.script@updateFn`.
- **Inside our `.mdl` files, base-game meshes/materials need `::/`.** A plain `/path` resolves inside the mod; the game then drops the model ("was removed because the following resources were missing") and shows a placeholder.
- Construction param `defaultIndex` and values passed to `updateFn` are **1-based**.
- `laneConfigs` run left to right in build direction. Left half is `forward = false`. Sidewalks are `height = 0.15`, `{ "PERSON", "CARGO" }`.
- Vanilla street stops are edge objects and cannot pick a lane. Our stop is a construction: boulevard stubs as `edgeLists` and the stop body as `laneLists`.
- Terminals cannot use a specific lane of a construction's own street edges (wiki). They must point at `laneLists`. Lane refs are `{ laneListIndex (0-based), index }`. Node index = unique node along the lane (0-based), edge index = segment.
- **Crash rule:** every street-template lane except the two outermost must allow vehicles. A lane with `transportModes = { }` or `PERSON` in the middle crashes the game ("Sidewalk in inner lane").
- Street lane `offset` > 0 shifts the path to the LEFT of the build direction (verified in game).
- Construction edges much shorter than the street is wide may be dropped silently (10 m stubs of the 35 m street vanished).
- Construction edges: use `tramTrackType = "NO"` with our templates; `"ELECTRIC"` adds extra track on the outer lanes.
- Platform person lanes: the track must be on the LEFT of the lane direction, at platform height (z = 0.3).
- Edge addons (`*.edge.lua`) align a model's x axis with the street, are not bent in curves, and `offset` is measured from the street's outer edge (negative = inwards). Only one decoration per side.
- Construction edges shorter than ~20 m make a stop unbuildable ("Bau nicht möglich"). Keep every edge >= 20 m (the offline test enforces it).
- Trams reverse only on **rail-like laneLists**: modes `{ "TRAM", "ELECTRIC_TRAM", "TRAM_TRACK", "ELECTRIC_TRAM_TRACK" }`, `forwardOnly = false`, `needsReservation = true` (technique from the Ultimate Light Rail mod). Crossovers = S-curve laneLists of that kind. Plain street lanes and plain laneLists: no reversing.
- The engine does not always draw rails on our tram lanes (tram_new-style sections with tramTrackType "NO"). We draw tracks ourselves (`addTrackVisual`): our 4 x 2 m strip with the vanilla tram track material (u along the rails) + paving piece. Never stretch pieces across (patch pattern).
- Drawn track visuals on asphalt streets need z > 0.01 or they are hidden (models carry z 0.02 inside).
- Do NOT put street paving materials on our own quads (`new_medium_tram_paving.mtl` showed as lighter squares). Use ground faces (`street_fill.gtex` = gravel like vanilla tram_new) for the bed.
- Own meshes: index lists are uint32 (not uint16). Always run `python tools/gen_mesh.py` after touching meshes.
- Lanes connect where endpoints coincide exactly. `linkable = true` person lanes connect to nearby sidewalks.

## Status
- Phase 0: done.
- **Current priority: "Luca's Tram Stops" (plan §10 and §12)**, a separate mod for vanilla streets, published first. Near release. Island stops: final layout D27 (one owned station, 10 m own-width ends, lines work, bulldozed together; tram tool per lane only on the player's street, on the station it only switches the overhead wire). Terminus: masts, wires, buffer stops, levelled gravel. Icons/previews done (`tools/make_icons.py`, `art/`). Author name: KITRIK. Terminal loop parked (D21, `parked/`). Open: sidewalk with curb along stops without car lanes (D32, planned), highways cannot be connected directly to the island stops (future work), 2 tracks per direction on the Bus/Tram Island Stop are switch-free since revision 5 (D31; the old switch version crashed the routing, D29, and stays off), left-hand traffic support parked (LHT_SUPPORT_ENABLED = false, findings §35), lamp/mast collisions on island sidewalks (needs screenshot), overhead wire over the islands' drawn second tracks/crossovers, release packaging. Lessons: findings §27-31 (free nodes release edges; stop lanes must join at an owned inner node, not at the node shared with the player's street; width-change bend grows with the adjacent piece length).
- Milestone 1 (boulevard): **done and tested 2026-12-02** ("Tram Boulevard" from 1940, cost 700/110; "Tram Island Station"). Open polish for the curb: make it wider (e.g. 0.8-1 m) and stop the "steps" on slopes (1 m pieces stay horizontal). Ideas: look for a slope/elevation option for edge addons (street style assets have `alignToElevation`), shorter pieces, or a different separator. Placing the station into an existing street moved to Milestone S.
- Source on GitHub: `luca-preibsch/TPF3-tram-boulevard-mod`. Keep personal data (Steam ID, local user paths) out of committed files; put them in `CLAUDE.local.md` (ignored).
