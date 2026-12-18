"""Write <mod>/_content.json: the list of every file under <mod>/content (unlisted files are not loaded
by the game when the mod comes from the staging area / mod.io).

Run from the repo root before every upload:  python tools/gen_content_json.py [mod_folder ...]
(default: luca_tram_stops_1). Format as in published mods: {"archives": null, "files": [...]},
paths relative to content/ with forward slashes.
"""
import json
import os
import sys


def write_content_json(mod):
    content = os.path.join(mod, "content")
    files = []
    for root, _, names in os.walk(content):
        for name in names:
            files.append(os.path.relpath(os.path.join(root, name), content).replace(os.sep, "/"))
    files.sort()
    with open(os.path.join(mod, "_content.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"archives": None, "files": files}, f, indent=4)
        f.write("\n")
    print("%s/_content.json: %d files" % (mod, len(files)))


if __name__ == "__main__":
    for mod in sys.argv[1:] or ["luca_tram_stops_1"]:
        write_content_json(mod)
