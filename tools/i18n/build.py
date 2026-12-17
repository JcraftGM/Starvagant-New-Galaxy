"""Genera localization/es.json y en.json a partir de los módulos s_*.py y comprueba
que todas las claves usadas por el código y los datos existen.

Las traducciones a zh, pt, ko y ja viven en localization/<idioma>.json y se
generan a partir de es/en (ver localization/README.md)."""
import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m.S


S = {}
for mod in ["s_ui", "s_ui2", "s_content", "s_story", "s_robots"]:
    part = load(mod)
    dup = set(S) & set(part)
    if dup:
        print("Claves duplicadas:", dup)
    S.update(part)

es = {k: v[0] for k, v in S.items()}
en = {k: v[1] for k, v in S.items()}
os.makedirs(os.path.join(ROOT, "localization"), exist_ok=True)
for lang, d in (("es", es), ("en", en)):
    with open(os.path.join(ROOT, "localization", lang + ".json"), "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1, sort_keys=True)

# --- comprobación de claves
need = set()
for dp, _, fs in os.walk(os.path.join(ROOT, "scripts")):
    for fn in fs:
        if fn.endswith(".gd"):
            txt = open(os.path.join(dp, fn), encoding="utf-8").read()
            need |= set(re.findall(r'tr\("([a-z0-9_]+)"\)', txt))
data = os.path.join(ROOT, "data")
q = json.load(open(os.path.join(data, "quests.json"), encoding="utf-8"))
allq = [x for pl in q["main"].values() for x in pl] + [x for pl in q["robots"].values() for x in pl]
for x in allq:
    need.add("q_%s_title" % x["id"])
    need.add("q_%s_desc" % x["id"])
    for l in x.get("start", []) + x.get("end", []):
        need.add(l[1])
for k in json.load(open(os.path.join(data, "items.json"))):
    need.add("item_" + k)
for k in json.load(open(os.path.join(data, "buildings.json"))):
    need |= {"bld_" + k, "bld_%s_desc" % k}
rec = json.load(open(os.path.join(data, "recipes.json")))
for st in rec.values():
    for r in st:
        need.add("rec_" + r["id"])
        if "upgrade" in r:
            need.add("up_" + r["upgrade"])
missing = sorted(k for k in need if k not in S)
print("claves:", len(S), "| faltan:", len(missing))
for m in missing:
    print("  FALTA", m)
sys.exit(1 if missing else 0)
