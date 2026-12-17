"""Añade a localization/zh, pt, ko y ja.json las claves de s_ui2.py (tienen las 6 lenguas)."""
import importlib.util
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
spec = importlib.util.spec_from_file_location("s_ui2", os.path.join(HERE, "s_ui2.py"))
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
for i, lang in enumerate(["zh", "pt", "ko", "ja"]):
    path = os.path.join(ROOT, "localization", lang + ".json")
    d = json.load(open(path, encoding="utf-8"))
    for k, v in m.S6.items():
        d[k] = v[2 + i]
    json.dump(d, open(path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(lang, len(d))
