# Decisions

## D1 (Phase 0): Mod identity and layout — proposed
- `modId = "tram_boulevard"`, local folder `tram_boulevard_1` (the `_1` suffix follows the reference repo; docs say the folder name doesn't matter, so verify on first load).
- Source lives in this git repo under `tram_boulevard_1/`; deploy to `<user data>\mods\tram_boulevard_1` with a directory junction, so the game always reads the working copy.
- Translations via `strings.json` (en, de).
- `severityAdd = "None"`, `severityRemove = "Critical"` (removing a street type from a save breaks its segments).

## D2 (Phase 0): Stop = own construction, not the vanilla stop tool
Vanilla stops are edge objects with only a `left` side flag; no lane can be chosen. The island stop will be our own construction (underground-station / Street Lab pattern): street edges + `laneLists` + `station.terminals`.

## D3 (Phase 0): Open choices settled by a probe before Milestone 1
Two things can't be settled from files alone, so the first build is a small probe mod (Milestone 1, step 1):
1. **Buffer strip**: (A) a middle lane with `transportModes = { }`, (B) a wider bus/tram lane with `offset` pushing the path inwards, (C) a raised PERSON lane (`height = 0.15`) as a permanent curb. Default if A works: A.
2. **Stop section rendering**: (a) a "stop variant" street template drawn by the engine, terminals referring to edge lanes (`-1` index, a wiki claim with no vanilla example); or (b) `laneLists` for the stop body, with the road surface drawn by vanilla models or ground textures (Street Lab ships its own meshes, which we want to avoid).
