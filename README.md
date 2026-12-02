# Tram Boulevard & Tram Island Station — Transport Fever 3 mods

Work in progress. Two related mods for **Transport Fever 3**, for right-hand traffic:

- **Tram Island Station** (in development, to be released first): a tram and bus stop with island platforms that you build into ordinary streets. Platforms sit between the tram track and the car lanes, so passengers board on the right in both directions.
- **Tram Boulevard** (prototype): a 38 m town boulevard with two car lanes per direction on the outside and one bus/tram lane per direction in the middle (electric tram track, tracks 5 m apart), separated from the car lanes by a low curb. It comes with the Tram Island Station, an island stop that fits it exactly.

Status: the boulevard and its island stop work in game (trams and buses stop, passengers board). Both are available from 1940: "Tram Boulevard" in the large roads menu, "Tram Island Station" in the road stations menu. The stop is currently placed at the end of a boulevard and the boulevard continued from it; dropping it into an existing street is not possible yet. See [TRAM_BOULEVARD_PLAN.md](TRAM_BOULEVARD_PLAN.md) for the milestones.

## Installing (for testing)

1. Copy the folder `tram_boulevard_1` into your local Transport Fever 3 mods folder:
   `C:\Program Files (x86)\Steam\userdata\<your Steam ID>\3493540\local\mods\`
2. Start the game, enable "Tram Boulevard" in the mod list of a **new** game.

Removing the mod from a save that uses its streets is not supported.

## Repository layout

| Path | Content |
|---|---|
| `tram_boulevard_1/` | The mod as the game loads it (`mod.json`, `strings.json`, `_metadata/`, `content/`) |
| `tools/gen_streets.py` | Generates the street templates (edit this, not the generated files) |
| `tools/check_lua.js` | Lua syntax check (`cd tools && npm install`, then `node tools/check_lua.js <files>`) |
| `notes/findings.md` | What we learned about TF3 modding, with game file paths |
| `notes/decisions.md` | Design decisions and why |
| `CLAUDE.md` | Working notes for AI-assisted development |

All game assets (models, materials, icons) are referenced from the base game, not copied.
