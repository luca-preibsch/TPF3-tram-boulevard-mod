"""Check that every resource printed as 'USES <path>' by test_stops exists.
Own files: luca_tram_stops::/x -> luca_tram_stops_1/content/x(.lua). Vanilla '::/a/b/...': looked up in
<game>/base/content as a loose file or inside the zip named after a path prefix (read only)."""
import os, sys, zipfile, glob
GAME = r"D:\Spiele\Steam\steamapps\common\Transport Fever 3\base\content"
def exists_vanilla(rel):
    for cand in (rel, rel + ".lua"):
        if os.path.exists(os.path.join(GAME, cand)): return True
    parts = rel.split("/")
    for i in range(1, len(parts)):
        z = os.path.join(GAME, *parts[:i]) + ".zip"
        inner = "/".join(parts[i - 1:])
        if os.path.exists(z):
            names = set(zipfile.ZipFile(z).namelist())
            if inner in names or inner + ".lua" in names: return True
    return False
bad = 0
for line in sys.stdin:
    if not line.startswith("USES "): continue
    res = line[5:].strip()
    if res.startswith("luca_tram_stops::/"):
        rel = res[len("luca_tram_stops::/"):]
        ok = any(os.path.exists(os.path.join("luca_tram_stops_1", "content", rel + ext)) for ext in ("", ".lua"))
    elif res.startswith("::/"):
        ok = exists_vanilla(res[3:])
    else:
        ok = False
    print(("ok   " if ok else "MISSING ") + res)
    bad += 0 if ok else 1
print("%d missing" % bad); sys.exit(1 if bad else 0)
