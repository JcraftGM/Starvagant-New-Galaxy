"""Genera localization/*.json a partir de los módulos s_*.py y m_*.py y comprueba que todas las
claves usadas por el código y los datos existen en los seis idiomas.

es y en salen enteros de aquí. En zh, pt, ko y ja, los textos de s_ui2, s_tut, s_lessons y los
m_<mecánica>.py también salen de aquí (llevan las 6 lenguas); el resto se traduce en el propio
JSON. Los JSON no se fusionan a mano: si dos ramas chocan, se vuelve a lanzar esto."""
import glob
import json
import os
import re
import sys

import merge_ui2
from merge_ui2 import EXTRA, ROOT, load

SPACED = ("es", "en", "pt")       # idiomas en los que se cuentan palabras; en el resto, letras
MAX_WORDS, MAX_CHARS = 34, 90

S = {}
for mod in ["s_ui", "s_ui2", "s_content", "s_story", "s_robots", "s_tut", "s_lessons"]:
    m = load(mod)
    part = m.S if hasattr(m, "S") else {k: v[:2] for k, v in m.S6.items()}
    dup = set(S) & set(part)
    if dup:
        print("Claves duplicadas:", dup)
    S.update(part)
own = {}
need = set()
for mod in EXTRA:
    m = load(mod)
    for k in m.S6:
        if k in own:
            print("Claves duplicadas: %s está en %s y en %s" % (k, own[k], mod))
        own[k] = mod
    S.update({k: v[:2] for k, v in m.S6.items()})
    need |= set(getattr(m, "NEED", []))
for k, v in merge_ui2.articles().items():
    S["a_" + k] = v[:2]

T = {"es": {k: v[0] for k, v in S.items()}, "en": {k: v[1] for k, v in S.items()}}
os.makedirs(os.path.join(ROOT, "localization"), exist_ok=True)
for lang, d in T.items():
    with open(os.path.join(ROOT, "localization", lang + ".json"), "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1, sort_keys=True)
T.update(merge_ui2.merge(S))

# --- claves que tienen que existir
code = ""
for dp, _, fs in os.walk(os.path.join(ROOT, "scripts")):
    for fn in fs:
        if fn.endswith(".gd"):
            code += open(os.path.join(dp, fn), encoding="utf-8").read()
need |= set(re.findall(r'tr\("([a-z0-9_]+)"\)', code))
data = os.path.join(ROOT, "data")


def read(name):
    return json.load(open(os.path.join(data, name + ".json"), encoding="utf-8"))


q = read("quests")
allq = [x for pl in q["main"].values() for x in pl] + [x for pl in q["robots"].values() for x in pl]
for x in allq:
    need.add("q_%s_title" % x["id"])
    need.add("q_%s_desc" % x["id"])
    for l in x.get("start", []) + x.get("end", []) + x.get("assist", {}).get("say", []):
        need.add(l[1])
for k in read("items"):
    need.add("item_" + k)
buildings = read("buildings")
for k in buildings:
    need |= {"bld_" + k, "bld_%s_desc" % k, "a_bld_" + k}
for st in read("recipes").values():
    for r in st:
        need.add("rec_" + r["id"])
        if "upgrade" in r:
            need.add("up_" + r["upgrade"])

# Guía: las claves enteras salen del código; las que se componen, de los datos.
need |= {k for k in re.findall(r'"(gd_[a-z0-9_]+)"', code) if not k.endswith("_")}
need |= {"gd_wait_" + k for k in ("pink", "blue", "night", "pearl", "exotic", "chispa")}
modes = re.search(r"const MODES := \[(.*?)\]", code).group(1)
for k in re.findall(r'"(\w+)"', modes):
    need |= {"gd_mode_" + k, "gd_mode_%s_desc" % k}
kinds = open(os.path.join(ROOT, "scripts", "world", "kinds.gd"), encoding="utf-8").read()
for kind, body in re.findall(r'^\t"(\w+)":\s*\{(.*)\},?$', kinds, re.M):
    verb = re.search(r'"verb": "act_(\w+)"', body)
    if verb:
        need.add("gd_act_" + verb.group(1))
        if kind != "part":
            need |= {"thing_" + kind, "a_thing_" + kind}
for k in {b["needs"] for b in buildings.values() if "needs" in b}:
    need |= {"thing_" + k, "a_thing_" + k}
for k, b in buildings.items():
    for m in b.get("modes", {}):
        need |= {"mode_%s_%s" % (k, m), "mode_%s_%s_desc" % (k, m)}
need |= {"a_part_" + k[5:] for k in S if re.match(r"part_[a-z_]+$", k)}

# Lecciones
lessons = read("lessons")["lessons"]
for p in sorted(glob.glob(os.path.join(data, "lessons", "*.json"))):
    lessons += json.load(open(p, encoding="utf-8"))["lessons"]
for l in lessons:
    need |= {"ls_%s_title" % l["id"], "ls_%s_text" % l["id"], "help_tab_" + l["topic"]}
    if "keys" in l:
        need.add("ls_%s_do" % l["id"])

missing = sorted(k for k in need if k not in S)
missing += ["%s (%s)" % (k, lang) for lang in T for k in S if not T[lang].get(k)]
print("claves:", len(S), "| faltan:", len(missing))
for m in missing:
    print("  FALTA", m)

# --- textos: mismos huecos en todos los idiomas y lecciones cortas
bad = 0
ids = {l["id"] for l in lessons}
for k in S:
    holes = {lang: sorted(set(re.findall(r"\{\w+\}", T[lang].get(k, "")))) for lang in T}
    if any(h != holes["es"] for h in holes.values()):
        print("  HUECOS distintos en", k, holes)
        bad += 1
    if k.startswith("ls_") and k[3:].rsplit("_", 1)[0] not in ids:
        print("  SOBRA", k, "(no está en data/lessons.json ni en data/lessons/)")
        bad += 1
    if re.match(r"ls_\w+_(text|more)$", k):
        for lang in T:
            n = len(T[lang][k].split()) if lang in SPACED else len(T[lang][k])
            top = MAX_WORDS if lang in SPACED else MAX_CHARS
            if n > top * (1.3 if k.endswith("_more") else 1.0):
                print("  LARGO", k, lang, n)
                bad += 1
sys.exit(1 if missing or bad else 0)
