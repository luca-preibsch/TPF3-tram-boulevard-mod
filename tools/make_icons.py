"""Turn in-game screenshots into the menu icons and preview pictures of Luca's Tram Stops.

Run from the repo root:  python tools/make_icons.py      (needs Pillow: pip install pillow)

Put screenshots (PNG or JPG, any size, ideally 1920x1080 or more) into art/:
  art/<stop>_icon.png      tight shot for the small toolbar icon (optional; falls back to the preview shot)
  art/<stop>_preview.png   wider shot for the big preview picture
with <stop> = island, island_tram, head_terminal. Keep the stop in the middle of the picture: the
script crops from the centre (icon 16:10, preview 16:9) and scales down. Optional art/crops.json:
{"<stop>_preview": [x0, y0, x1, y1], "<stop>_icon": [...]} crops to that box first.

Output (sizes as the vanilla Two-Sided Road Stop / Tram Depot), next to the .con.lua files:
  <stop>.tga 120x75, <stop>@2x.tga 240x150, <stop>_preview.tga 720x405, <stop>_preview@2x.tga 1440x810
and the .con.lua icon / previewIcon lines are pointed at them (relative names, as vanilla does).
Also writes art/modio_logo.png (1280x720, from island_preview) for the mod.io page.
"""
import os
import re
import sys

try:
    from PIL import Image
except ImportError:
    sys.exit("Pillow missing: run  pip install pillow")

ART = "art"
OUT = os.path.join("luca_tram_stops_1", "content", "stations", "luca_tram_stops")
STOPS = ("island", "island_tram", "head_terminal")


def find(stop, kind):
    for ext in (".png", ".jpg", ".jpeg"):
        f = os.path.join(ART, "%s_%s%s" % (stop, kind, ext))
        if os.path.exists(f):
            return f
    return None


def load(path, key):
    """Open a screenshot and apply its hand-picked crop box from art/crops.json (x0, y0, x1, y1), if any."""
    import json
    img = Image.open(path)
    crops = os.path.join(ART, "crops.json")
    if os.path.exists(crops):
        box = json.load(open(crops)).get(key)
        if box:
            img = img.crop(tuple(box))
    return img


def crop_to(img, aspect):
    """Largest centred crop with the given width/height ratio."""
    w, h = img.size
    if w / h > aspect:
        nw = round(h * aspect)
        x = (w - nw) // 2
        return img.crop((x, 0, x + nw, h))
    nh = round(w / aspect)
    y = (h - nh) // 2
    return img.crop((0, y, w, y + nh))


def save_tga(img, size, path, mode="RGBA"):
    """Uncompressed TGA like vanilla: icons RGBA (small_new_twosided.tga), previews RGB (its _preview.tga)."""
    img.resize(size, Image.LANCZOS).convert(mode).save(path, format="TGA", compression=None)
    print("wrote", path, "%dx%d" % size)


def point_con(stop):
    con = os.path.join(OUT, stop + ".con.lua")
    s = open(con, encoding="utf-8").read()
    s = re.sub(r'icon = "[^"]*"', 'icon = "%s.tga"' % stop, s, count=1)
    s = re.sub(r'previewIcon = "[^"]*"', 'previewIcon = "%s_preview.tga"' % stop, s, count=1)
    open(con, "w", encoding="utf-8", newline="\n").write(s)
    print("pointed", con, "at its icons")


def main():
    done = 0
    for stop in STOPS:
        prev = find(stop, "preview")
        icon = find(stop, "icon") or prev
        if not prev:
            print("skip %s: no art/%s_preview.png" % (stop, stop))
            continue
        p = crop_to(load(prev, stop + "_preview"), 16 / 9)
        save_tga(p, (720, 405), os.path.join(OUT, stop + "_preview.tga"), "RGB")
        save_tga(p, (1440, 810), os.path.join(OUT, stop + "_preview@2x.tga"), "RGB")
        i = crop_to(load(icon, stop + ("_icon" if find(stop, "icon") else "_preview")), 16 / 10)
        save_tga(i, (120, 75), os.path.join(OUT, stop + ".tga"))
        save_tga(i, (240, 150), os.path.join(OUT, stop + "@2x.tga"))
        point_con(stop)
        if stop == "island":
            p.resize((1280, 720), Image.LANCZOS).convert("RGB").save(os.path.join(ART, "modio_logo.png"))
            print("wrote", os.path.join(ART, "modio_logo.png"))
        done += 1
    print("%d of %d stops done" % (done, len(STOPS)))


if __name__ == "__main__":
    main()
