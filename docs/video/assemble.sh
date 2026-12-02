#!/bin/bash
# Assemble l'intro et la vidéo, avec une longue réverbération qui prolonge la bande son de l'intro
# sous le début de la vidéo (la musique de lalabob « casse » la réverbération).
#
#   docs/video/assemble.sh ~/Downloads/Funèbre.m4a            → docs/video/out/lalabob-avec-intro.mp4
#   variables : REVERB_S=5 (durée de la queue), WET=1.4 (niveau de la réverbération), INTRO_S=10.2
# Prérequis : docs/video/out/intro.mp4 et docs/video/out/lalabob.mp4 déjà rendus (render.mjs), ffmpeg, python3.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/out"
FUNEBRE="${1:?indiquer le chemin de la bande son de intro}"
REVERB_S="${REVERB_S:-5}"
WET="${WET:-1.4}"
INTRO_S="${INTRO_S:-10.2}"
TAIL=$(python3 -c "print($REVERB_S + 1)")

# 1. Réponse impulsionnelle : bruit stéréo qui s'éteint (≈ 60 dB en REVERB_S secondes), léger délai initial.
python3 - "$OUT/reverb-ir.wav" "$REVERB_S" <<'PYEOF'
import math, random, struct, sys, wave
path, rt60 = sys.argv[1], float(sys.argv[2])
sr = 44100; n = int(sr * (rt60 + 0.5)); pre = int(0.04 * sr)
tau = rt60 / 6.9
rnd = random.Random(11)
frames = bytearray()
lp = [0.0, 0.0]
for i in range(n):
    t = i / sr
    env = math.exp(-t / tau) * min(1.0, t / 0.08)   # montée douce : pas de claquement
    out = []
    for c in range(2):
        x = (rnd.random() * 2 - 1) if i >= pre else 0.0
        lp[c] += 0.35 * (x - lp[c])                    # sombre, comme une grande salle
        out.append(max(-1, min(1, lp[c] * env * 2.2)))
    frames += struct.pack('<hh', int(out[0] * 32767), int(out[1] * 32767))
with wave.open(path, 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(sr); w.writeframes(bytes(frames))
PYEOF

# 2. Intro + réverbération (la bande son se prolonge de REVERB_S + 1 s après la fin de l'intro).
ffmpeg -v error -y -i "$FUNEBRE" -i "$OUT/reverb-ir.wav" -filter_complex \
  "[0:a]aresample=44100,apad=pad_dur=$TAIL,asplit[d][w];[w][1:a]afir=dry=0:wet=1,lowpass=f=3800,volume=$WET[r];[d][r]amix=inputs=2:normalize=0:duration=first[o]" \
  -map "[o]" "$OUT/intro-reverb.wav"

# 3. La musique de la vidéo démarre à la fin de l'intro, par-dessus la queue de réverbération.
ffmpeg -v error -y -i "$OUT/intro-reverb.wav" -i "$OUT/lalabob.mp4" -filter_complex \
  "[1:a]aresample=44100,adelay=$(python3 -c "print(int($INTRO_S*1000))")|$(python3 -c "print(int($INTRO_S*1000))")[m];[0:a][m]amix=inputs=2:normalize=0:duration=longest,alimiter=limit=0.95[a]" \
  -map "[a]" -c:a aac -b:a 256k "$OUT/bande-son-complete.m4a"

# 4. Images : intro puis vidéo (sans leur son), et la bande son complète.
printf "file 'intro.mp4'\nfile 'lalabob.mp4'\n" > "$OUT/concat.txt"
ffmpeg -v error -y -f concat -safe 0 -i "$OUT/concat.txt" -an -c:v copy "$OUT/images-seules.mp4"
ffmpeg -v error -y -i "$OUT/images-seules.mp4" -i "$OUT/bande-son-complete.m4a" -map 0:v -map 1:a -c:v copy -c:a copy -shortest -movflags +faststart "$OUT/lalabob-avec-intro.mp4"
rm -f "$OUT/images-seules.mp4" "$OUT/intro-reverb.wav" "$OUT/reverb-ir.wav"
echo "$OUT/lalabob-avec-intro.mp4"
