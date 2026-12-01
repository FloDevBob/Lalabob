#!/usr/bin/env python3
"""Fabrique le plan d'un spectacle (plan.json) à partir du catalogue de la banque de sons.

Usage : python3 -I tools/banque/plan_spectacle.py <nouvelle_banque> <sortie_plan.json> [--soiree noel]

Un pad est posé quand sa ligne de catalogue a un statut `copie` et une grille / colonne / rang.
Avec `--soiree noel`, les sons marqués `noel` prennent leurs places (grille 3, colonnes 5 et 6) et les Rituels
de la même colonne disparaissent ; sans option, la colonne « Thème du soir » reste vide.
Le générateur Swift (`tools/banque/generateur`) lit ce plan et écrit le fichier .lalabob avec le modèle de l'app.
"""
import csv, json, sys
from pathlib import Path

GRIDS = {
    "1": ("Décor", ["Nature", "Ville et lieux", "Maison", "Action", "Campagne et animaux", "Fantastique"]),
    "2": ("Musique", ["Sincère", "Amour", "Tension", "Fête et rire", "Aventure", "Ailleurs"]),
    "3": ("Ponctuation", ["Stingers", "Transitions", "Foule", "Chanson improvisée", "Rituels", "Thème du soir"]),
}
NOEL_COLUMNS = {"5": "Noël · voix", "6": "Noël · sons"}


def main(bank, out, soiree=None):
    bank = Path(bank)
    rows = list(csv.DictReader(open(bank / "catalogue.csv", encoding="utf-8")))
    grids = {g: {"name": n, "columns": [{"name": c, "slots": {}} for c in cols]} for g, (n, cols) in GRIDS.items()}
    if soiree == "noel":
        for c, name in NOEL_COLUMNS.items():
            grids["3"]["columns"][int(c) - 1]["name"] = name
    used = {}
    for r in rows:
        if r["statut"] != "copie" or not r["grille"] or not r["colonne"] or not r["rang"]:
            continue
        in_soiree = r.get("soiree", "") == "noel"
        if in_soiree and soiree != "noel":
            continue
        if not in_soiree and soiree == "noel" and r["grille"] == "3" and r["colonne"] in NOEL_COLUMNS:
            continue   # les Rituels cèdent la place à Noël
        if r["soiree"] and not in_soiree:
            continue   # autre soirée (Condoléances) : hors de ce spectacle
        col = grids[r["grille"]]["columns"][int(r["colonne"]) - 1]
        key = (r["grille"], r["colonne"], r["rang"])
        if key in used:
            raise SystemExit(f"Deux pads à la même place {key} : {used[key]} et {r['fichier_final']}")
        used[key] = r["fichier_final"]
        kind = r["type"]
        gain = float(r["gain_conseille_dB"] or 0)
        music = kind == "musique"
        col["slots"][str(int(r["rang"]) - 1)] = {
            "title": r["titre_pad"], "subtitle": r["sous_titre"], "tint": r["teinte"] or "graphite",
            "led": r["intensite_led"] or "full", "file": Path(r["fichier_final"]).name, "path": r["fichier_final"],
            "loops": r["boucle"] == "oui", "gainDB": max(-60.0, min(12.0, gain)),
            "retrigger": "stop" if (music or kind == "ambiance") else "restart",
            "fadeIn": 1.5 if music else None, "fadeOut": 1.5 if music else None,
        }
    name = "Sergent Bob - Cabaret de Noël" if soiree == "noel" else "Sergent Bob"
    plan = {"name": name, "grids": [grids[g] for g in ("1", "2", "3")], "bank": str(bank)}
    Path(out).write_text(json.dumps(plan, ensure_ascii=False, indent=1), encoding="utf-8")
    pads = sum(len(c["slots"]) for g in plan["grids"] for c in g["columns"])
    print(f"{name} : {pads} pads -> {out}")


if __name__ == "__main__":
    args = sys.argv[1:]
    soiree = args[args.index("--soiree") + 1] if "--soiree" in args else None
    if len(args) < 2:
        sys.exit(__doc__)
    main(args[0], args[1], soiree)
