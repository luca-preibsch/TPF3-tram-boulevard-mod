# Luca's Tram Stops & Tram Boulevard — Transport Fever 3 mods

Work in progress. Two related mods for **Transport Fever 3**, for right-hand traffic:

- **Luca's Tram Stops** (`luca_tram_stops_1/`, in development, to be released first): tram and bus stops for ordinary vanilla streets. First type: centre-island stops for medium and large tram streets. The tracks move to the middle and the platforms sit between the tracks and the car lanes, so passengers board on the right in both directions.
- **Tram Boulevard** (prototype): a 38 m town boulevard with two car lanes per direction on the outside and one bus/tram lane per direction in the middle (electric tram track, tracks 5 m apart), separated from the car lanes by a low curb. It comes with the Tram Island Station, an island stop that fits it exactly.

Status: the boulevard and its island stop work in game (trams and buses stop, passengers board). Both are available from 1940: "Tram Boulevard" in the large roads menu, "Tram Island Station" in the road stations menu. The stop is currently placed at the end of a boulevard and the boulevard continued from it; dropping it into an existing street is not possible yet. See [TRAM_BOULEVARD_PLAN.md](TRAM_BOULEVARD_PLAN.md) for the milestones.

## Installing (for testing)

1. Copy the folder `luca_tram_stops_1` and/or `tram_boulevard_1` into your local Transport Fever 3 mods folder:
   `C:\Program Files (x86)\Steam\userdata\<your Steam ID>\3493540\local\mods\`
2. Start the game, enable "Luca's Tram Stops" and/or "Tram Boulevard" in the mod list of a **new** game.

Removing the mod from a save that uses its streets is not supported.

## Repository layout

| Path | Content |
|---|---|
| `luca_tram_stops_1/` | Luca's Tram Stops as the game loads it |
| `tram_boulevard_1/` | Tram Boulevard as the game loads it (`mod.json`, `strings.json`, `_metadata/`, `content/`) |
| `tools/gen_streets.py` | Generates the street templates of both mods (edit this, not the generated files) |
| `tools/check_lua.js` | Lua syntax check (`cd tools && npm install`, then `node tools/check_lua.js <files>`) |
| `notes/findings.md` | What we learned about TF3 modding, with game file paths |
| `notes/decisions.md` | Design decisions and why |
| `CLAUDE.md` | Working notes for AI-assisted development |

All game assets (models, materials, icons) are referenced from the base game, not copied.
