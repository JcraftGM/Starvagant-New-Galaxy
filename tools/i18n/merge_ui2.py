"""Pasa a localization/zh, pt, ko y ja.json los textos de los módulos que llevan las 6 lenguas
(s_ui2, s_tut y s_lessons) y quita de ellos las claves que ya no existen. build.py lo llama solo."""
import importlib.util
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
MODULES6 = ["s_ui2", "s_tut", "s_lessons"]


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def articles():
    """Nombres con artículo: a_thing_tree = «un árbol de fronda»."""
    return load("s_lessons").ARTICLES


def merge(valid=None):
    """Devuelve las tablas de los cuatro idiomas. Con `valid`, borra las claves que no estén ahí."""
    tables = {}
    for i, lang in enumerate(["zh", "pt", "ko", "ja"]):
        path = os.path.join(ROOT, "localization", lang + ".json")
        d = json.load(open(path, encoding="utf-8"))
        for mod in MODULES6:
            for k, v in load(mod).S6.items():
                d[k] = v[2 + i]
        for k, v in articles().items():
            d["a_" + k] = v[2] if lang == "pt" else d[k]
        if valid is not None:
            for k in [k for k in d if k not in valid]:
                del d[k]
        with open(path, "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, indent=1)
        tables[lang] = d
        print(lang, len(d))
    return tables


if __name__ == "__main__":
    merge()
