# Lexique de Lalabob

Les mots de l'interface, de l'aide et de la visite guidée. Décision du 27/11/2026 : **on parle de projecteurs et de
lumières, jamais de la machinerie**. LightKey, les notes MIDI, les CC et les canaux ne sont nommés que là où on en a
vraiment besoin : la mise en route (réglages de LightKey), le dépannage, le banc d'essai lumière, les infobulles
techniques. Les identifiants du code ne changent pas (`LightCue`, `isPaired`, `lightChannel`…).

## Lumière

| Dire | Ne plus dire | Sens |
|---|---|---|
| **une lumière** (« Plein feu », « Douche bleue ») | cue, commande lumière | Ce que lance un pad lumière : un état des projecteurs préparé dans le logiciel des projecteurs |
| **pad lumière** | cue, case de cue | Un pad qui allume ou éteint une lumière |
| **Allumée / Éteinte** | allumée / éteinte dans LightKey | Ce que le logiciel des projecteurs dit de la lumière |
| **Essayer la lumière** | Tester la cue | L'envoyer une fois, sans lancer le son du pad |
| **Nouvelle lumière** | Nouvelle cue, + Cue | Créer un pad lumière |
| **Relier aux projecteurs** (bouton **Relier** de l'en-tête) | Appairage, appairer | Apprendre au logiciel des projecteurs quel pad (ou quel fader) commande quelle lumière |
| **Reliée ✓ / Relié ✓**, **À relier** | Appairée, À appairer | État de cette liaison |
| **Délier** | Retirer l'appairage | Lalabob oublie la liaison (rien ne change dans le logiciel des projecteurs) |
| **C'est relié** | C'est appairé | Confirmer à la main quand le logiciel ne répond pas |
| **Intensité 75 %** | « 75 % · CC 54 » | Le fader d'une colonne lumière (le CC reste dans l'infobulle) |
| **Nouvel appui : laisse allumé / allume ou éteint** | allumer seulement / basculer à chaque appui | Ce que fait un nouvel appui sur un pad lumière |
| **le logiciel des projecteurs (LightKey)** | LightKey, partout | Nommer LightKey seulement pour le régler ou le dépanner |
| **LightKey ouvert** · **4 lumières reliées sur 6** | Liaison avec les projecteurs prête, port « Lalabob Lumière » actif | Carte « Éclairage » du panneau de repos (29/11/2026 : on ne dit plus « prête », Lalabob ne sait pas si LightKey écoute) |
| **Canal des lumières** (réglage avancé, menu de l'onglet) | Canal LightKey | Le canal MIDI d'une grille |
| **Mêmes lumières sur toutes les grilles** | Colonnes lumière communes | Option du spectacle |

## Projecteurs pilotés par Lalabob (DMX, J14)

| Dire | Ne plus dire | Sens |
|---|---|---|
| **Logiciel lumière** / **Projecteurs pilotés par Lalabob** | mode LightKey / mode DMX | Les deux choix du spectacle pour la lumière |
| **boîtier** (USB-DMX), **adresse** | interface FTDI, adresse de départ DMX | Ce qui relie le Mac à la barre ; l'adresse se règle sur la barre et dans les réglages |
| **Noir** | blackout | Tout éteindre en fondu (durée : « Fondu du noir ») |
| **Général** | master, gradateur | Rôle d'un fader : intensité de tous les projecteurs |
| **Couleurs** (rôle de fader) | rotation de teinte | Fait tourner toute la roue des couleurs |
| **Chacun / Ensemble** | per-head / global | Une couleur par projecteur, ou la même partout |
| **Alternance** | chase, bascule | Deux couleurs qui basculent au tempo du son |
| **Programme**, **Sur le son** | mode auto, mode sound | Programmes intégrés de la barre ; la barre suit le son avec son micro |
| **Ambiance** | effet, chase | Lumière animée calculée par Lalabob (feu, orage…) ; réglages : intensité, vitesse, agitation, teinte |
| **Aperçu** | live preview | Chaque réglage s'applique tout de suite à la barre |
| **Avance de la lumière** | latence, offset | Faire partir la lumière un peu avant le son |
| **En quittant Lalabob** | onQuit | Fondu au noir, ou laisser la lumière |
| **Essayer : 4 projecteurs en blanc** | test blanc | Vérifier la liaison avec la barre |

Tempo : on dit **tempo** (BPM dans l'infobulle seulement) ; « pas de tempo » quand la détection n'est pas sûre.

## Son (pour mémoire, inchangé)

pad, grille, colonne, fader, filtre, vumètre, cadenas (verrouillé / déverrouillé), Tout arrêter, Nouvel appui
(relancer / arrêter), bibliothèque, pré-écoute, spectacle d'entraînement, visite guidée.
