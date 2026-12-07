# Vue « En cours » : Shift tenu sur l'APC — note à valider

Demande du 08/12/2026, choix validés le même jour (voir « Décisions »). **Codé le 08/12/2026** (branche `j22/led-boutons-scene`), à essayer sur l'APC.

## L'idée en une phrase

Tant que **Shift** est tenu sur l'APC mini mk2, l'écran et les LED montrent une **grille temporaire** : pour chaque colonne, les pads
**en cours** (en lecture ou en pause) **de toutes les grilles**, **remontés en haut de la colonne**. On fait l'état des lieux d'un coup d'œil
et on agit sans chercher. On lâche Shift : la vraie grille revient, rien n'a bougé.

## Ce qu'on peut faire pendant que Shift est tenu

| Geste | Effet |
| --- | --- |
| Appui sur un pad de la vue | Agit sur le **vrai pad**, comme d'habitude : relance ou arrêt selon son « Nouvel appui » |
| Bouton rouge sous une colonne | Arrête **tous les sons montrés dans cette colonne de la vue**, quelle que soit leur grille (fondu de 40 ms) |
| Bouton de scène (à droite) | Inchangé : grilles 9 à 16 |
| Échap | Tout arrêter, inchangé |
| Faders, potards | Inchangés |

## Écran

- **Barre verte à la place des en-têtes de colonnes** (piste A de la maquette https://claude.ai/artifact/GoPWqA8kz9E3yimNo7hK6z, choisie le 08/12/2026) :
  même hauteur (30 pt), rien ne bouge ; rond ▶, vumètre de 4 barres, « Pads en cours de lecture », le compte, « Relâchez ⇧ Shift pour revenir ».
  Entrée et sortie en fondu (0,25 s), comme les pads.
  un changement net, pour qu'on voie tout de suite qu'on est dans un autre mode.
- Un pad garde sa couleur, son titre, sa barre de progression et son état (lecture ou pause), plus une petite pastille avec le
  **numéro de sa grille** quand ce n'est pas la grille affichée.
- Un son reste dans le numéro de colonne qu'il a dans sa grille. Ordre dans la colonne : d'abord la grille affichée, puis les autres
  grilles dans l'ordre des onglets ; dans une même grille, de haut en bas.
- Plus de 8 sons en cours dans une colonne (rare) : les 8 premiers sont montrés, un « +N » dans l'en-tête dit combien manquent.
- Une colonne sans son en cours est vide (cases pointillées), son en-tête reste.
- **Lumières allumées** (ajout du 08/12/2026) : celles dont l'état est **connu** — en mode Projecteurs, celle que joue la console ; avec LightKey,
  celles que son retour dit allumées (canal de leur grille, ou canal commun). Un appui agit comme sur la vraie case (note sur le canal de sa
  grille, ou état lumineux rejoué en DMX). Bouton rouge : en DMX, le Noir si la colonne montre la lumière allumée ; avec LightKey, rien.
  Une lumière jamais confirmée par LightKey n'apparaît pas (on ne déduit jamais « allumé » d'un envoi, ADR 0006).

## LED de l'APC

- Les pads de la vue prennent la place des vrais : ceux qui jouent pulsent, ceux en pause sont atténués, le reste est éteint.
- Au relâchement de Shift, les LED de la vraie grille reviennent.

## Règles de sécurité proposées

1. **Rien ne bouge sous le doigt** : l'ordre de la vue est figé à l'appui sur Shift. Un son qui s'arrête pendant ce temps reste à sa place,
   affiché « arrêté » (un appui le relance). Les places se recalculent au prochain appui sur Shift.
2. La vue ne modifie jamais le spectacle (aucune annulation, pas de sauvegarde) : c'est un affichage.
3. Elle marche verrouillé comme déverrouillé (c'est du jeu).
4. Débrancher l'APC pendant que Shift est tenu : retour à la vraie grille.

## Décisions (08/12/2026)

1. **Toutes les grilles** : la vue réunit les sons en cours de toutes les grilles (une colonne peut donc mélanger des familles).
2. **Sons en pause inclus.**
3. **Délai de 0,3 s** : la vue n'apparaît qu'après 0,3 s de Shift tenu sans autre appui (Shift + bouton de scène reste instantané).
4. **Sans APC** : rien pour l'instant (proposition non contredite ; la touche Maj du clavier sert déjà à la sélection).

## Découpage proposé (une branche)

1. Moteur : `ShowController.nowPlayingView` (positions de la vue → vrais pads, figées à l'ouverture), ouverture / fermeture, appui
   redirigé vers le vrai pad. Tests d'abord (toutes les grilles, ordre, plus de 8 sons, sons arrêtés qui restent, pads lumière exclus, verrouillé, bouton rouge de la vue).
2. Session MIDI : Shift tenu 0,3 s → vue ; appuis et LED passent par la vue ; relâchement → retour. Tests avec le faux transport.
3. Interface : la grille affiche la vue et le bandeau. À regarder à l'œil.
4. Guide, aide, PLAN ; essai sur l'APC.
