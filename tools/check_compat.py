"""Save-game compatibility guard for KITRIK's Tram Stops (released mod: placed stops live in players' saves).

Run from the repo root before every upload:   python tools/check_compat.py
Record a new baseline (only after a release):  python tools/check_compat.py --update

Fails (exit 1) if, compared with tools/compat_baseline.json:
- the modId changed,
- a file under content/ was removed (street templates, models, constructions used by placed stops),
- a construction parameter key was removed, or a parameter lost values (stored indices would change meaning).
New files, new parameters and new values at the END of a parameter are fine.
"""
import json
import os
import re
import sys

MOD = "luca_tram_stops_1"
BASELINE = os.path.join("tools", "compat_baseline.json")


def snapshot():
    files = []
    for root, _, names in os.walk(os.path.join(MOD, "content")):
        for n in names:
            files.append(os.path.relpath(os.path.join(root, n), MOD).replace(os.sep, "/"))
    params = {}
    stations = os.path.join(MOD, "content", "stations", "luca_tram_stops")
    for f in sorted(os.listdir(stations)):
        if f.endswith(".con.lua"):
            s = open(os.path.join(stations, f), encoding="utf-8").read()
            for key, values in re.findall(r'key = "([a-z_]+)",\s*name = [^\n]*\n\s*(?:--[^\n]*\n\s*)*values = \{([^}]*)\}', s):
                params[f + ":" + key] = len([v for v in values.split(",") if v.strip()])
    mod_id = json.load(open(os.path.join(MOD, "mod.json"), encoding="utf-8"))["modId"]
    return {"modId": mod_id, "files": sorted(files), "params": params}


def main():
    now = snapshot()
    if "--update" in sys.argv:
        json.dump(now, open(BASELINE, "w", encoding="utf-8", newline="\n"), indent=2)
        print("baseline written: %d files, %d parameters" % (len(now["files"]), len(now["params"])))
        return 0
    base = json.load(open(BASELINE, encoding="utf-8"))
    problems = []
    if now["modId"] != base["modId"]:
        problems.append("modId changed: %s -> %s" % (base["modId"], now["modId"]))
    for f in sorted(set(base["files"]) - set(now["files"])):
        problems.append("file removed: " + f)
    for key, count in base["params"].items():
        if key not in now["params"]:
            problems.append("parameter removed: " + key)
        elif now["params"][key] < count:
            problems.append("parameter lost values: %s (%d -> %d)" % (key, count, now["params"][key]))
    for p in problems:
        print("INCOMPATIBLE: " + p)
    print("%d compatibility problems (%d files, %d parameters checked)" % (len(problems), len(base["files"]), len(base["params"])))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
