# Plan : en-tête « Centre de contrôle » (piste B)

Maquette : https://claude.ai/artifact/MkvWv1jPzrXdVgUVMbgBbT (planche « Piste B · Centre de contrôle », retouchée par commentaires le 29/11/2026).
Branche : `j18/entete-centre-de-controle`, empilée sur `essai/accueil-volumes` (J15 + J16 + J17).

## Constat

Au-delà de 3–4 grilles, l'en-tête est chargé : les onglets défilent hors de vue, et quatre états (Apple Music, contrôleur,
projecteurs, sortie audio) ont le même poids que les grilles. En jeu, seuls le cadenas et « Tout arrêter » servent vraiment.

## Ce qui est livré

Une seule ligne de 56 pt (la grille ne perd aucune hauteur) :

`[bibliothèque] lalabob  Nom du spectacle │ onglets… [+N ⌄] [+]        [cadenas] [capsule d'état ⌄] [Tout arrêter]`

1. **Séparateur vertical** entre le nom du spectacle et les onglets ; logo et nom alignés sur la même ligne de base.
2. **Onglets compacts** : le nombre de sons n'apparaît que sur l'onglet actif (l'infobulle le donne pour les autres).
   Les onglets qui ne tiennent pas sont **masqués** ; un bouton **« +N ⌄ »** ouvre la liste des grilles masquées
   (numéro, note Apple Music, nom, nombre de sons). L'onglet actif reste toujours visible (s'il serait masqué, il prend la
   place du dernier onglet visible). Glisser pour réordonner et le clic droit restent sur les onglets visibles.
3. **Capsule d'état** : 4 icônes (sortie audio, contrôleur, lumière, Apple Music), chacune avec un **point de couleur**
   (vert = prêt, ambre = à regarder, rouge = problème, gris = inactif). Infobulle et étiquette VoiceOver résument l'état.
4. **Centre de contrôle** (popover de la capsule), quatre tuiles :
   - **Sortie audio** : la liste des sorties (coche sur la sortie choisie, « Sortie débranchée » si elle a disparu).
   - **Contrôleur** : nom + état ; bouton **Couleurs des LED** (ouvre l'étalonnage dans le même panneau, avec un retour animé).
   - **Projecteurs / LightKey** (selon le mode lumière) : état du boîtier ou de LightKey (textes de `LightingSummary`) ;
     bouton **Réglages lumière** sur la ligne du titre : les anciens « Réglages du spectacle » (une feuille) deviennent une page
     du panneau ; le menu Spectacle › **Réglages lumière…** (⌥⌘,) ouvre le panneau directement sur cette page ; actions tertiaires **Essai MIDI…** et
     **Essai DMX…** (bancs d'essai) ; en mode LightKey, **Relier aux projecteurs** (le bouton « Relier » quitte l'en-tête).
   - **Apple Music** : piloter le volume par le 9e fader (+ barre du volume, APC branché), **Son de Music par Lalabob**
     (interrupteur du pont audio) et sa ligne de diagnostic.
5. Ce qui **sort de l'en-tête** : pastille Apple Music, nom du contrôleur, pastille Projecteurs, sélecteur de sortie, bouton Relier.
   Tout reste accessible en un clic de plus, sauf le cadenas et « Tout arrêter » qui ne bougent pas.

## Découpage du code

| Où | Quoi | Tests |
| --- | --- | --- |
| `LalabobEngine/HeaderStatus.swift` (nouveau, pur) | Les 4 indicateurs : ton (prêt / attention / problème / inactif), texte court, infobulle, étiquette VoiceOver, à partir de l'état de la sortie, du contrôleur, de la lumière (DMX ou LightKey) et d'Apple Music. | `HeaderStatusTests` |
| `LalabobDesign/TabOverflow.swift` (nouveau, pur) | Quels onglets tiennent dans la largeur disponible (largeurs mesurées, bouton « +N », onglet actif toujours visible). | `TabOverflowTests` |
| `App/HeaderView.swift` | Nouvelle disposition, séparateur, onglets compacts + « +N », capsule. | aperçu Xcode |
| `App/ControlCenterView.swift` (nouveau) | Popover et ses tuiles ; réutilise `LEDCalibrationView`, `MusicVolumePopover` (contenu), les bancs d'essai et les Réglages du spectacle. | aperçu Xcode |
| `App/ContentView.swift` | Passe l'ouverture des Réglages du spectacle à l'en-tête. | — |
| `docs/DESIGN.md`, `docs/PLAN.md`, aide | Nouvelle barre d'en-tête. | — |

Aucune donnée du spectacle ne change (pas de format, pas d'ADR) ; aucune dépendance nouvelle.

## Terminé quand

- `make test` vert (nouveaux tests compris), `make build` passe.
- À l'écran, avec 8 grilles à 1320 pt de large : rien ne défile, « +N » liste les grilles masquées, l'onglet actif est visible.
- La capsule change de couleur quand on débranche le contrôleur, la sortie choisie, le boîtier DMX.
- Chaque réglage retiré de l'en-tête se retrouve dans le Centre de contrôle.

## Essai réel (à cocher)

☐ 1320 pt, bibliothèque ouverte, 8 grilles : rien de coupé ☐ choisir une grille masquée dans « +N » ☐ ⌘1…⌘9 vers une grille
masquée : elle devient visible ☐ débrancher l'APC : point ambre, infobulle ☐ débrancher la MOTU choisie : point rouge, le son
continue sur la sortie par défaut ☐ Couleurs des LED depuis le panneau ☐ Réglages lumière, Essai MIDI, Essai DMX ☐ Relier
(mode LightKey) ☐ Son de Music par Lalabob ☐ VoiceOver lit la capsule ☐ Échap = Tout arrêter, popover ouvert ou non.

## Pas fait (à décider plus tard)

- Écrire le problème **en clair hors de la capsule** (« Aucun contrôleur », « Sortie débranchée ») comme dans la planche
  « Recommandée » : la piste B se contente du point de couleur.
