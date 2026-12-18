# KITRIK's Tram Stops & Tram Boulevard — Transport Fever 3 mods

Two related mods for **Transport Fever 3** (right-hand traffic):

- **KITRIK's Tram Stops** (`luca_tram_stops_1/`, released): tram and bus stops for ordinary streets, the way they look in real cities. The tracks run in the middle of the street and passengers wait on island platforms between the tracks and the car lanes.
  - **Bus/Tram Island Stop**: 0 to 3 car lanes passing per side, buses optional.
  - **Tram Track Island Stop with Reversing**: on tram-only tracks, optional crossover so trams can reverse.
  - **Tram Terminus**: end of a line without a turning loop, 1 to 4 stop tracks ending at a head platform.

  Get it on mod.io: https://mod.io/g/transportfever3/m/kitriks-tram-stops
- **Tram Boulevard** (`tram_boulevard_1/`, prototype, not released): a 38 m town boulevard with a bus/tram lane per direction in the middle, plus a matching island station.

Known limitations of KITRIK's Tram Stops: stops snap only to street ends (placing them onto an existing street is not supported yet), 2 tracks per direction are switched off for now, and the Left Hand Traffic mod is not supported yet. See [TRAM_BOULEVARD_PLAN.md](TRAM_BOULEVARD_PLAN.md) for the plans.

## Installing

Players: subscribe on mod.io (link above) and enable the mod in a new or existing game.

Developers: link or copy `luca_tram_stops_1` into `...\Steam\userdata\<your Steam ID>\3493540\local\staging_area\` (or `local\mods\`, but never both: duplicate mod id), then restart the game.

## Repository layout

| Path | Content |
|---|---|
| `luca_tram_stops_1/` | KITRIK's Tram Stops as the game loads it (internal mod id `luca_tram_stops`) |
| `tram_boulevard_1/` | Tram Boulevard as the game loads it |
| `tools/gen_streets.py` | Generates the street templates of both mods (edit this, not the generated files) |
| `tools/gen_mesh.py` | Generates the mod's own meshes (track strip, crosswalk, overhead wire) |
| `tools/test_stops.js`, `tools/test_stops.lua` | Offline test of every stop option combination (`cd tools && npm install` once) |
| `tools/check_lua.js`, `tools/check_resources.py` | Lua syntax check, check that every referenced resource exists |
| `tools/make_icons.py`, `tools/gen_content_json.py` | Menu icons from screenshots, `_content.json` for mod.io uploads |
| `notes/findings.md`, `notes/decisions.md` | What we learned about TF3 modding (with game file paths) and the design decisions |
| `CLAUDE.md` | Working notes for AI-assisted development |

## License

Copyright (C) 2026 luca-preibsch (KITRIK)

This project is free software: you can redistribute it and/or modify it under the terms of the **GNU General Public License version 3** (or, at your option, any later version), see [LICENSE](LICENSE). In short: you may use, change and republish it, but you must credit the original, publish your full source and keep it under the GPL.

The license covers this repository's own work only. Models, textures, materials and other assets of Transport Fever 3 belong to Urban Games; this mod references them by path and does not include them. Other mods mentioned in the notes (Ultimate Light Rail, Street Lab, Left Hand Traffic) were studied for learning; none of their code is included.

This mod was implemented with the help of an AI coding assistant.
