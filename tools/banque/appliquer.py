#!/usr/bin/env python3
"""Applique les lignes validées du catalogue : copie, renomme, écrit les tags, vérifie.

Usage : python3 -I tools/banque/appliquer.py <banque_source> <nouvelle_banque> [lot]

Traite les lignes dont le statut est `propose` ou `valide` et dont `fichier_final` est renseigné.
L'audio n'est jamais ré-encodé (`ffmpeg -c copy`). Contrôle : l'audio décodé de la copie
est identique à celui de l'original. Les lignes réussies passent au statut `copie`.
La banque source n'est jamais modifiée.
"""
import csv, shutil, subprocess, sys, unicodedata
from pathlib import Path

GENRE = {"ambiance": "Ambiance", "bruitage": "Bruitage", "musique": "Musique",
         "voix": "Voix", "jingle": "Jingle", "rituel": "Rituel", "chanson": "Chanson"}
nfc = lambda s: unicodedata.normalize("NFC", s)


def audio_md5(path):
    out = subprocess.run(["ffmpeg", "-v", "quiet", "-i", str(path), "-map", "0:a:0", "-f", "md5", "-"],
                         capture_output=True, text=True).stdout.strip()
    return out


def pcm(path):
    return subprocess.run(["ffmpeg", "-v", "quiet", "-i", str(path), "-map", "0:a:0", "-f", "s16le", "-"],
                          capture_output=True).stdout


def header_duration(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(path)],
                         capture_output=True, text=True).stdout.strip()
    return float(out or 0)


def decoded_duration(path):
    """Durée réelle du son décodé (celle de l'en-tête peut mentir sur un mp3 mal étiqueté)."""
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
                          "stream=sample_rate,channels", "-of", "csv=p=0", str(path)],
                         capture_output=True, text=True).stdout.strip().split(",")
    rate, channels = int(out[0]), int(out[1])
    return len(pcm(path)) / (2 * channels) / rate


def main(source, bank, lot=None):
    source, bank = Path(source), Path(bank)
    inv = {nfc(r["chemin"]): r["chemin"] for r in
           csv.DictReader(open(bank / "_travail/inventaire.csv", encoding="utf-8"))}
    cat_path = bank / "catalogue.csv"
    rows = list(csv.DictReader(open(cat_path, encoding="utf-8")))
    cols = list(rows[0].keys())
    done = failed = 0
    for r in rows:
        if r["statut"] not in ("propose", "valide") or not r["fichier_final"]:
            continue
        if lot is not None and r["lot"] != lot:
            continue
        # Un fichier venu d'ailleurs (Téléchargements…) est donné par son chemin absolu.
        src = Path(r["fichier_source"]) if r["fichier_source"].startswith("/") else source / inv[nfc(r["fichier_source"])]
        dst = bank / r["fichier_final"]
        dst.parent.mkdir(parents=True, exist_ok=True)
        if dst.exists():
            print("EXISTE DÉJÀ, ignoré :", r["fichier_final"]); failed += 1; continue
        meta = ["-metadata", f"title={r['titre_pad']}", "-metadata", f"comment={r['sous_titre']}",
                "-metadata", f"genre={GENRE.get(r['type'], r['type'])}",
                "-metadata", f"grouping={r['themes']}"]
        ok, how = False, ""
        # Pour un mp3, selon le fichier, l'audio décodé n'est identique qu'avec ou sans en-tête Xing.
        variants = [["-write_xing", "0"], []] if dst.suffix.lower() == ".mp3" else [[]]
        for extra in variants:
            cmd = ["ffmpeg", "-v", "error", "-y", "-i", str(src), "-map", "0:a:0", "-c", "copy", *meta]
            if dst.suffix.lower() == ".mp3":
                cmd += ["-id3v2_version", "3"]
            res = subprocess.run(cmd + extra + [str(dst)], capture_output=True, text=True)
            if res.returncode == 0 and dst.exists() and audio_md5(src) == audio_md5(dst):
                ok, how = True, ""
                break
        if not ok and dst.exists() and dst.suffix.lower() == ".mp3":
            # Dernier recours : l'audio de l'original doit être le début exact de la copie,
            # avec au plus ~50 ms de remplissage d'encodeur en fin de fichier.
            a, b = pcm(src), pcm(dst)
            if b.startswith(a) and len(b) - len(a) <= 2304 * 4:
                ok, how = True, f" (+{(len(b) - len(a)) // 4} échantillons de remplissage en fin)"
        if ok and dst.suffix.lower() == ".mp3":
            # En-tête mensonger (ex. un mp3 qui annonce 15 min pour 4 min de son) : on réécrit un en-tête exact.
            real = decoded_duration(dst)
            if abs(header_duration(dst) - real) > 1:
                fix = ["ffmpeg", "-v", "error", "-y", "-i", str(src), "-map", "0:a:0", "-c", "copy", *meta,
                       "-id3v2_version", "3", str(dst)]
                subprocess.run(fix, capture_output=True, text=True)
                how = f" (en-tête corrigé : {header_duration(dst):.1f} s)"
        if ok:
            r["statut"] = "copie"; done += 1
            print("OK      ", r["fichier_final"] + how)
        else:
            failed += 1
            if dst.exists(): dst.unlink()
            print("ÉCHEC   ", r["fichier_final"], res.stderr.strip()[:200])
    with open(cat_path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols); w.writeheader(); w.writerows(rows)
    print(f"{done} copiés, {failed} échecs ou ignorés")


if __name__ == "__main__":
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    main(*sys.argv[1:])
