# Storyboard — vidéo de présentation (verticale, 83,8 s)

Musique : ≈ 126 BPM, phrases de 8 mesures. Repères : intro douce 0–6 s, montée 6–15 s, puis 15,3 · 30,5 · 45,8 (sommet) · 61 · 76,2 s, fin 82 s.
Les textes sont en haut (≈ 200 px), le visuel au centre ; le bas reste dégagé pour les boutons des réseaux sociaux.
Public visé d'abord : la troupe (les Sergents Bob), puis les autres troupes d'impro.

| Temps | Scène | Texte à l'écran | Ce qu'on voit |
| --- | --- | --- | --- |
| 0 – 5,8 | Ouverture | lalabob · « La régie son et lumière des spectacles d'impro. » | L'icône de l'app (grille 4 × 4) bat comme un vumètre en couleurs puis prend son dessin menthe ; « lalabob » (minuscules, Fredoka) arrive lettre par lettre en couleur puis passe au blanc |
| 5,8 – 11,5 | La grille | « Une grille. » | Zoom arrière d'un pad à la grille 8 × 8, pads qui s'allument en rythme |
| 11,5 – 22,9 | Plusieurs grilles | « Plusieurs grilles. » · « À vous de placer sons et lumières. » | Onglets Catégories / Noël / Bruitages (seuls les pads défilent) ; dans « Bruitages », une colonne vide passe de Son à Lumière ; retour aux catégories, plongée vers « Horreur » |
| 22,9 – 30,5 | Un pad en jeu | « Lecture, pause, stop. » | Double-clic sur « Film d'horreur » (Tension qui monte) → le pad joue ; curseur visible, clic sur pause (le bouton se colore à la couleur du pad), reprise au second clic, puis stop (fondu de la lueur) |
| 30,5 – 45,8 | Le contrôleur | « Le contrôleur. » · « Un appui. » · « Mixez à la main. » | Contrôleur 8 × 8 à 9 faders vu de dessus : LED aux couleurs de l'écran, appuis, fader et filtre d'une colonne |
| 45,8 – 59,1 | La lumière | « La lumière aussi. » · « Une ambiance, un pad. » · « Dosez l'intensité. » · « Noir. » | Rampe de 4 projecteurs : Plein feu, Nuit, Coucher, Rouge, Stroboscope (éclairs blancs), Plein feu ; intensité 100 → 30 → 75 % ; noir |
| 59,1 – 66,7 | Préparer | « Préparez en glissant. » · « Réglez au plus juste. » | Glisser un son de la bibliothèque vers une case ; onde : élagage, fondu d'entrée, volume du pad |
| 66,7 – 74,3 | Apple Music | « Apple Music, dans la grille. » · « Un appui suffit. » | Grille Apple Music (Variété / Tubes : Dalida, Claude François, Herbert Léonard, Gloria Gaynor, Bee Gees, Village People, et un titre de Félix L'Homme Heureux, avec sa vraie pochette ; pochette de Dalida réelle aussi) ; fondu enchaîné d'1 s vers le titre de Félix |
| 74,3 – 79,1 | En scène | « Verrouillé pour le spectacle. » · « Échap. » | Cadenas, « Tout arrêter » + Échap, tout s'éteint en douceur |
| 79,1 – 80 | Flash | — | Éclair blanc sur le temps, puis la vraie fenêtre de l'app (capture du spectacle d'entraînement, `assets/app.png`) qui avance légèrement |
| 80 – 83,8 | Fin | lalabob · « Votre régie, simplifiée. » · « Créé par Florian » | L'icône bat comme un vumètre puis prend son dessin, « lalabob » se colore puis passe au blanc |

## Fidélité à l'app

Les éléments reprennent le code de l'interface (à revérifier si elle change) :
- pad : `App/GridView.swift` (`filled`, `playStopButton`, `cueButton`, `progressBar`) — un pad lumière a le même bouton rond qu'un son, avec l'ampoule pleine (vive quand la lumière est allumée) ;
- en-tête de colonne : `ColumnKindPill`, `ColumnTitle`, `ColumnKindRule` ; onglets : `GridTabsView` (`HeaderView.swift`) ;
- logo : `App/Assets.xcassets/AppIcon` et « lalabob » en Fredoka (`HeaderView.swift`) ; couleurs : `Tint.swift`, `Theme.swift`.

Choix : aucune marque de contrôleur, vrais titres et artistes pour Apple Music mais pochettes abstraites (aucune vraie pochette d'album), lumière limitée à ce que la troupe utilise (une rampe de 4 projecteurs, des ambiances de couleur dont un stroboscope, l'intensité). Le titre de Félix est provisoire (« Le tube de Félix »).
