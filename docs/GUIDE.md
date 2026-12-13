# Lalabob — guide d'utilisation (une page)

Matériel de la troupe : **AKAI APC mini mk2** (grille + faders) et **Novation Launchpad Mini MK3** (grille, sans fader). La version complète est dans l'app : **Aide ▸ Aide de Lalabob** (⌘?). Pour apprendre en cinq minutes : **Aide ▸ Visite guidée**.

## Avant la représentation
Au lancement, la fenêtre **Bienvenue dans Lalabob** fait le point : **Avant de jouer** dit, pour le son, le contrôleur et la lumière, ce qui est
prêt (étiquette verte) et ce qui manque (une phrase dit quoi faire). À droite : la visite guidée, le spectacle d'entraînement et les 3 derniers
spectacles (clic = ouvrir). On la rouvre par **Fenêtre ▸ Bienvenue dans Lalabob** (⇧⌘1) ; « Afficher cette fenêtre au lancement » la désactive.

1. Brancher le contrôleur (Launchpad ou APC mini mk2) : dans la capsule d'état en haut à droite, le point du contrôleur passe au vert.
2. Choisir la **sortie audio** : clic sur la capsule d'état en haut à droite (Centre de contrôle) › Sortie audio.
3. Lumière avec LightKey : entrée **et** sortie « Lalabob Lumière » activées, contrôleur physique **désactivé**.
   Lumière pilotée par Lalabob (boîtier USB-DMX) : **LightKey fermé**, ou au moins sans qu'il pilote le boîtier (voir « Projecteurs pilotés par Lalabob »).
4. Ouvrir le spectacle (`.lalabob`). Un spectacle enregistré s'ouvre **verrouillé** : c'est le mode jeu.

## Jouer (cadenas fermé)
| Geste | Effet |
| --- | --- |
| Appui sur un pad du contrôleur | Lance le son (relance s'il joue déjà) ; sur les 2 colonnes de droite, allume ou éteint la lumière |
| Clic / double-clic à l'écran | Sélectionne / joue |
| ← → ↑ ↓ | Passe d'un pad à l'autre |
| Espace / Retour | Pause-reprise / lecture du pad sélectionné |
| **Échap** | **Tout arrêter** (fondu de 40 ms) |
| Menu **Jouer** | Les mêmes gestes à la souris : Lecture / Pause / Reprendre, Relancer, Arrêter le pad (le seul pad sélectionné), Tout arrêter, Noir. Marche cadenas fermé |
| **⌘,** | **Réglages** de l'app, propres à ce Mac : fenêtre Bienvenue au lancement, couleurs des LED du contrôleur, volume d'Apple Music (9e fader). La lumière d'un spectacle reste dans Spectacle › Réglages lumière… |
| Bouton ■ de la colonne / bouton rouge sous la colonne (APC) | Arrête tous les sons de cette colonne |
| Faders | Volume des sons, **le même dans toutes les grilles** (changer de grille ne le change pas) ; intensité des projecteurs pour les 2 colonnes de droite (propre à chaque grille) |
| Potard à côté du fader (colonnes sons) | **Filtre** : centre = son intact ; vers la gauche, il reste les basses ; vers la droite, il reste les aigus. Double-clic = retour au neutre en douceur (1,5 s). **Propre à chaque grille** : un son garde le filtre de sa grille, même si on en affiche une autre |
| ⌘1 … ⌘9 | Changer de grille |
| Boutons ronds à droite de l'APC | Changer de grille (Shift tenu : grilles 9 à 16). **Fixe** = grille affichée ; **clignotant** = une autre grille où un son joue encore |
| **Shift tenu** (APC) | **Pads en cours** : l'écran et les LED ne montrent plus que les sons en cours (lecture ou pause) et les lumières allumées **de toutes les grilles**, en haut de leur colonne. Un pad agit sur le vrai son (relance ou arrêt) ; le bouton rouge arrête la colonne ; relâcher Shift ramène la grille |

Un son ne s'arrête jamais tout seul. Débrancher le contrôleur ne coupe rien : les clics à l'écran continuent de marcher.

## Préparer (⌘L pour déverrouiller)
- **Ajouter un son** : glisser un fichier (Finder ou bibliothèque) sur un pad. ⌥-glisser = copier.
- **Bibliothèque** (à gauche) : des dossiers en favoris (+). Leurs sous-dossiers se déplient d'un clic ; la flèche › (ou un double-clic)
  **entre** dans un dossier, le fil d'Ariane en haut permet de remonter. La recherche fouille le dossier affiché et tous ses sous-dossiers ;
  chaque résultat dit où il est. Les dossiers ouverts sont retenus pour chaque favori.
- **Renommer** (titre, sous-titre, nom de colonne ou de grille) : double-clic ; tout le texte est sélectionné, taper le remplace, une flèche place le curseur pour compléter ; Entrée ou un clic ailleurs valide, Échap annule.
- **Éditer** : titre / sous-titre au double-clic, couleur, volume, élagage, fondus et boucle dans le panneau du bas. ⌘Z annule.
- **Sélection multiple** : Maj + clic ou Maj + flèches ; ⌘C ⌘X ⌘V ⌘D ⌫ agissent sur tout le groupe.
- **Grilles** : onglets en haut (+ ou ⌘T pour en ajouter, double-clic pour renommer).
- **Enregistrer** : ⌘S (sauvegarde automatique aussi). Les sons sont dans le fichier : copier le `.lalabob` suffit pour l'autre Mac.

## Deuxième fenêtre (autre écran)
**Fenêtre ▸ Nouvelle fenêtre du spectacle** (⌥⌘N) ouvre une copie du spectacle en cours, à poser sur un écran étendu (plein écran possible).
Les deux fenêtres sont **le même spectacle** : même grille affichée, même sélection, même cadenas, mêmes sons, faders et lumières ;
le contrôleur et ⌘Z agissent partout. Seuls la taille, la bibliothèque ouverte ou fermée et le Centre de contrôle sont propres à chaque fenêtre.
Fermer la copie ne coupe rien ; fermer le spectacle la ferme. Elle ne se rouvre pas toute seule au relancement.

## Grilles Apple Music
- **Créer** : bouton + des onglets › Apple Music (ou ⌥⌘T). Clic droit sur un onglet › Type de grille pour convertir (confirmation, ⌘Z).
- **Remplir** (déverrouillé, **Music ouvert**) : panneau de gauche, dossiers et playlists ; Maj-clic / ⌘-clic pour plusieurs morceaux, glisser
  sur une colonne Music : ils se rangent vers le bas puis dans la colonne suivante. ▶ = extrait de 30 s (sans toucher à Music). Onglet
  **Internet** : chercher dans tout Apple Music, « Ajouter… » ouvre le morceau dans Music (cliquer + pour l'ajouter à la bibliothèque).
- **Jouer** : appui (ou double-clic) = le morceau joue dans Music ; ré-appui = **arrêt** en fondu (1 s), l'appui suivant repart du début ; **pause** : barre du bas ou Espace (un appui sur un morceau en pause le reprend) ; un autre pad = fondu enchaîné ; ■ de la colonne =
  fondu de sortie ; Échap arrête tout. **Un seul morceau à la fois.** Volume : 9e fader de l'APC (volume général de Music).
- **Avant la représentation** : **télécharger** les morceaux (☁ sur un pad = Internet nécessaire ; « Télécharger les N » dans le panneau).
  « Introuvable » = le morceau n'est plus dans la bibliothèque : en glisser un autre.
- **Sur un autre Mac** : le même spectacle marche avec le même compte Apple Music. Chaque Mac numérote ses morceaux à sa façon : Lalabob retrouve donc
  chaque morceau d'après son **titre, son artiste, son album et sa durée** (une fois, puis il s'en souvient sur ce Mac). Il faut que le morceau soit dans
  la bibliothèque de ce Mac (ajouté, puis téléchargé) ; sinon il reste « Introuvable ».
- **Son de Music par Lalabob** (interrupteur du panneau, autorisation « enregistrement audio » la première fois) : le morceau sort par Lalabob,
  dans sa colonne : **fader, filtre, vumètre, sortie choisie dans Lalabob**, fondus sans à-coups. Si la capture s'arrête, Music redevient audible
  tout seul (et un message le dit). Un morceau protégé capté en silence désactive l'option.
- Droits : l'abonnement Apple Music est personnel ; une diffusion publique relève des droits de la troupe (SACEM).

## La lumière
Les **2 colonnes de droite** commandent les **projecteurs** : chaque pad est une **lumière** (« Plein feu »…), un appui
l'allume ou l'éteint, le **fader** règle l'**intensité**. Une lumière **allumée** a un contour, un halo et un bouton projecteur à
sa couleur ; **éteinte**, le bouton est atténué. Les lumières se préparent dans le logiciel des projecteurs (LightKey).

**Relier un pad aux projecteurs** (cadenas ouvert) :
1. Capsule d'état en haut à droite › tuile LightKey › **Relier aux projecteurs**.
2. Dans LightKey : clic droit sur la lumière › External Control › Add Trigger…
3. Appuyer sur le pad (ou cliquer son bouton projecteur). Quand les projecteurs répondent, le pad est **relié** : le nommer ; la case
   suivante est prête. Sinon cliquer **C'est relié**.
4. Fader d'intensité : « Add Trigger… » sur le réglage dans LightKey, puis bouger le fader.
5. **Terminer** (Échap reste « Tout arrêter »).

Chaque grille commande **ses propres lumières** : la même touche allume une lumière différente selon la grille affichée,
on relie donc chaque grille à part. Réglage avancé : clic droit sur l'onglet › **Canal des lumières** (les liaisons de la
grille sont alors à refaire).

**Mêmes lumières sur toutes les grilles** (Spectacle › Réglages lumière…, cadenas ouvert) : les colonnes lumière de la
grille affichée deviennent les mêmes partout (badge « Commune ») : on les relie une seule fois, et changer de grille ne change
pas la lumière. Ce qui occupait leur place dans les autres grilles est mis de côté et revient si on désactive l'option.

## Projecteurs pilotés par Lalabob (boîtier USB-DMX)
Pour une petite salle, Lalabob peut piloter lui-même la barre (Chauvet 4BAR LT BT : 4 projecteurs RVB), sans LightKey.
Chaque spectacle choisit son mode : **Logiciel lumière** (LightKey) ou **Projecteurs pilotés par Lalabob**. On peut revenir
de l'un à l'autre sans rien perdre.

**Mise en route** (une fois)
1. Brancher le boîtier USB-DMX et la barre. Sur la barre : MENU › `15Ch` › adresse de départ (celle de la troupe : **050**).
2. Spectacle › **Réglages lumière…** (cadenas ouvert) › **Projecteurs pilotés par Lalabob**. Régler l'**adresse**, le
   **boîtier de ce Mac** (retenu par Mac), le **fondu du noir** (1,5 s), l'**avance de la lumière** (0 par défaut) et
   **En quittant Lalabob** (fondu au noir par défaut ; sinon la lumière reste, car la barre garde sa dernière couleur).
3. **Essayer : 4 projecteurs en blanc** : les 4 projecteurs s'allument. Le point « lumière » de la capsule d'état (en haut à droite) dit l'état du boîtier ; le détail est dans le Centre de contrôle.

**Les pads lumière** décrivent un état des projecteurs, choisi dans le panneau du bas (à gauche l'aperçu du pad, au centre le type et ses choix, à droite les réglages) :
- **Couleurs** : *Chacun* (une couleur par projecteur) ou *Ensemble* (une seule) ; roue des couleurs (teinte + saturation), couleurs favorites du spectacle, **strobo** (arrêté par défaut), **fondu d'entrée**.
- **Alternance** : deux couleurs (⇄ pour les échanger) qui basculent au tempo du dernier son lancé (tempo détecté automatiquement ; sans tempo fiable, le tempo de repli du pad), ou au tempo de repli sans son.
- **Programme** : un des 12 programmes de la barre. **Sur le son** : la barre suit le son avec son micro.
- **Ambiance** : une lumière qui ne tient jamais en place, calculée par Lalabob : feu de cheminée, néon qui grésille, orage,
  sous l'eau, sous-bois, coucher de soleil, battement de cœur, enfer / volcan, rêve / flash-back, lampe torche (‹ › pour les essayer une à une). Cinq réglages :
  intensité, saturation (en baissant les couleurs pâlissent, à 0 % la lumière est blanche mais bouge toujours), vitesse,
  agitation (ampleur du vacillement, fréquence des éclairs…) et teinte (un feu plus rouge, une eau plus verte).
  « ↺ » (réglages d'origine) remet les valeurs de départ. Un spectacle qui contient une ambiance s'enregistre en **format 5** :
  mettre les deux Mac à jour ensemble.
- **Aperçu** (interrupteur du panneau) : chaque réglage s'applique tout de suite à la barre ; en quittant le pad, retour en fondu à la lumière d'avant.
- Un pad sans état précis allume les 4 projecteurs à la couleur du pad.

**En jeu** : un appui (ou double-clic) joue l'état du pad avec son fondu. Sous les colonnes lumière, clic droit sur la carte d'un fader
pour choisir son **rôle** : **Général** (intensité), **Couleurs** (fait tourner toute la roue), **Strobo**, ou Aucun. Il n'y a qu'un Général et
qu'un fader Couleurs pour tout le spectacle : changer de grille ne change jamais la lumière. La carte Général montre la mini-barre
(clic sur un projecteur = le couper ou le rallumer en fondu) et le bouton **Noir**. Sur l'APC, le bouton rond d'une colonne lumière = **Noir** (fondu).
Échap (Tout arrêter) ne touche jamais à la lumière.

⚠︎ **LightKey et Lalabob ne doivent jamais piloter le boîtier en même temps** : les deux envoient à la barre, sans aucune erreur
affichée, et la lumière devient imprévisible. En mode Projecteurs, fermer LightKey.
⚠︎ **Strobo** : jamais allumé par erreur (arrêté par défaut dans un nouvel état), mais à prévenir : les flashs rapides peuvent
déclencher des crises chez les personnes photosensibles. Prévenir la salle, et ne pas dépasser ce qu'on a essayé en répétition.
Si le boîtier est débranché en jeu, aucun son ne s'arrête ; la lumière reprend au rebranchement. Fenêtre › **Banc d'essai DMX** pour essayer canal par canal (il prend la main sur la sortie du spectacle tant qu'il est ouvert).

## En cas de problème
- **Projecteurs pilotés par Lalabob : rien ne s'allume** : point « lumière » de la capsule d'état en rouge ou ambre → boîtier débranché ou occupé ; vérifier l'adresse (barre et réglages identiques) et le mode 15Ch de la barre. Essayer « 4 projecteurs en blanc ».
- **La lumière fait des choses étranges** : LightKey est-il encore ouvert et relié au boîtier ? Le fermer.
- **Une lumière ne s'allume pas, ou s'allume puis s'éteint** : dans LightKey, le contrôleur est-il encore activé ? Le désactiver.
- **Les pads ne montrent jamais si la lumière est allumée** : sortie « Lalabob Lumière » activée dans LightKey ? Le **Banc d'essai lumière** (⌥⌘L) doit montrer une ligne « LightKey → » quand on allume une lumière.
- **Contrôleur absent** : le rebrancher, les LED reviennent seules ; en attendant, tout se joue à l'écran.
- **Sons manquants à l'ouverture** : un message les liste ; leurs pads restent muets.
- **Apple Music ne répond pas** : Music doit être ouvert (Lalabob ne l'ouvre jamais seul en scène). « Accès refusé » : Réglages Système ›
  Confidentialité et sécurité › Automatisation › Lalabob › Music. Le message exact s'affiche dans le panneau des playlists ou dans le Centre de contrôle (capsule d'état › Apple Music).
