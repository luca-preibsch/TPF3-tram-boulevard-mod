# KITRIK's Tram Stops

**Island tram and bus stops for Transport Fever 3**, the way they look in real cities: the tracks run in the middle of the street and passengers wait on island platforms between the tracks and the car lanes.

![A Bus/Tram Island Stop in a town street](luca_tram_stops_1/_metadata/0.jpg)

**Download:** [KITRIK's Tram Stops on mod.io](https://mod.io/g/transportfever3/m/kitriks-tram-stops), or subscribe in the game's mod browser.

## The stops

| Bus/Tram Island Stop | Tram Track Island Stop with Reversing | Tram Terminus |
|---|---|---|
| ![Bus/Tram Island Stop](luca_tram_stops_1/_metadata/4.jpg) | ![Tram Track Island Stop with Reversing](luca_tram_stops_1/_metadata/6.jpg) | ![Tram Terminus](luca_tram_stops_1/_metadata/2.jpg) |
| For streets with the tram in the middle. 0 to 3 car lanes pass the stop on each side, 1 or 2 tracks per direction. Buses and trams, trams only or buses only. | Island stop on tram-only tracks, with an optional crossover at one or both ends so trams can reverse there. | End of a tram line without a turning loop: 1 to 4 stop tracks ending at a head platform with buffer stops. Trams reverse there. |

**All stops:**
- platform length 30 to 75 m
- with or without overhead wire (the game's tram track tool on the stop switches it)
- platforms, shelters and benches matching the era
- vanilla-style prices

You find them in the road station menu.

## Good to know

- **Connecting streets:** connect any street to a stop and lay its tram tracks on the lanes you like with the tram track tool; the tracks lead into the middle at the stop.
- **Placing into an existing street is not supported yet:** the game only lets these stops snap to the end of a street. To build one into an existing street, bulldoze a piece of the street about as long as the stop, place the stop into the gap and reconnect the other end.
- **Passengers walk on sidewalks:** build the tram-only stops close to a street with sidewalks.
- **No other mods needed.** The mod uses vanilla models and textures plus a few own meshes.

## Mod compatibility

Tested and working together:
[Ultimate Light Rail](https://mod.io/g/transportfever3/m/ultimate-light-rail),
[Street Lab](https://mod.io/g/transportfever3/m/street-lab),
[Roads Plus](https://mod.io/g/transportfever3/m/roads-plus),
[Bus And Truck Bay](https://mod.io/g/transportfever3/m/bus-and-truck-bay),
[Zurich Bellevue Tram Station (modular)](https://mod.io/g/transportfever3/m/zurich-bellevue-tram-station-modular),
[Elevated Stations](https://mod.io/g/transportfever3/m/elevated-stations),
[Underground Railway Station](https://mod.io/g/transportfever3/m/underground-railway-station),
[Railway Underpass](https://mod.io/g/transportfever3/m/eisenbahn-unterfhrung2).

Not working yet: [Left Hand Traffic](https://mod.io/g/transportfever3/m/left-hand-traffic1). Trams cannot reach the stops in left-hand traffic.

## Planned

- Placing stops directly onto existing streets
- Left-hand traffic support
- Connecting highways directly to the island stops
- A sidewalk with curb along the stops without car lanes

Bug reports and ideas are welcome: open an issue here or comment on the mod.io page.

## For modders

The whole mod is plain Lua and data, built with a few helper tools. Everything the game loads is in `luca_tram_stops_1/` (internal mod id `luca_tram_stops`).

| Path | Content |
|---|---|
| `luca_tram_stops_1/content/stations/luca_tram_stops/stops.script.lua` | All stop logic: street pieces, lanes, platforms, terminals, overhead wire |
| `luca_tram_stops_1/content/stations/luca_tram_stops/*.con.lua` | The three stop constructions and their options |
| `tools/gen_streets.py` | Generates the street templates (edit this, not the generated files) |
| `tools/gen_mesh.py` | Generates the mod's own meshes (track strip, crosswalk, overhead wire) |
| `tools/test_stops.js`, `tools/test_stops.lua` | Offline test of every stop option combination in a Lua VM |
| `tools/check_lua.js`, `tools/check_resources.py` | Lua syntax check; check that every referenced model and street exists |
| `tools/make_icons.py`, `tools/gen_content_json.py` | Menu icons from screenshots; `_content.json` for mod.io uploads |
| `notes/findings.md`, `notes/decisions.md` | What I learned about TF3 modding (with game file paths) and the design decisions |

Quick start:

```sh
cd tools && npm install && cd ..
python tools/gen_streets.py          # regenerate street templates
node tools/test_stops.js > out.txt   # offline test of all stop variants
python tools/check_resources.py < out.txt
```

To try your changes in game, link or copy `luca_tram_stops_1` into `...\Steam\userdata\<your Steam ID>\3493540\local\mods\` (or `local\staging_area\` for mod.io uploads, never both) and restart the game.

This repository also contains **Tram Boulevard** (`tram_boulevard_1/`), an unreleased prototype of a 38 m town boulevard with a bus/tram lane per direction and a matching island station.

## License

Copyright (C) 2026 luca-preibsch (KITRIK)

This project is free software under the **GNU General Public License v3.0** (or, at your option, any later version), see [LICENSE](LICENSE). You may use, change and republish it, but you must credit the original, publish your full source and keep it under the GPL.

The license covers this repository's own work only. Models, textures, materials and other assets of Transport Fever 3 belong to Urban Games; the mod references them by path and does not include them. Other mods mentioned in the notes (Ultimate Light Rail, Street Lab, Left Hand Traffic) were studied for learning; none of their code is included.

This mod was implemented with the help of an AI coding assistant.
