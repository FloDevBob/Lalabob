#!/usr/bin/env python3
"""Convertit en AAC haute qualité (m4a) les WAV copiés dans la nouvelle banque, pour alléger les spectacles.

Usage : python3 -I tools/banque/convertir_aac.py <nouvelle_banque>

Pour chaque ligne `copie` dont le fichier final est un .wav : encode `nom.m4a` (256 kbit/s stéréo, 160 mono),
réécrit les tags du catalogue, contrôle que la durée est la même (±60 ms) et le niveau sonore proche (±0,6 LU),
puis supprime le WAV de la nouvelle banque et met le catalogue à jour. La banque d'origine n'est jamais touchée.
"""
import csv, re, subprocess, sys
from pathlib import Path

GENRE = {"ambiance": "Ambiance", "bruitage": "Bruitage", "musique": "Musique", "voix": "Voix",
         "jingle": "Jingle", "rituel": "Rituel", "chanson": "Chanson"}


def probe(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
                          "stream=channels:format=duration", "-of", "csv=p=0", str(path)],
                         capture_output=True, text=True).stdout.split()
    channels, duration = out[0].split(",")[0], out[0].split(",")[1] if "," in out[0] else out[1]
    return int(channels), float(duration)


def lufs(path):
    err = subprocess.run(["ffmpeg", "-nostats", "-hide_banner", "-i", str(path), "-filter_complex", "ebur128", "-f", "null", "-"],
                         capture_output=True, text=True).stderr
    m = re.search(r"\bI:\s+(-?[\d.]+)\s+LUFS", err.split("Summary:")[-1])
    return float(m.group(1)) if m else None


def main(bank):
    bank = Path(bank)
    cat_path = bank / "catalogue.csv"
    rows = list(csv.DictReader(open(cat_path, encoding="utf-8")))
    cols = list(rows[0])
    taken = {r["fichier_final"].split("/")[-1].lower() for r in rows if r["fichier_final"]}
    before = after = 0
    for r in rows:
        f = r["fichier_final"]
        if r["statut"] != "copie" or not f.lower().endswith(".wav"):
            continue
        src = bank / f
        dst = src.with_suffix(".m4a")
        if dst.name.lower() in taken:
            print("NOM PRIS, ignoré :", f); continue
        channels, _ = probe(src)
        _, dur_src = probe(src)
        lufs_src = lufs(src)
        cmd = ["ffmpeg", "-v", "error", "-y", "-i", str(src), "-map", "0:a:0", "-c:a", "aac_at",
               "-b:a", "256k" if channels >= 2 else "160k",
               "-metadata", f"title={r['titre_pad']}", "-metadata", f"comment={r['sous_titre']}",
               "-metadata", f"genre={GENRE.get(r['type'], r['type'])}", "-metadata", f"grouping={r['themes']}", str(dst)]
        res = subprocess.run(cmd, capture_output=True, text=True)
        ok = res.returncode == 0 and dst.exists()
        if ok:
            _, dur_dst = probe(dst)
            lufs_dst = lufs(dst)
            ok = abs(dur_dst - dur_src) <= 0.06 and lufs_src is not None and lufs_dst is not None and abs(lufs_dst - lufs_src) <= 0.6
        if not ok:
            print("ÉCHEC", f, res.stderr.strip()[:150], f"durée {dur_src}→{dur_dst if 'dur_dst' in dir() else '?'}")
            if dst.exists(): dst.unlink()
            continue
        before += src.stat().st_size; after += dst.stat().st_size
        src.unlink()
        taken.discard(src.name.lower()); taken.add(dst.name.lower())
        r["fichier_final"] = str(Path(f).with_suffix(".m4a"))
        r["notes"] = (r["notes"] + " " if r["notes"] else "") + "Converti de WAV en AAC (02/12/2026)."
        print(f"OK {f}: {src.stat().st_size if src.exists() else 0}" if False else f"OK  {f} -> .m4a  ({dur_dst:.1f} s, {lufs_src:.1f} → {lufs_dst:.1f} LUFS)")
    with open(cat_path, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=cols); w.writeheader(); w.writerows(rows)
    print(f"{before / 1e6:.0f} Mo de WAV remplacés par {after / 1e6:.0f} Mo d'AAC")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
