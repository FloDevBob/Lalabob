# Akai APC mini mk2

Sources : protocole de communication Akai (APC mini mk2 Communication Protocol v1.0) et
[résumé de la communauté Bome](https://forum.bome.com/t/new-akai-pro-apc-mini-mk2-initial-led-mapping-summary/4752).
Les points marqués ⚠︎ sont à vérifier sur le matériel.

## Grille

Notes 0 à 63 : 0 en bas à gauche, 7 en bas à droite, 56 en haut à gauche, 63 en haut à droite.
Les appuis arrivent en Note On sur le canal 1 (0 en interne).

## LED

- Note On sur la note de la case ; **vélocité = couleur** de la palette ; **canal = comportement** :
  - canaux 0 à 6 (affichés 1 à 7) : luminosité de 10 % à 100 % ;
  - canaux 7 à 15 : pulsation puis clignotement à différentes vitesses ⚠︎ (valeurs exactes à confirmer).
- Un SysEx permet de fixer une couleur RVB libre par case : `F0 47 7F 4F 24 00 08 <pad> <pad> <R msb> <R lsb> <G msb> <G lsb> <B msb> <B lsb> F7` (chaque canal 0–255 coupé en poids fort 0/1 et 7 bits de poids faible) ⚠︎ **à valider sur le matériel**. Lalabob le propose en option : **« RVB libre (essai) »** dans le panneau de couleurs de l'en-tête (clic sur le nom du contrôleur). Par défaut : palette Akai. La pulsation reste celle de la palette (canal).
- **Boutons ronds sous les colonnes** (« track », notes 100 à 107) : LED rouge unique, **vélocité 1 = allumée, 0 = éteinte, 2 = clignotante** ⚠︎ (2 : d'après la doc d'Akai, à confirmer ; utilisé depuis le 05/12/2026 pour une colonne où un son joue) ; l'appui arrive en Note On (vélocité > 0). Lalabob les utilise comme boutons **stop de colonne** : allumés pour les colonnes son, éteints pour les colonnes lumière.
- **Boutons de scène** (colonne de droite, notes 112 en haut à 119 en bas) : Lalabob les utilise pour changer de grille (J9).
  LED d'une seule couleur, **turquoise** (et non vert comme l'annonce la doc d'Akai). Voir le relevé du 08/12/2026 ci-dessous.

## Faders

| Fader | CC | Usage dans Lalabob |
| --- | --- | --- |
| 1 à 8 | 48 à 55 ⚠︎ | Fader de la colonne correspondante (volume ou intensité) |
| 9 (master) | 56 ⚠︎ (canal 1) ou CC 7 canal 3 (ancien script) | **Volume d'Apple Music** (ADR 0009) ; ne bouge aucune colonne. Les deux messages sont acceptés tant que le relevé n'est pas fait |

macOS permet à plusieurs applications d'écouter le même contrôleur : Lalabob et le logiciel qui pilote
Apple Music lisent l'APC en même temps sans se gêner.

## Relevés à faire au jalon 2 (essai matériel)

- Nom réel du port vu par CoreMIDI : _à noter_ (la détection cherche « apc mini mk2 »).
- Réponse à la requête d'identité : _à noter_ ; Lalabob vérifie seulement le fabricant Akai `47`.
- Confirmer les CC 48 à 56 des faders ⚠︎ et les canaux de pulsation (le son en lecture utilise le canal 9).

## Confirmé en essai réel (01/11/2026)

- Les notes des pads suivent la disposition « 0 en bas à gauche, 63 en haut à droite, ligne par ligne » : les appuis sur les colonnes de droite ont donné les notes 6, 7, 14, 15, 22, 23, … 62, 63. Appui = Note On vélocité 127, relâchement = Note Off vélocité 0, canal 1.
- Le retour de LightKey utilise ces mêmes notes (voir `lightkey-feedback.md`).
- Non encore confirmés : les CC des faders (48 à 55 ⚠︎), le comportement des LED à pulsation et le SysEx RVB (voir ci-dessus).

## Confirmé en essai réel (08/12/2026) : boutons de scène et Shift

Relevé avec un petit outil d'essai (envoi direct par CoreMIDI, Lalabob fermé), port **« APC mini mk2 Control »**.
- **Appuis** : boutons de scène = notes **112** (en haut) à **119** (en bas), **Shift = note 122** ; appui = Note On 127, relâchement = Note Off 0, canal 1.
- **LED des boutons de scène** (Note On, canal 1) : **0 = éteinte, 1 = allumée fixe, 2 = clignotante** ; 3 à 127 = allumée fixe.
  Un seul clignotement, pas de pulsation ni de deuxième vitesse.
- **Le canal compte** : les mêmes messages sur le canal 10 sont **ignorés** (rien ne change). N'envoyer que sur le canal 1.
- **Shift n'a pas de LED commandable** : il reste éteint (valeurs 1 et 2 essayées).
- ⚠︎ **Messages perdus** : des LED envoyées très vite les unes après les autres (une par programme lancé coup sur coup) ne
  prenaient pas toujours ; l'état affiché devenait faux (une LED restait allumée après « éteinte »). Envoyer les 8 boutons
  avec 30 ms d'écart et répéter l'envoi 3 fois a donné un résultat juste à chaque fois. Cause exacte non trouvée ;
  à garder en tête si une LED de Lalabob reste dans un mauvais état.

## Matériel de la troupe

Contrôleurs confirmés (01/11/2026) : **AKAI APC mini mk2** et **Novation Launchpad Mini MK3** (voir `launchpad-mk3.md`).
