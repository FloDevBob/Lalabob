# Vidéo de présentation de Lalabob

Vidéo verticale (1080 × 1920, 30 images/s, 83,8 s) pour présenter Lalabob à la troupe et aux autres troupes d'impro.
Elle est entièrement **calculée** : `presentation.html` dessine chaque image à partir du temps `t` (fonction `render(t)`),
`render.mjs` capture les images avec Chrome sans fenêtre et ffmpeg les assemble avec la musique.

- `presentation.html` — l'animation (copie épurée de l'interface, contrôleur dessiné en SVG, scène de théâtre).
- `render.mjs` — le rendu (Node ≥ 22, Google Chrome, ffmpeg ; aucune dépendance npm).
- `storyboard.md` — les scènes, calées sur la musique.
- `assets/Fredoka.ttf` — police du logo (licence OFL, voir `Packages/LalabobKit/Sources/LalabobDesign/Resources/Licences/`).
- `out/` — vidéos et images de contrôle (non commités).

## Musique

La musique (`LALABOB.m4a`, arrangement d'un morceau de *La La Land*) **n'est pas dans le dépôt** : elle est protégée
par le droit d'auteur. Pour une diffusion publique (réseaux sociaux, site), il faut une licence ou une autre musique ;
la vidéo se recale facilement : les repères de mesure sont dans `B(n)` en tête de `presentation.html`
(≈ 126 BPM, mesure de 1,904 s, premier temps à 0,08 s).

## Commandes

```bash
node docs/video/render.mjs --music ~/Downloads/LALABOB.m4a
```

```bash
node docs/video/render.mjs --stills 3.5,17.8,48
```

Aperçu en direct dans un navigateur (barre d'espace = lecture / pause, clic sur la barre = aller à) :
`docs/video/presentation.html?preview=1&music=/chemin/vers/LALABOB.m4a`

La bande son est mixée par l'animation : pendant la scène du contrôleur, le fader et le potard de filtre qu'on voit
baissent le volume et étouffent la musique (`window.audioAt(t)` dans `presentation.html`, appliqué par ffmpeg ;
`out/mixage.cmd` garde la liste des réglages). Pour écouter seulement la bande son : `--audio-only`.

Options du rendu : `--fps 30`, `--from 0`, `--to 83.8` (un extrait), `--out chemin.mp4`, `--scale 2` (4K vertical).

## Intro et assemblage

L'intro funèbre (`intro.html`, calée sur la bande son « Funèbre.m4a », 10,2 s) se rend avec `--page intro.html`.
`assemble.sh` colle ensuite l'intro et la vidéo et prolonge la bande son de l'intro par une longue réverbération (≈ 5 s)
qui continue sous le début de la vidéo ; réglages : `REVERB_S`, `WET`.

```bash
node docs/video/render.mjs --page intro.html --music ~/Downloads/Funèbre.m4a --out docs/video/out/intro.mp4
```

```bash
docs/video/assemble.sh ~/Downloads/Funèbre.m4a
```
