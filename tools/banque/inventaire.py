#!/usr/bin/env python3
"""Inventaire en LECTURE SEULE de la banque de sons.

Usage : python3 -I tools/banque/inventaire.py <banque_source> <dossier_sortie>

Écrit dans <dossier_sortie> : inventaire.csv et rapport.md.
Ne modifie, ne déplace et ne supprime aucun fichier de la banque.
Dépendances : Python standard, ffmpeg et ffprobe.
"""
import csv, hashlib, json, os, re, subprocess, sys, unicodedata
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

AUDIO = {".mp3", ".m4a", ".wav", ".aif", ".aiff", ".flac"}
IGNORED = {".asd", ".ds_store"}


def sha1(path):
    h = hashlib.sha1()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def probe(path):
    out = subprocess.run(
        ["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", str(path)],
        capture_output=True, text=True).stdout
    data = json.loads(out or "{}")
    fmt = data.get("format", {})
    audio = next((s for s in data.get("streams", []) if s.get("codec_type") == "audio"), {})
    tags = {k.lower(): v for k, v in fmt.get("tags", {}).items()}
    return {
        "duree_s": round(float(fmt.get("duration", 0) or 0), 2),
        "codec": audio.get("codec_name", ""),
        "freq_hz": audio.get("sample_rate", ""),
        "canaux": audio.get("channels", ""),
        "debit_kbps": round(int(fmt.get("bit_rate", 0) or 0) / 1000),
        "tag_titre": tags.get("title", ""),
        "tag_artiste": tags.get("artist", ""),
        "tag_album": tags.get("album", ""),
        "tag_genre": tags.get("genre", ""),
        "tag_commentaire": tags.get("comment", ""),
    }


def loudness(path):
    err = subprocess.run(
        ["ffmpeg", "-nostats", "-hide_banner", "-i", str(path),
         "-filter_complex", "ebur128=peak=true", "-f", "null", "-"],
        capture_output=True, text=True).stderr
    summary = err.split("Summary:")[-1]
    lufs = re.search(r"\bI:\s+(-?[\d.]+|-inf)\s+LUFS", summary)
    peak = re.search(r"Peak:\s+(-?[\d.]+|-inf)\s+dBFS", summary)
    return (lufs.group(1) if lufs else ""), (peak.group(1) if peak else "")


def normalized(name):
    s = unicodedata.normalize("NFKD", Path(name).stem.lower())
    s = "".join(c for c in s if not unicodedata.combining(c))
    return re.sub(r"[^a-z]+", "", s)


def analyse(args):
    root, path = args
    row = {"chemin": str(path.relative_to(root)), "dossier": str(path.parent.relative_to(root)),
           "nom": path.name, "format": path.suffix.lower().lstrip("."),
           "taille_Mo": round(path.stat().st_size / 1e6, 2)}
    row.update(probe(path))
    row["niveau_LUFS"], row["crete_dBFS"] = loudness(path)
    row["sha1"] = sha1(path)
    return row


def main(source, out_dir):
    root = Path(source)
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    files, ignored = [], 0
    for p in sorted(root.rglob("*")):
        if p.is_dir():
            continue
        if p.suffix.lower() in IGNORED or p.name.startswith("."):
            ignored += 1
        elif p.suffix.lower() in AUDIO:
            files.append(p)
    with ThreadPoolExecutor(max_workers=4) as pool:
        rows = list(pool.map(analyse, [(root, p) for p in files]))

    exact = {}
    for r in rows:
        exact.setdefault(r["sha1"], []).append(r)
    near = {}
    for r in rows:
        near.setdefault(normalized(r["nom"]), []).append(r)
    for r in rows:
        r["doublon_exact"] = ";".join(x["chemin"] for x in exact[r["sha1"]] if x is not r)
        sibs = [x["chemin"] for x in near[normalized(r["nom"])] if x is not r]
        r["nom_voisin"] = ";".join(sibs)

    cols = ["chemin", "dossier", "nom", "format", "taille_Mo", "duree_s", "codec", "freq_hz", "canaux",
            "debit_kbps", "niveau_LUFS", "crete_dBFS", "tag_titre", "tag_artiste", "tag_album",
            "tag_genre", "tag_commentaire", "doublon_exact", "nom_voisin", "sha1"]
    with open(out / "inventaire.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols)
        w.writeheader()
        w.writerows(rows)

    dup_groups = [g for g in exact.values() if len(g) > 1]
    lines = ["# Rapport d'inventaire", "",
             f"- Fichiers audio : **{len(rows)}** ({sum(r['taille_Mo'] for r in rows):.0f} Mo)",
             f"- Ignorés (caches, fichiers cachés) : {ignored}",
             f"- Avec un titre en tag : {sum(1 for r in rows if r['tag_titre'])}",
             f"- Groupes de doublons exacts : {len(dup_groups)}", ""]
    for g in dup_groups:
        lines.append("  - " + " = ".join(x["chemin"] for x in g))
    lines += ["", "## Noms voisins (même nom, hors casse, accents, chiffres)", ""]
    seen = set()
    for key, g in near.items():
        if len(g) > 1 and key not in seen:
            seen.add(key)
            lines.append("- " + " · ".join(f"{x['chemin']} ({x['duree_s']} s)" for x in g))
    lines += ["", "## Niveaux (LUFS intégrés)", ""]
    lv = sorted((float(r["niveau_LUFS"]), r["chemin"]) for r in rows if r["niveau_LUFS"] not in ("", "-inf"))
    if lv:
        lines.append(f"Du plus faible ({lv[0][0]} : {lv[0][1]}) au plus fort ({lv[-1][0]} : {lv[-1][1]}) ; "
                     f"médiane {lv[len(lv)//2][0]}.")
    lines += ["", "## Crêtes proches de 0 dBFS (risque d'écrêtage)", ""]
    for r in rows:
        if r["crete_dBFS"] not in ("", "-inf") and float(r["crete_dBFS"]) >= -0.1:
            lines.append(f"- {r['chemin']} ({r['crete_dBFS']} dBFS)")
    (out / "rapport.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{len(rows)} fichiers, {len(dup_groups)} groupes de doublons exacts -> {out}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
