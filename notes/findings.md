# Findings (Phase 0 discovery)

Game build: 40444 (from stdout.txt, 2026-11-30). Docs site reports game version 2026.10.23.2.

## 1. Paths

| What | Path |
|---|---|
| Game install | `D:\Spiele\Steam\steamapps\common\Transport Fever 3` |
| Base content (zipped!) | `<install>\base\content\` — most folders are `.zip` archives, e.g. `infrastructure\street.zip`, `stations\street.zip`, `scripts.zip` |
| Type definitions (Teal) | `<install>\api\tealdef\api\type.d.tl` (records `StreetTemplate`, `LaneConfig`, `ConstructionDesc`, `Proposal`), `<install>\base\tealdef\scripts\construction\construction_util_serialized.d.tl` (construction result format) |
| Built-in mods | `<install>\mods\release\` (e.g. `urbangames_no_costs`) |
| User data | `C:\Program Files (x86)\Steam\userdata\<steam-id>\3493540\local\` |
| Local mods folder | `<user data>\mods\` (currently only `texture_cache`; no local mods yet) |
| mod.io-installed mods | `C:\Users\Public\mod.io\10640\mods\<modio id>\` (e.g. Street Lab = `6505795`) |
| **Game log** | `<user data>\crash_dump\stdout.txt` (written every session, not only on crash) |
| Extracted read-only copies for reading | session scratchpad `...\scratchpad\base\` (text files from the zips; never written back) |

Note: the last session in stdout.txt (2026-11-30 19:43) ended in a "Fatal error" on the simulation thread → "Ungraceful exit". This was before any work on this mod.

## 2. Mod skeleton (TF3 differs from TF2: JSON, not mod.lua)

```
<folder>/
  mod.json                 required
  strings.json             translations (optional)
  _metadata/modinfo.json   required: name (<=32 chars), summary (<=100), description, authors[{name, role}], tags, url
  _metadata/0.png          cover image (1920x1080), 1.png.. gallery
  content/                 resource root; files referenced as "<modId>::/path/to/file"
```

`mod.json` fields (from `<install>\mods\release\urbangames_no_costs\mod.json`, docs, reference repo):
`modId` (a-z0-9_), `revision` (integer version), `severityAdd` / `severityRemove` (`"None"`/`"Warning"`/`"Critical"`),
`visible`, `cosmetic`, `dependencies`, `incompatibilities`, `options`, `preRunScript` / `runScript` / `postRunScript` (`{"fileName": "<modId>::/mod.script@fn"}` or `""`).

- Street Lab (`hary_street_lab`) uses `severityRemove: "Critical"`; the tunnel-ramp repo uses `"Warning"`.
- `_content.json` exists in built-in mods (file/archive index); Street Lab ships none → not needed for loose files.
- **Folder name:** docs/wiki say it has no function. The reference repo README says its local mod only loads from folder `road_tunnel_ramp_1` (modId `road_tunnel_ramp`). → use `<modId>_1` to be safe; verify on first load.
- **Resource paths:** `::/...` = base game, `<modId>::/...` = a mod's `content/`. Inside `.con` files relative names (`"small_new.mdl"`) and `resolve("...")` are used too.
- **Translations:** `strings.json` next to `mod.json`: `{ "en": { "key": "text" }, "de": { ... } }`. Confirmed in Street Lab. Lua uses `_("key")`. Base game uses gettext `.mo` (`base/strings/<lang>/LC_MESSAGES/base.mo`) — not needed for mods. Game language here: `de_DE`.
- Tags: `modinfo.json` → `tags` array (e.g. `["Campaign"]`).

## 3. Street templates and styles

Files: `infrastructure/street/town/*.street_template.lua` (simulation) + `*.street.lua` (look, referenced by `streetStyle`).

Vanilla large town street = `town_new_large.street_template.lua` (from 1940, cost 540, maintenance 90, category `roads_large`). Bus variant `town_new_large_bus`, tram variant `town_new_large_tram_electrified` (also from 1940). Old era: `town_old_large_tram(_electrified)`. Dedicated tram-only track street: `tram/tram_new.street_template.lua` (from 1925).

`laneConfigs` = list **left to right in build direction**. Each lane: `forward` (bool), `width`, `offset`, `height`, `speed` (m/s), `transportModes` (list).
Large street (total 32 m): sidewalk 3 (height 0.15, offset ±0.15) | 5 (offset ∓0.5) | 4 | 4 ‖ 4 | 4 | 5 | sidewalk 3.
- Sidewalk lanes: `height = 0.15`, modes `{ "PERSON", "CARGO" }`.
- Tram variant: tram is on the **outermost** car lanes: `{ "CAR","BUS","TRUCK","TRAM","ELECTRIC_TRAM" }`; inner lanes `{ "CAR","BUS","TRUCK" }`.
- Bus variant: outer lanes `{ "BUS","TRUCK" }` (no CAR).
- `offset` shifts the vehicle path inside its lane (vanilla: ±0.5 on 5 m outer lanes, ±0.15 on sidewalks).
- Tram track + catenary: no separate field; appear on lanes whose modes contain `TRAM`/`ELECTRIC_TRAM`; materials `streetTram`, `streetTramTrack`, `catenary` and the `catenary` block (poles `/assets/streets/tram_pole*.mdl`) in the `.street.lua`. Template fields `catenaryAdd` / `catenaryRemove` point to the electrified/non-electrified twin. Construction edges additionally take `tramTrackType = "NO"|"YES"|"ELECTRIC"`.
- `busAndTramRight` exists in `StreetTemplate` typedef ("Whether bus and tram lanes are by default on the rightmost lane") but **no vanilla template uses it**.
- `defaultWithCrosswalk`, `defaultEdgeDecorations` (e.g. trees `::/infrastructure/edge_addons/alley.edge`, barriers `barrier_b.edge`), `priority`, `simBuildable`, `country`, `transportModesStreet` also exist.
- **Empty-mode lanes** (`transportModes = { }`) exist in vanilla, but only as the **outermost** lanes (highway shoulders `highway_new_large`, airport runways). No vanilla example of an empty lane in the middle.
- Highway medians are not lanes: large highways are one-way (all lanes `forward = true`), built as two carriageways.
- Street style material keys: `streetPaving, streetBorder, streetLane, streetArrow, streetStripe, streetStripeMedian, streetBus, streetTram, streetTramTrack, crossingLane, crossingBus, crossingTram, crossingTramTrack, crossingCrosswalk, sidewalkPaving, sidewalkLane, sidewalkBorderInner/Outer, sidewalkCurb, sidewalkWall, catenary, junctionBorder, junctionStripe(Median), goreBorder/goreFill`.

## 4. Street stops (vanilla)

`stations/street/small_stops/small_{old,mid,new}[_twosided].con.lua` + `small_stops.script.lua`.
- They are **edge objects**: `edgeObject = { snapToStreet = true, catchmentPassengers = true, catchmentAreaRadius = 160, minDistToCrossing = 10 }`.
- `updateFn` returns `result.streetTerminal = { capacity, passengers, cargoLoad/Unload, wantSymmetric = twoSided, catchmentArea, cargoTransferSpeeds }` and `edgeModels` (the shelter model).
- Placement data is only `Proposal.EdgeObject { param (0..1 along edge), oneWay, left (side) }` — **no lane index**. The engine picks the lane; there is no way to request an inner lane.
- Bus and tram use the same stops (category `road_buildings`, filter `passenger`).

Construction-based street stations:
- `stations/street/underground_station/underground_station.script.lua` (vanilla, from 1970): **the closest vanilla pattern.** Builds tram street edges at both ends with `constructionutil.addEdges(..., "STREET", { type = "::/infrastructure/street/tram/tram_new.street_template", tramTrackType = "YES"|"ELECTRIC", edgeType = "TUNNEL", ... }, false, snapNodes, freeNodes)`, and inside the station uses `laneLists`: two tram vehicle lanes at y = ±2.5 and two PERSON platform lanes at y = ±5 (platforms **outside** the tracks, right of travel direction). Terminals: `{ personEdges = {{laneIdx, edgeIdx}...}, personNodes = ..., vehicleNode = {laneIdx, nodeIdx}, transportModes = {"TRAM","ELECTRIC_TRAM"}, passengers = true }`; `station = { terminals, tag, pool, catchmentAreas }`; `constructionutil.addStationCapacities(sub)`. Uses `result.snapPoint = { transf, snapToBaseEdgeTypes = {"STREET"}, allowSnapToBaseEdgeEnds = true }`.
- `stations/street/modular_street_station/` (vanilla modular): vehicle lanes come from module `laneLists`; road/tram surfaces are vanilla **meshes** with `_no_tram` / `_no_cat` variants; tram selection via `param_util.makeTramTrackDefaultParam()` / `makeTramTrackElectricParam()`.
- Street Lab (`hary_street_lab`, mod.io 6505795, read only): `bus_island` = edgeList stubs at both ends + forward-only `laneLists` (outer `CAR,BUS,TRUCK`; inner `BUS,TRUCK,TRAM,ELECTRIC_TRAM`) + PERSON lanes + 2 terminals with `transportModes = {"BUS","TRAM","ELECTRIC_TRAM"}` on the **inner** lanes. Road surface is drawn by its **own mesh** (`.../tram/bus_island/road_tram.mdl`) plus vanilla `::/assets/streets/tram_pole.mdl`. → Mixed bus+tram terminals on inner lanes work in a shipped mod.

Helpers: `::/scripts/construction/constructionutil.lua` (`addEdges`, `addModels`, `addModelsAndGroups`, `addStationCapacities`), `laneutil.lua` (`createLane(curves, modes, speed, width, linkable)`), `modulesutil.lua`. Lane fields: `nodes {pos, tangent, width}`, `transportModes`, `speedLimit`, `linkable`, `forwardOnly`, `needsReservation`, `pedestrianWalkPenalty`.

Wiki says terminal lane refs may use index `-1` for the construction's own `edgeLists`. **No vanilla file does this** → unverified.

## 5. Shelters and stop furniture (vanilla, reference by path)

- Complete stop models: `::/stations/street/small_stops/small_old.mdl` (until 1920), `small_mid.mdl` (1920–1980), `small_new.mdl` (1980+).
- Pieces in `base/content/assets/stations.zip`: `::/assets/stations/street/shelter_era_{a,b,c}_{l,rep,r}_1.mdl` (left end / repeat / right end), `bench_era_{a,b,c}_{l,rep,r}_1.mdl`, `bus_stop_sign_era_{a,b,c}_1.mdl`, `tickets_era_*.mdl`. Modular station eras: A 1900–1950, B 1950–1990, C 1990+.

## 6. Crosswalks

- Template flag `defaultWithCrosswalk`; style material `crossingCrosswalk` (e.g. `/infrastructure/street/shared/mat/new_crosswalk.mtl`).
- Crosswalks are **per node**: `BaseNodeConfig.crosswalks : {Entity}` (`api/tealdef/api/engine.d.tl`), editable by the player's Crosswalk Modifier tool (`gui/construction/tools/crosswalk_modifier_tool.res.lua`).
- Constructions can add PERSON `laneLists`; `linkable = true` lanes auto-connect to nearby sidewalks (underground station entrance lane).

## 7. Construction scripting

- `.con.lua`: `params`, `updateScript`, `createTemplateScript`, `preProcessScript`, `upgradeScript`, `isAffectedByToolScript`, `constructionTemplates` (deprecated), `edgeObject`, `snapping = { road = true }`, `menuCategory` (`road_buildings` for stops, `street_constructions` for roundabouts).
- Result: `subconstructions[] { models, laneLists, station, groundFaces, terrainAlignmentLists, colliders }`, `edgeLists[] { type, params = { type = <street_template>, tramTrackType }, edges = {{pos, tangent}...}, snapNodes, freeNodes, edgeType, edgeTypeName, alignTerrain }`, `snapPoint`, `cost`, `maintenanceCost`, `streetTerminal`.
- `isAffectedByToolFn(captureParams, params, conConfigAdd, conConfigRemove)` / `upgradeFn(...)` in the modular street station react to the **tram track / catenary upgrade tool** (`conConfigAdd.tramTrack`, `.tramCatenary`), not to the stop tool.
- Game-script API: `api.engine.util.replaceSegment(entity, streetTemplate?) : Proposal` (refresh a segment with another template; apply via `makeWorldBuildProposalCmd`). Game scripts = `.gs.lua` + script file (`updateScript`, `handleEventScript`, ...).
- Replacing a section of an existing street from a construction: no vanilla example found. Vanilla constructions snap to street **ends** (`allowSnapToBaseEdgeEnds`); Street Lab constructions bring their own end stubs. Proposal collision data has `autoRemovalEntity2models`, but whether a construction dropped mid-road auto-removes the street is untested.

## 8. Reference links
- Docs (unofficial, partly German): https://tf3-docs.transportfever.net/en/guides/mod-structure.html, .../constructions.html, .../infrastructure.html, .../scripting.html
- Wiki: https://wiki.transportfever3.com/doku.php?id=modding (moddefinition, constructions:basics, constructions:types, infrastructure:tracksstreets, misc:localizations)
- Repo: https://github.com/hummer98/tpf3-road-tunnel-approach (mod.json with `revision = MAJOR*10000+MINOR*100+PATCH`, strings.json, edges built via `edgeLists` with `tramTrackType`)

## 9. Learned while building the M1 probe
- Construction param `defaultIndex` is **1-based** in TF3 (Street Lab: `defaultIndex = 1` = first value "No"; vanilla scripts index Lua tables with the param directly, e.g. `platformLenghts[params.platformLength]`).
- laneList references in terminals: first value = 0-based laneList index (underground station comments `-- 0`, `-- 1`...). Second value: for nodes = index of the unique node along the lane (underground: 2-segment tram lane, `vehicleNode = {6, 1}` = middle point); for edges = segment index.
- Lanes in a construction connect where endpoints coincide exactly (underground station passageway end = platform lane node).
- Wiki: terminals cannot select a lane of the construction's own street edges ("-1" refs exist, but the vehicle node lands on the first lane, usually a sidewalk). `vehicleNodeOverride` (node id in `result.edgeLists`) exists for terminal groups.
- `offset` sign: vanilla is symmetric only if offset > 0 means "towards the right of the build direction" (left outer lane -0.5 → outward, right outer +0.5 → outward). Probe B tests this.

## 10. M1 probe test 1 (2026-12-01): variant A crashes the game
Placing PROBE A (middle lane with `transportModes = { }`) crashed in the street-builder preview. stdout.txt:
`Sidewalk in inner lane` → `StreetShapeFactory.cpp:1042: CreateStreetContext: Assertion 'Valid(result.laneConfigs)' failed` → Fatal error.
→ The engine classifies a lane without vehicle modes as a **sidewalk**, and sidewalks may only be the outermost lanes. The same applies to a middle `PERSON` lane (variant C), so C was removed untested. Only offset-based buffers (variant B) remain.

## 11. M1 probe test 2 (2026-12-01, user screenshots)
- PROBE B builds, joins vanilla large streets and vanilla tram streets (tram track curves over to our inner lanes). Trams stay on the tram lane, buses use it (not exclusively — fine), cars stayed on car lanes.
- **`offset` sign: positive = towards the LEFT of the build direction.** With +1.5 (left half) / -1.5 (right half) the tracks moved *outwards* (~4.75 m from centre instead of 1.75 m). Vanilla therefore shifts the 5 m outer lanes inwards and the sidewalk paths outwards.
- Probe stop: the 10 m boulevard stubs (`edgeLists`) were **silently dropped** (no log error; log only showed our `print`). Street Lab uses its own templates in edgeLists, so the template path is fine; suspected cause: stub too short for a 35 m wide street. Only the shelter models appeared, rotated the wrong way.
- Dropping the stop onto the middle of an existing boulevard is refused (collision).
- Vanilla model `::/stations/street/modular_street_station/models/era_c/cntr_nostop.mdl`: 10 m road piece with tram track + catenary mesh and its own lane (`transportNetworkProvider` laneList, BUS/TRUCK/TRAM). `pltfrm_r_rep.mdl`: 10 x 10 x 0.3 m platform piece. `mat4.scaleXYZRotZTransl(vec3 scale, rotZ, vec3 transl)` can squeeze models.

## 12. M1 probe test 3 feedback (2026-12-01)
- Stop with edges through it works: road, tracks, catenary drawn by the engine; buses and trams stop at the overlay lanes; length change works; people reach the platform.
- `tramTrackType = "ELECTRIC"` on construction edges **adds tram track to the outer lanes** (like the vanilla tram-track tool), even when the template already has tram lanes. Use `"NO"` for our template.
- Removing that track with the in-game tool crashed: `TransportNetworkSystem.cpp:635 EntityToBeRemoved: Assertion 'AreAllNodesEmpty(...)'` (log copy in `crash_dump\<id>_1.txt`; stdout.txt is overwritten on next start). Mitigation: `isAffectedByToolScript` returning false.
- Waiting people faced away from the track on one platform. Vanilla underground station: platform lane direction has the track on its **left**. Person lanes were at z = 0 and clipped through the 0.3 m platform.
- `pltfrm_r_rep.mdl` has no end faces; ends are separate 0.8 m caps `pltfrm_r_btm.mdl` (model y -5..-5.8) / `pltfrm_r_top.mdl` (5..5.8).
- 3.5 m between tracks looked too narrow; vanilla tram_new has 5 m (lanes 5.5 m, offset ∓0.25 → paths ±2.5).
- PROBE street could not be connected to the vanilla tram-only street (`tram/tram_new`); other street types connect. Not investigated yet.
- Edge addons (`*.edge.lua`): `repModel` repeated every `length`, `snapMode = "Side"` with `offset` measured from the street's outer edge (negative = inwards), `defaultEdgeDecorations = { {edge, false}, {edge, true} }` in the template.

## 13. M1 probe test 4 feedback (2026-12-01)
- 5 m track spacing confirmed. Platform end caps and no extra outer-lane track confirmed (screenshot).
- Outer car lane looked narrower than the inner one: the style's curb/gutter texture covers part of the outermost lane. Vanilla compensates with 5 m outer lanes and offset 0.5 inwards → copied.
- Hedge (6 m `hdg_02_6m.mdl`) via edge addon: looks good on straights; rigid pieces overshoot in curves and the rows end at different points on the two sides. Edge addon models are **not bent** along curves.
- No vanilla flat grass/lawn model exists (searched all asset zips). `streets/tree_bed_new.mdl` / `_old` are 2 x 1 m tree pits without a tree. Grass in the buffer strip would need our own mesh, because street materials are per lane type and the buffer is part of the tram lane.
- Connections: tram-only street connects to the boulevard but NOT to the probe stop's end; small streets apparently do not connect to the boulevard, but do to the stop. No log entry for refused builds (reason is only shown on screen).

## 14. M1 probe test 5 feedback (2026-12-02)
- 38 m cross-section looks right (car lanes equal). Stop works: trams and buses stop, **passengers board** at the island platforms. Placing the stop between boulevard and vanilla streets works.
- Trees as buffer decoration read as "trees on the road"; hedge in 3 m pieces better but still imperfect in curves. User wants the buffer marked as "not a lane": solid line or low curb.
- Small street at the probe stop's end: "Bau nicht möglich"; medium/large streets connect. The boulevard itself connects to all street types (incl. small).
- Edge addons align the model's **x axis** with the street (hedge and barrier models are long in x). Vanilla station curb `.../modular_street_station/models/era_c/border_straight_1m.mdl` is long in y (1 m x 0.24 m x 0.14 m), so we wrap its mesh (`.../era_c/msh/border_straight_1m_lod0.msh`, material `.../models/shared/mat/streetstation_perron_border.mtl`) in our own `tb_curb_1m.mdl` turned 90°.

## 15. M1 probe test 6 (2026-12-02): curb had no texture
stdout.txt at load: `tram_boulevard::/infrastructure/edge_addons/tb_curb_1m.mdl was removed because the following resources were missing: tram_boulevard::/stations/.../border_straight_1m_lod0.msh, tram_boulevard::/stations/.../streetstation_perron_border.mtl`.
→ In a mod's `.mdl`, a path starting with `/` resolves **inside the mod**. Base-game meshes and materials must be written `::/stations/...`. The game replaces a model with missing resources by a placeholder without texture.
Curb sat on the lane line at 7 m → moved to 6.55 m from the centre and doubled in width (mesh scaled x2 across in the wrapper).

## 16. M1 final test (2026-12-02)
- Menus, connections (vanilla large, large with tram, small street), station, lines: all work. Log clean.
- Loading a save that contains a construction whose `.con` file no longer exists (renamed `probe_stop.con`) does not crash: the game logs `Replacing construction ... with placeholder ::/placeholders/generic.con`. Street templates that disappear were not checked.
- Curb (`tb_curb_1m.mdl`) now textured, but **still too narrow**, and on slopes each 1 m piece stays **horizontal**, so it looks like steps. Edge addon models do not follow the street's incline here.

## 17. Existing mods with similar features (research 2026-12-17)
mod.io pages render with JavaScript (fetch returns only the title), and web search indexes little TF3 mod content, so this relies on search snippets and installed mods (read only).
- **Street Lab** (`hary_street_lab`, mod.io 6505795, rev 20, installed). "3 Bus Boulevard 4+2" with option Tram = Yes is the closest match to the island station:
  - a fixed 120 m construction between two vanilla **medium tram streets** (`town_new_medium_tram_electrified`);
  - the bus/tram lanes swing to the centre (paths ±2 m), car lanes swing out (±10 / ±14 m);
  - 50 m waiting islands at ±4.65 m between the tram and car lanes, boarding on the right; one terminal per direction for BUS/TRAM/ELECTRIC_TRAM;
  - its own road/track mesh (`tram/bus_boulevard/road_tram.mdl`) plus vanilla tram poles; from 1980.
  - Only parameter is tram yes/no: no length, era or street-size options, no placement into an existing street, no crossover.
  - Also "1 Bus Island with Outer Through Lanes" (prototype, from 2000).
- **Bus And Truck Bay** (`deadeye_tpf3_bus_bay`, installed): curbside bus/truck bays as street types and an upgrade tool; no central tram lanes or islands. Has a junction taper tool (useful idea for S's lane-end transition).
- **Zurich Bellevue Tram Station** (`etienne_tram_bellevue_gare`, installed): a specific modular square station, not a street stop.
- Not installed, could not be checked (pages unreadable). Should be checked in the in-game Mod Hub:
  - **Better Road Tools**: per search snippet "adds lanes and islands to existing roads", one use "separate bus or tram line". Possible overlap with the boulevard.
  - **Ultimate Light Rail**: per snippet, configurable platforms incl. island platforms and a "Tram Road Station" add-on. Possible overlap with the station.
- Others found, no overlap: Roads Plus (tram-only roads), Road Tunnel Approach (tunnels), Underground Tram Turnaround (loop for the underground stop), Teardrop End Station (terminus).
- **No mod found that offers a buildable boulevard street type with central tram lanes separated from the car lanes.**

## 18. Round-1 research for Luca's Tram Stops (2026-12-17)
- **Street Lab in game (user screenshots):** island stops with their own built-in 4-lane street at both ends, painted crosswalks, lane arrows, blue bus lanes and a green median, all from its own road meshes. No 6-lane version.
- **Light rail mod (user screenshot, "Light Rail Plus" or "Ultimate Light Rail"):** off-street tram station with side platforms, a fenced track and a scissors crossover. An off-street terminus with a crossover therefore already exists.
- **Tram reversing:** vehicle config has `reversible` (`api/tealdef/api/engine.d.tl`, `TransportVehicle.Config.reversible`). Vanilla tram models set `reversible = true` for double-ended trams (bombardier_k4000, caf_urbos3, duewag_n8c, changchun3000, moscow_f, car_go_tram, f_tram_univ, closed_pax_wagon) and omit it for single-ended ones (duewag_grossraum, pcc_1643_pittsburgh, halle, atm_4000, ...). A crossover terminus only works for reversible trams; others need a loop.
- **Vanilla tram street cross-sections** (`infrastructure/street/town/*_tram_electrified.street_template.lua`, all from 1940, style `town_new_large.street` except small = `town_new.street`). The tram runs on the outer 5 m lane (offset 0.5 inwards):
  - small: 3 | 5 ‖ 5 | 3
  - medium: 3 | 5 | 4 ‖ 4 | 5 | 3 (24 m)
  - large: 3 | 5 | 4 | 4 ‖ 4 | 4 | 5 | 3 (32 m)
  - old medium from 1910 uses `town_old.street`.
- Vanilla interchanges (`infrastructure/street_construction/street_constructions.script.lua`) build one road from several edge lists of different types that join at coincident nodes. The island stop relies on this for vanilla stub | island section | vanilla stub.

## 19. Round 2 design facts (2026-12-17)
- **Reversing (user):** in TF3, trams that cannot drive backwards are turned in place at a reversal, like trains; reversible trams drive back. So a crossover works for all trams. Our stopping lanes are bidirectional when a crossover is chosen, otherwise forward-only.
- Vanilla platform pieces exist per era: `.../modular_street_station/models/era_{a,b,c}/pltfrm_r_rep|btm|top.mdl` (eras <1950, <1990, later).
- Benches: `::/assets/stations/street/bench_era_{a,b,c}_rep_1.mdl` (~1.5 m long, origin at one end, depth along +y).
- Fence: harbour railing `::/stations/water/models/safeguard_metal.mdl` (6.25 m along x, 0..1.2 m in y, 1.37 m high). We squeeze it to 25 % depth and 80 % height. Orientation not yet verified in game.
- Painted crosswalk attempt: the island section is split into separate edges at the crossing position, so a node lies there. Unverified whether the engine paints a crosswalk at a node between two edges of the same street.
- Road tools on stops: `isAffectedByToolFn` returns false (tram-track/catenary tools). Effect of the other road tools (decorations, crosswalk tool, bus-lane tool) on construction edges: unknown, test item.

## 20. Round 2 test results and round 3 facts (2026-12-17)
- **"Not buildable" island stops** (reversing "none"/"end", crossings at both ends): the section was split at the crossing, leaving a 3 m edge. The game refuses edges that short. The offline test now rejects edges < 20 m.
- **No painted crosswalk** at a node between two edges of the same street (engine paints none there).
- **Trams did not reverse** on the invisible crossover laneList between the two tram lanes of the stop section (with bidirectional stopping lanes). Together with the existence of the "Underground Tram Turnaround" mod: trams do not reverse on street tram lanes or construction laneLists.
- With vanilla tram-street stubs, the transition of the tracks from the outer lanes to the centre happens at the node and runs under the platform end if the section ends close to the platform. Now: centre-tram stubs (tracks stay at ±2.5 m) and 15 m section margin.
- **Rail stations (vanilla `stations/rail.zip` modular_station.script.lua):** terminals on track edges use `vehicleNode = { -1, n }`, where n = node (entry) index counted over all `edgeLists` in order (`cumsum` of `#edgeList.edges`). `transportModes` = the edge lane's modes. No overlay lanes.
- Vanilla rail tracks (`track/simple|standard|high_speed[_catenary]`) all allow `TRAM_TRACK`/`ELECTRIC_TRAM_TRACK`; min curve radius 40 m.
- **Mesh format** (`.msh` + `.msh.blob`): see `tools/gen_mesh.py`. Counts and offsets are in bytes; float32 attributes; one **uint32** index list per attribute (first guess uint16 was wrong, see §21). Our own crosswalk quad uses vanilla `::/infrastructure/street/shared/mat/new_crosswalk.mtl` (type `PHYS_TRANSPARENT_NRML_MAP`, wrapS REPEAT).
- Construction param `uiType = "ComboBox"` is valid (ConstructionScriptParam types: Button, Slider, ComboBox, IconButton, CheckBox).

## 21. Round 3 crash (2026-12-17): mesh indices are uint32
Selecting the Tram Island Stop crashed the game:
`Configuration error ... Corrupted mesh indices: mesh index out of range. File path: luca_tram_stops::/models/luca_tram_stops/crosswalk_lod0.msh`
(`VerifyMesh`, then "Uncaught exception while in class UI::CSelector" → ungraceful exit). The game loads the models of a construction when it is selected in the menu, so a bad mesh crashes at selection.
Cause: index lists written as uint16. In vanilla meshes, read as uint32, the max index matches the element count exactly (border_straight_1m: normal max 6 / 7 normals, position max 21 / 22). Read as uint16, every second value is 0, which made uint16 look plausible.
Fix: uint32 indices; `tools/gen_mesh.py` verifies a vanilla mesh and every generated mesh with the game's rule before writing.

## 22. Round 3 test results (2026-12-17)
- **Not placeable ("Bau nicht möglich", no log entry):**
  - island stop with 2 tracks per direction except "4 lanes, 1 car lane" (42 m section with 24 m stubs worked; 42 m with the 16 m vanilla small tram stub, and 50-58 m sections, failed);
  - the terminal loop built from street edges with acute junctions (fan/merge);
  - most head terminal variants (street edges fanning out from one node; rail variant).
  Suspected: wide sections next to short (20 m) stubs, and acute street junctions.
- Tram-only island section (tram_new style, `tramTrackType = "NO"`): **no rails drawn**. Two-track sections: the engine drew rails only on the inner tram lanes; the outer 6 m tram lanes looked like car lanes.
- Painted crossings render (own mesh works), but the user wants one crossing in the middle, short zebras only between curb/platform/platform, no fence there.

## 23. How the Ultimate Light Rail mod reverses trams and draws tracks (mrnickert_ultimate_metro, mod.io 6505008, read only, learning)
- `station_turnback_track.lua`: station tracks are **laneLists** with modes `{ "TRAM", "ELECTRIC_TRAM", "TRAM_TRACK", "ELECTRIC_TRAM_TRACK" }`, `forwardOnly = false`, **`needsReservation = true`**. With those, trams reverse at stops like trains. A crossover is a 30 m S-curve laneList between the two tracks (two of them = scissors).
- Rails are drawn as models: vanilla `::/infrastructure/track/shared/single_rail.mdl` (4 m along x, top at z 0.53) placed per step at ±1.435/2 m with z -0.52; plus own paving/rail meshes. Only the approaches are street edges (its own templates with tram_new style and tram + tram-track modes).
- Its terminus: two lanes + crossover before a dead end; approach edge 10 m.
- Vanilla tram track paving material: `::/infrastructure/street/tram/mat/new_medium_tram_paving.mtl` (size 2 x 2 in the tram_new style).

## 24. Round 4 test results (2026-12-17)
- Tram-only island stops show tracks (drawn) and the crossover renders, but the crossover zone (30 m + margins) was far too long; the 2-lane street version showed no crossover rails (drawn rails at z 0.01 are hidden in an asphalt street).
- "Weird pattern" on the drawn track bed: my paving pieces were stretched differently per piece (12 m straights, 3.2 m width on a 4 x 4 m quad), which shows as square patches. On the terminals (no street underneath) the paving did not show at all; only the bare rails were visible ("grass through tracks" - kept as an idea for a later option).
- Two-track islands: the engine merged the second tram lane into the stub's single tram lane with long curves at the nodes, colliding with the platforms; the outer lanes looked like car lanes.
- Tram street tool: the user could remove the tracks of our centre-tram streets but not add them back; adding tracks on the outer lanes should also work and render properly. Not investigated yet.
- Vanilla models use street materials too: `/infrastructure/street/shared/mat/new_tram_track.mtl` (104 vanilla .mdl uses), `/infrastructure/street/tram/mat/new_medium_tram_paving.mtl` (7). The tram track material repeats only along u (wrapS), so our track mesh maps u along the rails.
- Vanilla tram_new (tram-only) look = ground `street_fill.gtex` (gravel_03) + tram track/paving materials. `town_street_fill.gtex` = asphalt_01.
- groundFaces: `{ face = { {x,y,z}, ... }, modes = { { type = "FILL", key = gtex }, { type = "STROKE_OUTER", key = gtex } } }` (texCoords optional).

## 25. Round 5 test results (2026-12-17)
- The "weird pattern" remained: it comes from the paving pieces (`new_medium_tram_paving.mtl` on our 4 x 4 m quad), drawn as lighter squares. Removed; drawn tracks are now only the track-texture strip plus a gravel ground face (`street_fill.gtex`, as vanilla tram_new) where no street lies.
- Tram-only island: the drawn main tracks did not connect to the outgoing tracks. The node between stub and section showed no tracks because the section had `tramTrackType = "NO"`. Now the tram-only section gets the stub's tramTrackType, so the engine draws its main tracks and the node.
- Terminals as one big asphalt ground face looked like a concrete blob; the user wants gravel under the tracks only, plus one paved walk along the crossing.
- 18 m switches for the second track looked kinked; now 30 m.
- **Tram track / bus lane tools** (`gui/construction/tools/tram_track_tool.script.tl`, `bus_lane_tool.script.tl`) are engine actions (ACTION_TRAM_TRACK_TOOL, ACTION_BUS_LANE_TOOL) with "Single Lane / Symmetric". There is no template field for bus/tram twins (only catenaryAdd/Remove). Hypothesis: the engine switches the edge to another template with the same geometry and the changed lane modes. Removing tracks from our centre street probably fell back to vanilla medium (same widths), and adding them back went to the vanilla outer lanes. Test: 76 lane-mode variants of the centre streets (`centre_N_v_<centre>_<outer>[_ne]`), not in the menu.

## 26. Round 6 test results (2026-12-17)
- Patch pattern gone (paving pieces removed). Terminals with gravel strips + paved walk look right; tram-only island tracks connect; 30 m switches look right.
- Zebras covered the engine-drawn rails (our model lies above the street surface; the engine's rails are part of the surface, so they cannot be drawn above our model). Now the zebra leaves out 1.2 m on each side of every track centre.
- **Lane-variant experiment failed:** the vanilla tram track / bus lane tools did not switch our centre streets to the 76 generated variants. The tools' logic is not template matching (or not by our variants). Variants removed. The tools stay unsupported on our streets; the stops themselves ignore them (`isAffectedByToolFn` = false).

## 27. Tram track tool on constructions (vanilla code, 2026-12-17)
- The tool is `ACTION_STREET_BUILDER_UPGRADER` (gui `construction_react_util.tl`): it sets `edgeModifier.tramTrackType` from `tramTrack` (1 = NO, 2 = YES, 3 = ELECTRIC) or `tramOnlyRoadCatenary` (1 = YES, 2 = ELECTRIC).
- Constructions decide through `isAffectedByToolScript` (`isAffectedByToolFn(captureParams, params, conConfigAdd, conConfigRemove)`) and `upgradeScript` (`upgradeFn(captureParams, params, slotId, constructionConfig)` returns the new params; the construction is then rebuilt).
- Vanilla tram depot: affected by everything except bus lanes, takes over only `tramCatenary`, always rebuilds with tracks. Modular terminal: takes over `tramTrack`/`tramCatenary`.
- Round 7 report: with `isAffectedByToolFn = false` the tool could remove tracks on our stops and the adjoining street but not add them back (game breaker). Now our stops follow the depot pattern.
- Vanilla `town_new_medium_tram_electrified` = `town_new_medium` with `TRAM`, `ELECTRIC_TRAM` on the two OUTER car lanes (offset ±0.5), no `simBuildable`. So vanilla trams run at the side.

## 28. TF3 tram track tool is per lane (vanilla gui code, 2026-12-18)
- `ACTION_TRAM_TRACK_TOOL` (gui `construction_react_util.tl`): `StreetEdgeNodeModifier` with `tramTrackType` (ELECTRIC/YES from the catenary choice), `symmetricLanes`, `overrideLaneConfigs = true`. In TF3 every street edge carries its own `laneConfigs` (`BaseEdge.laneConfigs`, api engine.d.tl); the tool rewrites them lane by lane. The street upgrade tool (`ACTION_STREET_BUILDER_UPGRADER`, mode 3) has the "Override Lanes" toggle; there is also `ACTION_LANE_MODIFIER_TOOL`.
- Construction edge lists only take a template + `tramTrackType` (construction_util_serialized `EdgeList`); the construction rebuilds its edges from its params, so per-lane tool changes on a construction's own street pieces cannot persist.
- `constructionutil.addEdges(data, result, type, params, free, snapNodes, freeNodes)`: `free = true` frees all nodes. The vanilla road depot frees only its outer node and still rebuilds its entrance edge (tram depot: `upgradeFn`).

## 29. Grass and ground under constructions (2026-12-18)
- Grass comes from the terrain material: a `.tmat` with a `grass = ...` entry grows 3D grass (grass_*, forest_ground, msy_grnd_*, corn, wheat ...). Gravel (`gravel_03` = `street_fill.gtex`), asphalt (`pedestrian_connection.gtex`, `town_street_fill.gtex`), ballast and paving have none.
- The Tram Terminus (lanes + models only, no street section under it) let the natural terrain's grass clip through platforms and between tracks. Fix: a gravel ground face over the whole footprint, plus `terrainAlignmentLists` `{ type = "EQUAL", faces, optional = false, slopeLow = 0.75, slopeHigh = 2.5 }` like the vanilla tram depot, so the ground is levelled under it.

## 30. Tram catenary models (vanilla, 2026-12-18)
- The street style (`town_new_large.street.lua`) lists `catenary = { pole = "/assets/streets/tram_pole.mdl", poleCrossbar = "/assets/streets/tram_pole_crossbar.mdl", poleDoubleCrossbar = ..., isolator..., junction = ... }` and the wire material `materials.catenary = "/infrastructure/street/shared/mat/tram_cable.mtl"`. Wires themselves are generated by the engine (no wire model).
- `tram_pole_crossbar.mdl` (streets.zip, mesh measured): mast at the origin, 8.5 m high; arm along +y, ends at y 3.13 m at z 5.17-5.23.
- Our drawn tracks get no engine catenary, so the Tram Terminus places these masts on the platform centre lines (3 m from the track) and its own wire mesh (`tramwire.mdl`: 4 m tube, 3 cm, vanilla `tram_cable.mtl`) at z 5.15.
- Round 8 feedback (2026-12-18): our first terminus wires were ~0.6 m higher than the vanilla wire (z 5.15), curved through the air over the switches, and masts were too sparse. Vanilla tram-only tracks: arm masts outside both tracks, wire hangs below the arm on a dropper. Now: contact wire z 4.6, droppers to the arm (z 5.2), straight spans only (one stretched wire model per span), arm masts every <= 18 m, two cross-spans (plain `tram_pole.mdl` at both ends) over the switch area.
- Round 8: the reversing crossover looked harsh: 2.5 m straight track pieces showed corners in curves, and 20 m for a 5 m offset is a ~20 m radius S-bend. Now curves use a 1 m track piece (`tramtrack_1m.mdl`, same texture scale) and XOVER = 25 m (~31 m radius).
- Round 9 (terminus): wires ended in the air past the last mast; side platforms ended in rounded caps at the head platform; the head platform's ends were untextured cut faces (no caps, edge facing away). Now: wires end at a plain mast on the head platform in line with each track; side platforms `openHigh` (no +x cap, run into the head platform); head platform pieces turned 180 deg (edge towards the tracks) with `pltfrm_r_top` / `pltfrm_r_btm` caps; vanilla buffer stop `::/infrastructure/track/standard/bumper_standard.mdl` (bbox x 0..2.6, z from 0.4 = rail height) at each track end, rotated 180 deg and lowered 0.4 m (orientation to be confirmed in game).

## 31. Free nodes decide whether an edge belongs to the construction (2026-12-18)
- An edge list edge whose nodes are ALL in `freeNodes` is released as an ordinary street when the construction is built: bulldozing the stop then leaves it behind (user report after D22, where the single section edge had both nodes free). An edge with one fixed node stays part of the construction (the old 40 m stubs: outer node free, inner node fixed, were removed with the stop).
- Island sections are now two edges joined at a fixed node 0.5 m off the middle (no lane node there; offline test checks it); only the outer ends are snap + free nodes. Each edge >= 20 m, so sections are at least 41 m.
- Correction (same day, user test): with the two-edge split, lines still found no route to the island stops (the terminus worked). The terminus's lanes start at its entry piece's FIXED inner node; the islands' lanes started at FREE snap nodes. Construction laneLists only join the network at nodes the construction owns. Now: one section edge, snapNodes { 0, 1 }, freeNodes {} (fixed snap nodes take player streets like vanilla station track ends). This also keeps the edge in the construction (bulldozed together).
- Second correction (user test, 2026-12-18): fixed snap nodes alone did not help, lines still found no route. In the working stub era the stop's laneLists joined at an inner node between two construction edges; with the stubs gone they joined at the node shared with the player's street, where the engine builds its own transition lanes. Now: three section-template edges, all nodes fixed (outer 20 m tram-only / 40 m with cars | stop | outer), player streets snap to the outer ends, laneLists join at the inner nodes.
- Lines connect now (user test 2026-12-18) with the inner-joint layout. Bus/Tram stop was too long (40 m outer pieces + 14 m margins per end): now all island stops use 3 m beyond the station zone + 20 m outer pieces of the section template; the outer piece holds the lane shift towards the player's street.
- Bus/Tram stop transition (user test 2026-12-18): the engine draws the whole width change at the node with the player's street as one short S-bend (trams brake); the 20 m same-width end piece in front of it was dead space. Now street stops use half-width end pieces (`island_c*_t*_*_x`: tram lane (w + 4) / 2) 30 m long, starting 1 m after the station zone: two half bends 30 m apart. Tram Track stop unchanged (its tracks line up with vanilla tram tracks).
- Bus/Tram stop transition, round 2 (user test 2026-12-18): the half-width 30 m end piece moved one short engine bend (~6-7 m, independent of the width step; no template/style setting controls it) to the platform end and left a long "connected street". User wants a ~3x longer transition right after the platforms and a short connected piece. Now: gap 5 m after the station zone, then two 10 m end pieces (`_x1`, `_x2`: tram/platform lane narrowed in thirds towards a vanilla 4 m lane) = three bends 10 m apart. 10 m pieces are below the 20 m rule of thumb (offline test allows 10 m only for `_x` pieces): if the game refuses or drops them, fall back to longer pieces.
- **Transition length rule (user tests 2026-12-18):** the bend the engine draws for a width change at a node gets longer with the length of the construction edge in front of it: 40 m same-width end piece = one long smooth transition (liked), 20 m = short harsh bend, 10 m stepped pieces = several small bends with straight bits between (rejected). Stepping the width does not help. Now: Bus/Tram stop = section ending 1 m after the station zone + one 40 m end piece of the section template per side; tram-only stop 3 m + 20 m.
- 10 m construction edges next to wide sections built fine (stepped end pieces, 2026-12-18), so the old 20 m rule is relaxed to 10 m (offline test). User then chose end pieces of ~1/3 of 40 m: now 13 m on street stops.
- The tram tool cannot add tracks on the stop's own end pieces (construction edges are rebuilt from params); since the routing fix those pieces sit between the platforms and the player's street, so "tracks on the outer lanes" no longer reach the stop. Shorter end pieces bring the editable street closer.
- Round 10 (2026-12-18): "tracks on the outer lanes of the station" worked only while the section was (wrongly) a released ordinary street. Now an option `lts_outer` on the Bus/Tram stop: section + end pieces get tramTrackType YES/ELECTRIC, which on our templates adds tracks to the outer lanes (findings §§ early probes); the tram tool on the stop switches it (tramTrack 1 = off, 2/3 = on). The blue band the tram tool shows right after the platforms is the inner node where the stop's laneLists join (engine treats it as a junction).
- 3 car lanes passing (46-58 m wide) could not be connected with 13 m end pieces; now 30 m (40 m with 2 tracks).
- Round 11 (2026-12-18): the `lts_outer` option (tramTrackType on the stop's own edges) made the engine lay every tram connection (outer <-> middle, U-turns) at the inner joint where the stop's laneLists attach: a track tangle right after the platforms. Removed. Outer-lane tracks stay on the player's street; trams merge into the middle tracks at the outer joint (the "big joint" the user likes). Rule: never give the stop's own edges outer-lane tracks.
- 3 car lanes passing: 10 m and 13 m own-width ends cannot be connected to a street; 30 m worked; now 20 m (to be confirmed).
- 3 car lanes passing with 20 m ends: connects (user test 2026-12-18). Other variants now 15 m ends.
- Bus/Tram stop with 0 car lanes showed no rails with tramTrackType NO: its bus/tram lanes are the outermost lanes; rails only via tramTrackType (as on the tram-only stop). Fixed 2026-12-18.

## 32. Publishing (in-game uploader, 2026-12-18)
- TF3 uploads mods to mod.io from the in-game Mod Manager (gui `mod_manager_react_util.tl`: ModUploadForm with validation, changelog, terms, public toggle). Cover image = `_metadata/0.png` (required, "No valid cover image found"); further images in `_metadata` are the gallery (png/jpg). Summary max 100 characters; a description is required to upload. Title/summary/description/tags are prefilled from `_metadata/modinfo.json` and editable in the form.
- A failed validation can still be uploaded but goes to a manual review queue and is likely denied: fix validation issues first.
- Upload preparation (user tutorial, 2026-12-18): mods are uploaded from `local\staging_area\<folder>`; `_content.json` = `{"archives": null, "files": [every file under content/, relative, sorted]}` (unlisted files are not loaded); after the first upload the game writes `_metadata/mod.io_fileid.txt` (numeric mod.io mod ID) which links updates to the mod; raise `revision` for updates. Generator: `tools/gen_content_json.py`.

## 33. Pedestrians did not reach the island stops (user test after release, 2026-12-18)
- Symptom: nobody waiting at the Bus/Tram island stops; alighting passengers paid but never appeared on the platform. The only walkway link was the linkable crosswalk ending on the stop's OWN sidewalk. Vanilla linkable lanes (underground stop entrance) link to sidewalks of OTHER streets nearby; on the construction's own edges the link apparently never formed.
- Fix: walkways along both sidewalks from the crosswalk to the inner nodes W/E, ending exactly on the sidewalk lane paths (y = yCurb + 1.65, z 0.15), the same exact-endpoint join at owned nodes that works for the tram lanes. Offline test now requires such a join for every stop with car lanes (it fails the old version).
- Not covered: Bus/Tram stop with 0 car lanes, Tram Track stop and Terminus have no sidewalks of their own and still rely on linkable lanes linking to a nearby street.
- **Correction (user test 2026-12-18): the exact-join walkways of §33 did not help either.** Comparison with the Tram Boulevard station (people waited and boarded there; same 3-piece layout, same linkable crosswalk ending on its own sidewalk): its linkable walkway end was 2.5 m from a joint between street pieces; ours was ~25 m from any joint (crosswalk in the middle), and walkways ending exactly ON the joint land where the engine builds junction geometry. Working hypothesis: linkable person lanes link only to sidewalk lane ends nearby (at joints). Now: linkable walkways from the crosswalk along both sides ending 2.5 m before the inner joints (on the sidewalk); without sidewalks (0 car lanes, tram-only) at ground level 2.5 m before the outer joints; terminus: linkable walkways from the head platform along both outer sides to 2.5 m from the entry joint. Offline test: island stops need a linkable walkway end within 3 m of an edge node.
- Second correction (user test 2026-12-18, freshly placed Bus/Tram stop): linkable walkway ends 2.5 m before the INNER joints (own pieces) were not linked either; alighting passengers only changed platforms. Street Lab `bus_island` (mod.io 6505795, read for learning): no street edge under the stop, 10 m stubs at both ends (outer node free), the whole body as laneLists; all its PERSON lanes are linkable and its sidewalk laneLists end exactly on the stub sidewalk at the stub's inner node (where the edge's sidewalk ENDS). Vanilla linkable lanes link to a DIFFERENT street. Now: walkways run to 1 m before the OUTER joints (player's street). If that fails too, the Street Lab pattern (sidewalk ends at a dead-ending edge) is the remaining option.
- Bus/Tram stop pedestrians confirmed working (user test 2026-12-18) with walkways to 1 m before the joint with the player's street. Terminus walkways changed to the same pattern (to 1 m before the outer joint of its entry piece). Tram-only stops/terminus: the player's tram track has no sidewalks, so they still need a street with sidewalks near their ends (untested).

## 34. Crash: very short vehicle lane piece at a switch (user test 2026-12-18)
- Placing a Bus/Tram stop with 2 tracks per direction crashed the game about a minute later (first vehicle routing through it): `transport_vehicle_util_path_common.cpp:202 AppendUntilEndOfStation: Assertion '(s)>=(1)' failed`. Cause: after shortening the stop ends to 1 m (D27), the stop's track-1 laneList had a 1 m piece between the inner joint and the start of the second-track switch. Fix: 6 m for 2-track street stops (as before). Offline test now rejects vehicle lane pieces shorter than 2.9 m.
- 2-track Bus/Tram stops (26-58 m wide) with 15 m ends could only be connected at an angle, never straight (user test 2026-12-18); the crashes happened at a constrained placement directly between junctions. Now 2-track ends = max(15 m, 45 % of the stop width): 0 / 1 / 2 / 3 car lanes = 15 / 19 / 23 / 27 m. Open question: does the routing crash (§34) still happen with straight connections?

## 35. Left Hand Traffic mod (mod.io 6418096, "left_hand_traffic_1", read for compatibility, 2026-12-18)
- Script mod: flips `forward` of the road lanes of every street template on load (`core.adaptTemplate`), and wraps construction results (`construction_auto.lua`, all namespaces): constructions with a station/depot/industry marker and explicit road laneLists get their road lanes reversed (node pairs swapped, tangents negated, forwardOnly = true) and terminal references remapped. It refuses the WHOLE construction ("mixed road/non-road vehicle lane") when a lane has road modes (CAR/BUS/TRUCK/TRAM/ELECTRIC_TRAM) together with rail modes (TRAM_TRACK, ELECTRIC_TRAM_TRACK, TRAIN...): our rail-like reversing lanes. Person lanes are never touched. No API flag is exposed.
- Our support: `leftHandTraffic()` reads the vanilla `town_new_medium` template from `api.res.streetTemplateRep` (its first car lane is forward = false in RHT, true when the LHT mod flipped it); constructions with rail-like lanes (tram-only stop with crossover, terminus) are mirrored by us (`mirrorResult`: copy, y -> -y for edges/lanes/faces, models T -> Ry T Ry, walkways reversed so platform lanes keep the track on their left). Road-only stops are left to the LHT mod. Log line "[LucasTramStops] left-hand traffic: true/false". Untested in game.
- LHT test 1 (2026-12-18): `api.res` is nil inside updateFn ("attempt to index field 'res'"), so the template-based detection always said RHT; the LHT mod also logs `repository_unavailable` there. It converted the Bus/Tram stop itself (`action=strict_lht road_lane_lists=2 road_edges=4`: lanes AND the stop's street edges reversed) and the stop showed no rails and no overhead wire; it refused the terminus (`mixed road/non-road vehicle lane: ELECTRIC_TRAM_TRACK`). Now: detection by `pcall(require, "left_hand_traffic_1::/lht/config.lua")` (only loadable while that mod is active), and in LHT we mirror EVERY stop ourselves and add an unconnected 3 m rail-like marker lane (y 0, z -1) to stops without rail lanes, so the LHT mod skips them all.
- LHT test 2 (2026-12-18): detection by require works (`left-hand traffic: true`), our mirroring + marker lane makes the LHT mod preserve the stops (`preflight_failed ... TRAM_TRACK`), but still no rails and no overhead wire on the island stops: the LHT mod's load-time rewrite of our street templates (forward flags, `busAndTramRight = false`) stops the engine from drawing rails/catenary on their tram lanes. Now in LHT the island stops draw their own rails (our track strip) along Wo..Eo and, when electrified, wires + arm masts on the platforms + cross-spans near the ends (`result._lhtVisuals`, called by forTraffic before mirroring).
- LHT test 3 (2026-12-18): trams cannot reach the island stops in LHT at all (not only visual). Hypothesis: a lane's `offset` is applied relative to its driving direction, so the LHT mod's `forward` flip moved our 1 m shifted tram paths from 2.5 m to 4.5 m (under the platforms: rails hidden, stop laneLists at 2.5 m no longer joined). Test: generated `island_*_lht` templates with negated road-lane offsets (sidewalks unchanged; 32 files), used by the stops in LHT (forTraffic renames the edge types); own rail/wire drawing removed again. If rails show and trams reach the stop, the hypothesis holds; if not, LHT support is parked (ask the LHT author).
- LHT test 4 (2026-12-18): negated offsets put the lanes in the wrong place (offsets are build-relative after all; hypothesis wrong). New approach (user idea "don't edit me"): the LHT mod skips street templates whose road lanes also carry a rail mode. `_lht` templates are now pre-converted by us (road-lane `forward` flipped, offsets unchanged) and their tram lanes carry TRAM_TRACK / ELECTRIC_TRAM_TRACK (as vanilla rail tracks and our reversing lanes do), so the LHT mod leaves them untouched and does not apply its busAndTramRight/forward rewrite.
- LHT test 5 (2026-12-18): pre-converted `_lht` templates with rail mode in the tram lanes: still no rails on the stop (the LHT log did not show a `street-preserved` line; detailed logs are off, so it is unknown whether that mod really skipped them). LHT support PARKED: `LHT_SUPPORT_ENABLED = false` in stops.script.lua (code, `_lht` templates and offline LHT tests kept); description says "Not compatible with the Left Hand Traffic mod yet". Next step if resumed: ask the LHT author, run with its verbose diagnostics (mod parameter "lht_diagnostics").
- LHT test 6 (2026-12-18): own rails/wire drawn on the mirrored stop with `_lht` templates, but the line reports "Stationen ... konnten nicht verbunden werden: Tramspur fehlt" (no tram connection at the joint with the player's street). LHT support PARKED for good (`LHT_SUPPORT_ENABLED = false`); next attempt only with the LHT mod's verbose diagnostics ("lht_diagnostics" = verbose) and/or input from its author.

## 36. Learning notes for the planned features (mods read for learning only, 2026-12-20)
- **Placing stops onto existing streets:** a GUI script can build one world proposal that removes street segments and adds a construction: `api.cmd.sendCommand(api.cmd.makeWorldBuildProposalCmd(proposal, context, ...))` with `proposal.streetProposal.edgesToRemove / edgesToAdd / nodesToRemove` and `proposal.constructionsToAdd`. Better Road Tools (`mt_road_builder`, mod.io 6527675) cuts a segment exactly (one cubic curve -> two cubic pieces, copies of the old edge's lanes/type/look/owner) and uses `api.engine.system.streetSystem` / `streetConnectorSystem` to read nodes and segments. Plan: a "place into street" tool that cuts the street at both stop ends, removes the piece between and adds the stop construction in the same proposal.
- **Nicer street markings:** Bus And Truck Bay (`deadeye_tpf3_bus_bay`, mod.io 6437728) uses its own street style files (`*.street.lua`) with extra marking materials (arrows, chevrons, stripes) and vanilla materials for the rest, plus an upgrade tool that swaps existing segments to its templates. Our island sections could get an own style variant the same way. Better Road Tools paints markings as constructions placed via a game script (more flexible, more work).
- **Compatibility rule since release:** `tools/check_compat.py` guards files, option keys and option value counts against `tools/compat_baseline.json`.

## 37. Tram tool crash when a stop says "not affected" (2026-12-20)
- Returning `false` from `isAffectedByToolFn` for the tram track tool on a bus-only island stop crashed the game on click: `Assertion 'AreAllNodesEmpty(...)' failed` in `TransportNetworkSystem::EntityToBeRemoved`, `EmergencyCleanupRC() for action class action-trackmodifier`. The track tool then edits the construction's own street edges itself and removes an owned node.
- The bus lane tool is ignored safely (it returns false for all stops, no crash), but for the tram tool the stop must always answer `true` and handle it in `upgradeFn` (bus-only: return the params unchanged).

## 38. Placed constructions are not rebuilt when a save loads (2026-12-20)
- Log of loading the Tyskland save (many of our stops placed): no `[LucasTramStops]` print during loading; the first ones came later from building/editing (`updateFn` runs when a stop is built, previewed, its settings changed, or the tram tool/upgrade applies). So a mod update changes a placed stop only when it is rebuilt that way.
- Consequences: changing a template/script is safe for placed stops until the player rebuilds them; a rebuild with a wider result may be refused if something is in the way. Removing files a placed stop references still breaks saves (check_compat.py). D29's "also for already placed stops" took effect only on rebuild.
