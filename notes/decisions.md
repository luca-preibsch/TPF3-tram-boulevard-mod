# Decisions

## D1 (Phase 0, confirmed by user): Mod identity and layout
- `modId = "tram_boulevard"`, local folder `tram_boulevard_1` (the `_1` suffix follows the reference repo; docs say the folder name doesn't matter).
- Source lives in this git repo under `tram_boulevard_1/`. `<user data>\mods\tram_boulevard_1` is a directory junction to it (created 2026-12-01), so the game always reads the working copy.
- Translations via `strings.json` (en, de).
- `severityAdd = "None"`, `severityRemove = "Critical"` (removing a street type from a save breaks its segments).

## D2 (Phase 0): Stop = own construction, not the vanilla stop tool
Vanilla stops are edge objects with only a `left` side flag; no lane can be chosen. The island stop is our own construction (underground-station / Street Lab pattern).

## D3 (M1): Stop body uses laneLists (approach b)
Wiki (modding:constructions:types): "it is currently not possible to select the lane of streets that are defined by edges in the construction for the vehicle node." So terminals cannot sit on our street edges. The stop body is `laneLists` (car, bus/tram, sidewalk, platform, crosswalk lanes) between two boulevard stubs (`edgeLists`).
Open: how to draw the road surface, tram track and catenary in the stop body without custom meshes. To investigate in M2: ground faces + vanilla track/pole models, or a decorative no-traffic edge.

## D4 (M1): Probe first
Probe build with three street variants for the buffer strip:
- A: middle lane with `transportModes = { }`.
- B: tram lane 6.5 m wide with `offset = ±1.5` towards the centre (also tests the sign convention of `offset`).
- C: raised `PERSON` lane (`height = 0.15`).
Plus a probe stop (stub variant selectable). Default choice if A works: A.

Dimensions (all variants, 35 m): sidewalk 4 | car 3.5 | car 3.5 | buffer 3 | tram/bus 3.5 ‖ tram/bus 3.5 | buffer 3 | car 3.5 | car 3.5 | sidewalk 4. Tram/bus lanes allow `BUS, TRAM, ELECTRIC_TRAM` (no trucks). Car lanes allow `CAR, BUS, TRUCK`.
Look: vanilla `town_new_large.street` style for now.

## D5 (M1, after test 1): Buffer strip = wide tram lane with offset (variant B)
Variants A and C crash the engine ("Sidewalk in inner lane", see findings §10) and were deleted. The buffer strip is part of a 6.5 m bus/tram lane whose path is shifted 1.5 m towards the centre. Its look (hatching) must come from the street style/materials, not from a separate lane.

## D6 (M1, after test 2): Stop = boulevard edges through the stop + overlay stopping lanes
The stop's road is three real boulevard edges (20 m stub | stop body | 20 m stub), so the engine draws everything consistently. Each direction gets a stopping laneList lying exactly on the edge's tram lane and joined at the body's end nodes; the terminal sits on that laneList. Platforms are the vanilla 0.3 m platform piece squeezed to 3 m over the outer part of the 6.5 m tram lane. Probe 2 tests: do the edges appear, do vehicles take the overlay lane to stop, do the platform models collide with the construction's own edges.
Placing the stop into an existing road (collision) is an open M2 issue: options are building it at a road end and continuing from there, or a game script that cuts the road (later).

## D7 (M1, after test 3): 36 m cross-section, buffer strip decorated
sidewalk 4 | car 3.5 | car 3.5 | bus/tram 7 ‖ bus/tram 7 | car 3.5 | car 3.5 | sidewalk 4. The 7 m bus/tram lane has its path 2.5 m from the centre (offset 1.0 inwards), so tracks are 5 m apart like vanilla tram_new; its outer 3 m is the buffer strip / platform.
The buffer strip gets a default edge decoration (low hedge, `tb_buffer_hedge.edge`); `tb_buffer_trees.edge` is offered in the road tools for comparison. The stop uses an undecorated twin template (`probe_b_stop`, not in the menu).

## D8 (M1, after test 4): 38 m, vanilla car lanes, trees by default
sidewalk 3 | car 5 (offset 0.5 inwards) | car 4 | bus/tram 7 per side = 38 m. Matches vanilla town_new_large for everything outside the bus/tram lane.
Default buffer decoration = tree row (`tb_buffer_trees.edge`, point-like, works in curves). Hedge kept as option in 3 m pieces. Grass strip = later (custom mesh), user's preferred look.

## D9 (M1, after test 5): Buffer strip = low curb by default
Default decoration is a 1 m low curb (`tb_buffer_curb.edge`, wrapper model `tb_curb_1m.mdl`) along the car side of the buffer strip, 7.12 m from the centre. Trees and hedge stay as options in the road tools.

## D10 (2026-12-02): Side project "Tram Island Stop" as its own mod
The user asked for the island stop as a separate mod for ordinary streets (plan §10, Milestone S): connects to all street sizes, 4- and 6-lane variants, lane-end transition, optional crossover ("Umkehrweiche"), painted crosswalk, furniture. It starts after M2 and reuses its stop construction.

## D11 (2026-12-02): Publish the island stop first
The user wants the side project "Tram Island Stop" (Milestone S) published first, then the full boulevard. Source goes to GitHub (`luca-preibsch/TPF3-tram-boulevard-mod`). Machine-specific paths (Steam ID) live in the ignored `CLAUDE.local.md`.

## D12 (2026-12-02): Milestone 1 final names, era, cost
Street "Tram Boulevard" (de "Tram-Boulevard"), file `tram_boulevard.street_template.lua`, from 1940, cost 700, maintenance 110 (may change), large roads menu order 375. Station "Tram Island Station" (de "Tram-Inselstation"), `tram_island_station.con.lua`, from 1940, shelter `small_mid` before 1980 and `small_new` from 1980. The side project takes the same name (modId `tram_island_station`).

## D13 (2026-12-17): Luca's Tram Stops, round 1
- Mod name "Luca's Tram Stops" (`luca_tram_stops`), separate folder `luca_tram_stops_1`, own copies of our code and templates (no dependency on the boulevard mod).
- Centre-island stops for large and medium vanilla tram streets: 20 m vanilla tram stubs (`town_new_*_tram_electrified`, `tramTrackType = "ELECTRIC"`) | island section (generated `island_large` 38 m / `island_medium` 30 m, same 7 m bus/tram lane and 3 m platform as the boulevard) | stubs.
- One shared `island.script.lua`, size passed via `updateScript.params.size`; two menu entries in `road_buildings`.
- Terminus with crossover moved to last (off-street version exists, only reversible trams can use it).

## D14 (2026-12-17): Round 2 scope
- Reversing crossover offered for all trams (user: non-reversible trams are turned in place by the game).
- Side stop = layout b (tracks beside the street), plus a "Street with side tram" type; experimental because its lanes are not grouped by direction.
- Kap and centre platform dropped (user).
- One menu entry per stop type with options; all logic in one `stops.script.lua`; offline test harness `tools/test_stops.js`.

## D15 (2026-12-17): Round 3
- Island stop layouts and centre-tram streets as in plan §13 update; tram-only layout styled as vanilla tram track.
- Reversing only on rail-type track; first proved via the head terminal's rail variant.
- Own meshes are allowed (generated by tools/gen_mesh.py), still no copied game assets.

## D16 (2026-12-17): Round 4 - rail-like lanes and drawn tracks
- Reversing: island stop crossover = scissors of rail-like laneLists (tram + tram-track modes, bidirectional, needsReservation) with drawn rails; with reversing the inner stops serve trams only.
- Terminal loop and head terminal: only the entry is a street edge (vanilla tram_new); everything inside is laneLists with drawn rails and track bed (no street junctions). Head terminal stop tracks are rail-like so trams reverse at the platform; the rail-track variant is dropped (user: not all trams run on real rails).
- Island: one crossing in the middle with short zebras, no fence there, shelter beside it; stubs 40 m; we draw rails where the engine does not (tram-only section, second track) and a track bed when buses are off.
- Drawn visuals: rails stretched up to 12 m on straights, 2.5 m steps in curves (model count).

## D17 (2026-12-17): Round 5
- Two island menu entries: "Tram Island Stop" (streets with cars: layout, tracks, buses, electrification, length) and "Tram-only Island Stop" (tracks, reversing crossover, electrification, length). Reversing only on tram-only.
- Island sections have ONE tram lane per direction (7 m, or 13 m with two tracks). The second track is our own lane with 18 m switches, straight along the platform, drawn by us. Crossovers (20 m) start right at the platform end or after the switches.
- Drawn tracks: vanilla tram track texture on our 4 x 2 m strip (u along the rails) + 4 x 4 m paving piece, fixed piece length 4 m (no cross stretching); terminals get an asphalt ground face.
- Electrification option everywhere: non-electric templates (suffix _ne), stub tramTrackType "YES", lane modes without ELECTRIC_*. Centre streets have catenaryAdd/catenaryRemove twins.
- Terminal loop: straight return track on the far side, half circle at the end, forecourt between, crossing over the return track. Head terminal: head platform joins the platform ends.

## D18 (2026-12-17): Round 6
- No paving pieces; drawn tracks = vanilla tram track texture strip + gravel ground strip (terminals) / section surface (island).
- Tram-only island sections use the stub's tramTrackType (engine draws main tracks); end pieces 20 m for tram-only stops and terminals.
- Second-track switches 30 m.
- Experiment: lane-mode variants of the centre streets so the vanilla tram/bus tools can switch to them.

## D19. Stops react to the tram tool like the vanilla tram depot
The tram track / catenary tool rebuilds our stops (`upgradeFn`). Removing tracks is ignored (a tram stop always keeps its tracks); "with/without catenary" switches the Electrified option. Bus lane tool: still ignored. Why: ignoring the tool let it strip tracks that could not be restored; making the stop non-street is impossible because the stubs must be street edges to connect to the player's streets.

## D20. Connecting street option on the Tram & Bus Island Stop
Option "Connecting street": tram in the middle (our centre street, now always the tram-only variant: no bus lane on the stubs, user wish) / tram at the side (vanilla town_new_medium/large with tramTrackType: vanilla puts trams on the outer lanes; the tram tool works on these streets) / no tram (same vanilla street, tracks NO). On a stop with a vanilla connection the tram tool switches side <-> none. The 2-lane layout uses town_new_small + tramTrackType for all three (middle = side there). Open question for the test: do trams on the outer lanes and buses from the car lanes reach the stop's centre lanes across the node?

## D21. Terminal loop parked (2026-12-18)
The user doesn't fully like the Tram Terminal Loop yet: kept, but removed from the mod. Only its `.con.lua` moved to `parked/`; `terminalFn`, its strings and the offline test stay, so it can come back by moving the file back.

## D22. Island stops have no own street ends; car lanes passing 0-3 (2026-12-18)
Replaces D20 ("Connecting street" option). Update: the section has outer pieces of its own template again (see findings §31), so the lanes join at inner nodes. The user requires that the tram track tool works lane by lane on the streets around a stop. Construction edges can't keep per-lane tool changes (findings §28), so both island stops now consist of the section edge only, with snap nodes at both ends: the player's own streets connect directly and are fully editable with the tram tool (tracks in the middle, at the side, or none). The Tram & Bus stop's layout list (street size + passing lanes) collapsed into "Car lanes passing per direction: 0/1/2/3", since the street size is now the player's street. New sections `island_c0_t{1,2}_bus[_ne]` (town look) for 0 car lanes with buses; 0 car lanes without buses uses the tram-look `island_c0_t*`. Sections with car lanes keep the 15 m margin so lane shifts at the ends stay clear of the platforms. Head terminal keeps its 20 m tram-only entry piece (lanes need an edge node to start from).

## D23. Vanilla-like prices, icons tool (2026-12-18)
Prices follow the vanilla Two-Sided Road Stop (60000, maintenance 10000 = 30000 / 5000 per side): 30000 per stop (terminal), a crossover like one stop, maintenance = cost / 6 (vanilla ratio). Menus show `description.attributes` cost / maintenance ranges like vanilla. Icons: `tools/make_icons.py` (Pillow) turns screenshots in `art/` into 120x75 + @2x icons and 720x405 + @2x previews (vanilla sizes: small_new_twosided.tga 120x75 RGBA, preview 720x405) and points the .con files at them (relative names, as vanilla).

## D24. Final names (2026-12-18)
Vanilla wording ("Road Stop", "Bus/Tram Station", "Tram Tracks"): **Bus/Tram Island Stop** (Bus-/Tram-Inselhaltestelle), **Tram Track Island Stop with Reversing** (Tramgleis-Inselhaltestelle mit Wendemöglichkeit; user wanted the reversing in the name), **Tram Terminus** (Tram-Endhaltestelle). Descriptions keep the "Luca's Tram Stops:" prefix.

## D25. Bus/Tram stop: one crossing right after the platforms, then a normal street piece (2026-12-18)
User wants: tram tracks possible on the stop's outer lanes (via tool), ONE crossing shortly after the platforms (not too short) carrying all tram connections between the lanes, then a short plain street piece. Layout per side: section | crossing at the inner joint (6 m after the station zone) | 30 m end piece of a NORMAL street (our centre_4/6_tram for "middle", vanilla town_new_medium/large + tramTrackType for "middle + outer lanes", town_new_small for 0 car lanes) | player's street (continues without a second joint). Option `lts_conn` (middle / middle + outer lanes); with outer lanes the section gets tramTrackType too, so trams can pass outside the platforms. The tram tool on the stop switches it (add = outer, remove = middle). Replaces D20/D22 end-piece variants; end pieces 30 m (40 m for 3 car lanes + 2 tracks) because the crossing grows with the length of the adjacent pieces.

## D26. Bus/Tram stop as released streets, lanes joined at inner nodes (experiment, 2026-12-18)
Replaces D25. The user requires the vanilla tram tool on EVERY lane (station outer lanes and the connecting pieces). That only worked while the section was a released ordinary street (all nodes free, D22), but then lines found no route and the street stayed when bulldozing. The routing failure had two possible causes that were never tested separately: (a) lanes joined at FREE nodes, (b) lanes joined at the node SHARED with the player's street (proven to fail even with fixed nodes). Now: all pieces released (free nodes), lanes join at the inner nodes between section and 13 m end piece (rules out b). If lines find the stop, (a) was not the cause and everything works; side effect stays: the street remains when the stop is bulldozed. If not, (a) is real and tool-on-every-lane and routing exclude each other in a construction.

## D27. Final island layout: one owned station, own-width ends, tool only on the player's street (2026-12-18)
D26 result: with released pieces the tool worked on every lane, but lines did NOT find the stop. So stop lanes need nodes owned by the construction, and owned edges cannot take per-lane tool changes: both together are impossible in a construction. User decision: the station is fixed (one construction, bulldozed together, lines work) and brings no separate connecting street; the player's street makes the crossing at the station end. Layout per side: section ends 1 m after the station zone (inner joint for the stop's lanes) + 10 m of the SAME template (looks like the station; 30 / 40 m for 3 car lanes passing). The tram tool on the station keeps all tracks and only switches the overhead wire (outer-lane tracks on the station's own edges cause the junction tangle at the inner joint). On the player's street the tool works on every lane; outer tracks merge into the middle at the crossing with the station.

## D28. Display name "KITRIK's Tram Stops" (2026-12-18)
User decision before the first upload: the mod is shown as "KITRIK's Tram Stops" (mod.io / modinfo name, prefix of all stop and street descriptions, en + de). modId `luca_tram_stops`, folder and internal resource paths stay unchanged (invisible to players; changing them would break the staging link and existing saves).

## D29. 2 tracks per direction switched off for release (2026-12-18)
Every Bus/Tram stop with 2 tracks per direction crashed the game about a minute after placing, as soon as vehicles routed through it (`AppendUntilEndOfStation`, findings §34), with angled and with straight connections, also after the 1 m lane piece fix. Likely cause: branching street-type laneLists (switches) inside a station; the Ultimate Light Rail mod builds branching station tracks only from rail-like lanes. For release: `TWO_TRACKS_ENABLED = false` in stops.script.lua forces 1 track (also for already placed stops, so saves stop crashing), the "Tracks per direction" option is removed from both island stops, descriptions and maintenance ranges updated. Later: rebuild the second track from rail-like lanes (buses then only on track 1), test on a separate map.

## D30. Bus-only mode for the Bus/Tram Island Stop (user request 2026-12-20)
Update (same day, user): one 3-way option "Vehicles" on the existing key `lts_bus` (1 buses and trams = old "Buses: Yes", 2 trams only = old "No", 3 buses only = new), so placed stops keep their meaning; the separate "Trams" option was never released and is removed. Buses only: section templates `island_c{0..3}_t1_busonly` (middle lanes BUS only: no rails, no overhead wire, still a bus lane), stop lanes and terminals with `{ "BUS" }`, buses forced on, 1 track, crosswalk paint without rail gaps. Offline test: 32 bus-only combinations, no tram mode in any lane or terminal; all 373 previous variants compared identical to the version before.

## D31. Switch-free 2 tracks per direction (user idea 2026-12-20, released in revision 5)
Suspected cause of the D29 routing crash: switches inside the station (track 2 split off track 1's stop laneList). User idea: no switches in the station; both tracks run straight through it and the engine merges them with the player's street at the outer joint. Built for the Bus/Tram Island Stop only: templates `island_c{0..3}_t2s_*` with TWO tram lanes per direction (track 1: 7 m lane, path 2.5 m; track 2: 6 m lane, path 8.5 m), stop laneLists for both tracks straight from inner node W to E (like track 1 always was), no drawn switches, ends 45 % of the width as before. New option key `lts_ntracks` ("Tracks per direction" 1/2, default 1) at the end of the params; the old `lts_tracks` key of revisions 1-2 stays ignored so placed stops keep 1 track. Buses only: always 1 track. All 439 existing variants compared identical (full result dump). Must be tested on a separate map (crash came ~1 min after vehicles routed through). If it fails: remove the option and the t2s templates BEFORE any upload (never released, so removing them is save-safe; do not `check_compat.py --update` before release).
Result (user test 2026-12-20, separate map): works, no routing crash with trams running through; the engine joins the second track to the player's street at the outer joint. So the D29 crash came from the switches inside the station. Released in revision 5 (only the 1-car-lane variant was in the test log; the others share the same code and passed the offline test).

## D32. Sidewalk along stops without car lanes (user wish 2026-12-20, PLANNED, not started)
Stops with 0 car lanes (Bus/Tram stop with 0 cars, Tram Track Island Stop) have no visible walkway beside the outer platforms: the linkable person lanes run at ground level on the bare gravel/grass edge (user screenshot, 2-track 0-car stop). Wanted: a real sidewalk with curb along both sides, connected to the platforms and to the crossing. Idea: a sidewalk lane as the outermost lane of the section templates (allowed: only the two outermost lanes may be PERSON, height 0.15, like the car-lane variants), walkways moved onto it. Save compatibility: changing the existing c0 templates makes placed stops wider (collisions, terrain) -> use NEW templates and a new option key (e.g. "Sidewalks"), with missing key = no sidewalk so placed stops stay as they are; check whether the game fills a missing key with defaultIndex when a stop is reopened before relying on that. Update (findings §38): placed stops are not rebuilt on load, only when the player changes them, so the sidewalk can also become the standard of the existing c0 templates without an option (a rebuilt stop gets wider; the game may refuse that if something is in the way). User decides.
