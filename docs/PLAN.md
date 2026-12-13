# Plan d'implémentation de Lalabob

Copie de travail du plan (version d'origine : https://claude.ai/artifact/UZQWshXj9GUVkjtFMFBJcm).
**Ce fichier fait foi pour les agents de code** : le mettre à jour quand un jalon avance ou qu'une décision change.

## Objectif

Une app macOS native, modulaire, maintenable et sûre, qui reproduit la maquette (voir `docs/DESIGN.md`).
8 jalons (J0 à J7) ; chacun livre une app qui se lance, des tests verts et un essai sur le vrai matériel.

## Décisions prises (30 octobre 2026)

| Sujet | Décision |
| --- | --- |
| Mac de régie | macOS 26 et 27 → cible macOS 26 minimum |
| Outils | Xcode 27.1, Swift 6.4 (mode Swift 6 strict), XcodeGen |
| Signature | Locale (« Sign to Run Locally »), sans compte Apple. Pas de notarisation pour l'instant |
| Logiciel lumière | LightKey, via un appareil MIDI virtuel créé par Lalabob (« Lalabob Lumière », source + destination du même nom). LightKey n'écoute que lui ; Lalabob relaie les appuis et faders et lit l'état des cues (ADR 0006, 01/11/2026) |
| Sortie audio | Une seule, choisie dans la barre d'en-tête parmi les sorties branchées |
| Pré-écoute | Sur cette même sortie, désactivée en mode Spectacle |
| Faders physiques | APC mini mk2 : faders 1–8 → faders de colonne. Le 9e est ignoré (mappé dans un autre logiciel pour le volume d'Apple Music ; CoreMIDI permet à plusieurs apps de lire l'APC) |
| Nouvel appui sur un son | Relance depuis le début (option par pad : arrêter). Un son en pause reprend |
| Code | Dépôt GitHub privé FloDevBob/Lalabob, une branche + une PR par tâche |

## Jalons

### J0 — Fondations ✅ (compile et se lance le 30/10/2026)
- Projet XcodeGen, package `LalabobKit` (6 modules), modèle + validation, pilotes Launchpad / APC, fenêtre grille vide, tests, `CLAUDE.md`, ADR, skills.
- Reste : `make test` vert sur Mac, fusion de la PR.

### J1 — Moteur audio 🟡 code terminé, essai matériel à faire (branche `j1/moteur-audio`)
**Avancement** — étape 1/3 ✅ moteur + tests hors ligne · étape 2/3 ✅ branchement `ShowController` · étape 3/3 ✅ interface (grille cliquable, sortie, Tout arrêter). **Reste : l'essai sur le vrai Mac de régie** (check-list ci-dessous), puis fusion de la PR.
- `LalabobAudio` : implémentation AVAudioEngine de `AudioEngineControlling`.
  - Un `AVAudioPlayerNode` par pad actif, un `AVAudioMixerNode` par colonne (fader) puis son filtre DJ (`AVAudioUnitEQ`, J7), un mixeur principal.
  - Lancer / relancer / pause / reprise / arrêter, boucle, élagage début–fin, fondus entrée / sortie.
  - Sons < 30 s préchargés en mémoire ; sons longs lus en flux.
  - « Tout arrêter » (Échap).
- Sélecteur de sortie audio dans la barre d'en-tête ; changement de sortie sans redémarrer ; survit au débranchement.
- Grille cliquable à la souris (mode Live) ; état de lecture visible sur les pads (lueur, barre de progression).
- **Terminé quand** : 16 sons simultanés sans craquement, déclenchement immédiat, tests de rendu hors ligne (fondus, élagage) verts.
- **Fait (étape 1)** : `AVAudioEngineController` (acteur), `ClipTiming`, `ClipRenderer` (élagage, fondus et gain « cuits » pour les sons < 30 s), `RetriggerAction`, `AudioOutputDevices` (CoreAudio), `SilentAudioEngine`. 32 tests verts (cible `LalabobAudioTests`, rendu hors ligne).
- **Fait (étape 2)** : `ShowController` envoie ses commandes au moteur par une file unique (ordre garanti) ; mode Édition / Live (`press(at:)`), `stopAll`, `setColumnLevel` (borné 0…1, renvoyé à chaque changement d'onglet), `selectOutput` (mémorisée dans `UserDefaults`), état de lecture observable (`playback`), `loadTrialSounds()` (sons d'essai en attendant le glisser-déposer du J4). 12 tests verts (cible `LalabobEngineTests`, faux moteur).
- **Fait (étape 3)** : en-tête avec sélecteur de sortie, bascule Édition / Live, « Tout arrêter » (Échap), bouton provisoire « Sons d'essai » (charge `Application Support/Lalabob/Audio` du conteneur de l'app) ; pads avec contour + halo + barre de progression (lecture), contour atténué + icône pause (pause) ; fader de colonne provisoire (curseur horizontal, le fader vertical viendra au J5) ; menu contextuel Pause / Arrêter. `App/` ne dépend que d'Engine et Design (types audio réexportés par `LalabobEngine/LiveAudio.swift`).
- **Essai matériel J1 (à cocher)** : ☐ 16 sons simultanés sans craquement (Instruments si doute) ☐ déclenchement sans retard audible ☐ pause / reprise, relance, boucle, fondus, élagage (à régler dans `show.json` en attendant le J5) ☐ changement de sortie en cours de lecture ☐ débranchement de la sortie choisie : le son continue sur la sortie par défaut ☐ Échap coupe tout ☐ fader de colonne.
- **Choix / limites connus** : fondu de sortie ignoré pour les boucles ; sons longs lus en flux avec fondus par volume du lecteur (pas de test hors ligne) ; « Tout arrêter » coupait net (corrigé le 01/11 : fondu d'arrêt de 40 ms, voir J6) ; reprise après changement de sortie implémentée mais à essayer sur le vrai matériel ; en rendu hors ligne un `play()` peut démarrer un bloc trop tard sans pause préalable (géré dans `renderOffline`) — à surveiller en temps réel (latence de déclenchement).
- **Note outillage (Xcode)** : après l'ajout d'un fichier source, `touch Packages/LalabobKit/Package.swift` force Xcode à relire le package (sinon « Cannot find … in scope »).
- **Note outillage** : `swift test` en terminal échoue (toolchain sans module Testing, cache bloqué par le bac à sable) → lancer les tests via Xcode (schéma `LalabobAudioTests`).

### J2 — Contrôleurs 🟡 code terminé, essai matériel à faire (branche `j2/controleurs`, empilée sur `j1/moteur-audio`)
**Avancement** — étape 1/3 ✅ détection · étape 2/3 ✅ session CoreMIDI · étape 3/3 ✅ appuis, faders, LED, reconnexion. **Reste : l'essai sur Launchpad et APC** (check-list ci-dessous).
- **Fait (étape 3)** : `ControllerSession` (détecte le contrôleur, l'écoute, envoie `connectionMessages` puis les LED, traduit appuis et faders, se reconstruit au rebranchement), `LEDPlanner` (case vide éteinte, pad à sa teinte, son en lecture qui pulse, son en pause atténué ; seules les LED qui changent sont renvoyées), `ShowController.connectedController`, indicateur dans l'en-tête. Un appui sur le contrôleur joue toujours, même en mode Édition. Débrancher ne coupe aucun son (testé). 27 tests Engine verts avec un faux transport.
- **Essai matériel J2 (à cocher)** : ☐ Launchpad : mode Programmeur, 4 coins allumés au bon endroit, appui = bon son ☐ APC : idem + faders 1–8 bougent les colonnes de l'écran, le 9e ne fait rien ☐ les 16 teintes à côté de l'écran (ajuster `LaunchpadDriver.sevenBit` / palette APC) ☐ le son pulse sur la LED pendant la lecture ☐ débrancher / rebrancher en jouant : le son continue, les LED reviennent ☐ un autre logiciel écoute toujours l'APC (volume Apple Music) ☐ relever la réponse d'identité (octets famille) et les noms de ports réels, les noter dans `docs/hardware/`.
- **Limites connues J2** : pas de message de déconnexion propre à la fermeture de l'app (le Launchpad reste en mode Programmeur jusqu'au débranchement) ; les faders physiques « sautent » à la valeur de l'écran quand on change d'onglet (pas de prise en main progressive) ; relâchement des pads ignoré (utile au J3, comportement « maintenu ») ; `CoreMIDISession` sans test automatique.
- **Fait (étape 2)** : `UMP` / `UMPDecoder` (codec pur octets ⇄ paquets universels, SysEx découpé en 6 octets et reconstitué entre deux envois ; 15 tests), protocole `MIDITransport` (sources, destinations, écoute, envoi, changements), `CoreMIDISession` (acteur : client, port d'entrée UMP, port de sortie, envoi par `MIDISendEventList`). **`CoreMIDISession` n'a pas de test automatique** (il faut du MIDI réel) : à essayer avec un contrôleur branché ; les tests de l'orchestration utiliseront un faux transport.
- **Fait (étape 1)** : `ControllerModel.detect(portName:)`, `isControlPort(named:)` (Launchpad : port MIDI, pas DAW), `isConsistent(with:)` (fabricant Novation `00 20 29` / Akai `47`). Les octets « famille » de la réponse d'identité ne sont pas encore connus : à relever sur le matériel (journaliser la réponse), puis à ajouter ici et dans `docs/hardware/`.
- `LalabobMIDI` : session CoreMIDI dans un `actor` (sources, destinations, notifications de branchement).
- Détection automatique par requête d'identité → `ControllerModel` → pilote.
- Appui pad → `ShowController` → son ; LED synchronisées avec l'écran (RVB sur Launchpad, palette + canal sur APC).
- APC : faders 1–8 → niveaux de colonne.
- Reconnexion à chaud sans arrêter le son.
- **Terminé quand** : sur chaque contrôleur disponible, un appui joue le bon son, les LED ont les couleurs de l'écran, les faders de l'APC bougent ceux de l'écran, y compris après débranchement. Points ⚠︎ de `docs/hardware/` vérifiés.

### J3 — Lumière (LightKey) 🟡 code terminé, essai réel à faire (branche `j3/lumiere`, empilée sur `j2/controleurs`)
> **Remplacé par le J7 (ADR 0006, 01/11/2026)** : LightKey n'écoute plus le contrôleur, Lalabob relaie tout. Cette section garde l'historique ; les cases d'essai ci-dessous sont reprises dans le J7.
**Décision du 30/10/2026 (ADR 0004)** : les notes des pads sont déjà mappées dans LightKey, qui écoute directement le contrôleur. **Pas de traduction.**
- Appui physique sur un pad lumière : rien côté Lalabob (LightKey le reçoit). LED : couleur du pad, en permanence.
- Clic à l'écran (Live) : la même note que le contrôleur est envoyée sur le port virtuel « Lalabob Lumière » (Note On 127, Note Off après 100 ms) ; note du contrôleur connecté ou du dernier connu.
- Couleur des pads lumière : via l'inspecteur minimal du J4.
- **Fait** : source virtuelle dans `CoreMIDISession` (identifiant unique conservé), `MIDITransport.sendLighting`, `ShowController.lightPresses` + `lastControllerModel`, `ControllerSession.watchLightPresses`. 6 tests (`LightingTests`).
- **Essai réel (à cocher)** : ☐ LightKey voit « Lalabob Lumière » ☐ ajouter ce port à l'écoute dans LightKey avec le même mapping ☐ un clic à l'écran déclenche la cue ☐ un appui physique ne la déclenche qu'une fois.
- ~~Abandonné : faders lumière en CC~~ → **repris le 01/11/2026** (voir J6) ; abandonné : retour LED de LightKey, comportements impulsion / bascule / maintenu côté Lalabob.

### J4 — Édition et spectacles · palier « utilisable en répétition » 🟡 code terminé, essai réel à faire (branche `j4/edition-spectacles`, empilée sur `j3/lumiere`)
**Avancement** — étape 1/4 ✅ édition + ⌘Z dans `ShowController` · étape 2/4 ✅ format `.lalabob` + import des sons · étape 3/4 ✅ interface (onglets, inspecteur minimal, glisser-déposer, raccourcis, bibliothèque) · étape 4/4 ✅ document, sauvegarde auto, contrôleur partagé entre fenêtres. **Reste : essai réel** (check-list ci-dessous), surtout ouverture sur l'autre Mac.
- **Fait (étape 1)** : `ShowEditing.swift` — placer (type de colonne vérifié), nouvelle cue, vider, déplacer / échanger, ⌥-dupliquer (case vide), couper / copier / coller (nouvel identifiant), ⌘D (case libre en dessous), inspecteur (titre, sous-titre, teinte, intensité LED ; 80 caractères max), onglets (ajouter ≤ 64, renommer, réordonner, supprimer sauf le dernier). Tout passe par `commit` : une annulation par opération, aucune si rien ne change, onglet affiché toujours valide. Moteur : un pad déplacé pendant sa lecture continue (relancé à sa position, micro-coupure possible). 24 tests Engine + 1 test audio.
- **Fait (étape 2)** : `ShowPackage` (LalabobModel) — paquet `show.json` (JSON trié, lisible) + `Audio/` ; lecture = décodage + `validate()`, `show.json` limité à 10 Mo, noms dangereux de `Audio/` ignorés, sons manquants signalés sans bloquer l'ouverture, réécriture qui conserve les sons existants. `AudioClip.safeFileName` / `uniqueFileName`. `AudioImporter` (Engine) — copie (clone APFS) dans le dossier de travail, même fichier = pas de doublon, homonyme = « nom 2 », formats audio seulement ; pad pré-rempli (titre = nom, teinte stable). `ShowController.dropAudioFile`. 18 tests modèle + 7 tests Engine.
- **Fait (étape 3)** : `App/` découpé (`HeaderView`, `GridView`, `InspectorView`, `LibraryView`, `LalabobCommands`). Onglets : pastille numérotée, nom, nombre de pads, + / ⌘T, double-clic pour renommer, glisser pour réordonner, menu contextuel ; ⌘1…⌘9 (menu Grilles). Grille : glisser un pad = déplacer / échanger, ⌥ = dupliquer (badge « Copie »), dépôt d'un fichier du Finder ou de la bibliothèque = import + pad ; ⌘X / ⌘C / ⌘V / ⌫ quand la grille a le focus, ⌘D dans le menu Édition. Inspecteur minimal (mode Édition) : titre, sous-titre, 16 pastilles, intensité LED, actions ; case lumière vide → « Nouvelle cue ». Bibliothèque : recherche, dossiers favoris (signets sandbox), sons avec durée, point turquoise si déjà utilisé. `AudioLibrary` / `LibraryController` (Engine) : 14 tests. Pas encore de pré-écoute (à placer au J5 avec l'inspecteur complet).
- **Fait (étape 4)** : `DocumentGroup` + `LalabobDocument` (`ReferenceFileDocument`, type `fr.flodevbob.lalabob.show`, extension `.lalabob`, paquet déclaré dans `project.yml`). SwiftUI enregistre en arrière-plan : le document lit une copie verrouillée du spectacle (`ShowMirror`, tenue à jour par `ShowController.onShowChange`). Sons : copiés à l'ouverture dans un dossier de travail (caches de l'app), les imports y arrivent, l'enregistrement n'ajoute au paquet que les nouveaux. Sauvegarde automatique de macOS (déclenchée par l'annulation). Une fenêtre = un `ShowController` = un moteur audio ; une seule `ControllerSession` pour l'app, rattachée à la fenêtre active (`attach` / `detach`), sans arrêter les sons des autres fenêtres. Sons manquants signalés à l'ouverture. Boutons et dossier « Sons d'essai » retirés. 6 tests (`MultiDocumentTests`, `ShowMirrorTests`).
- **Essai réel J4 (à cocher)** : ☐ nouveau spectacle → glisser des sons du Finder et de la bibliothèque → ⌘S → fermer → rouvrir : tout est là ☐ copier le `.lalabob` sur l'autre Mac et l'ouvrir ☐ ⌘Z / ⇧⌘Z sur chaque opération ☐ ⌥-glisser = copie ☐ onglets : ajout, renommage, réordonnancement, ⌘1…⌘9 ☐ deux spectacles ouverts : le contrôleur suit la fenêtre active, aucun son ne s'arrête en changeant de fenêtre ☐ sauvegarde automatique (quitter sans ⌘S puis rouvrir).
- **Limites connues J4** : les niveaux de fader ne marquent pas le document comme modifié (enregistrés avec la modification suivante) ; à l'ouverture, les sons sont recopiés dans le dossier de travail (quelques secondes pour un très gros spectacle) ; les sons retirés de la grille restent dans le paquet ; pas de pré-écoute (J5).
- **Cadenas (décision du 30/10/2026)** : remplace Édition / Live. Verrouillé = on joue (clic = appui), bibliothèque et inspecteur masqués, toute édition refusée **dans `ShowController`** (y compris ⌘Z) avec un bandeau ; déverrouillé = clic sélectionne, double-clic écoute. Spectacle enregistré → s'ouvre verrouillé ; nouveau → déverrouillé. ⌘L. 13 tests (`LockTests`). Couvre l'essentiel du « mode Spectacle » prévu au J6.
- Inspecteur minimal (décision du 30/10/2026) : titre, sous-titre, 16 pastilles de couleur, intensité LED, pour tous les pads (sons et lumière). Forme d'onde, élagage, fondus : J5.
- Document `.lalabob` (`FileDocument`, paquet : `show.json` + dossier `Audio/` où les sons sont copiés), `Show.validate()` à l'ouverture.
- Onglets de grilles (ajout, renommage, réordonnancement), raccourcis ⌘1…⌘9.
- Bibliothèque de fichiers à gauche (signets de portée sandbox), recherche, glisser-déposer vers les pads.
- Réagencement : glisser = déplacer / échanger, ⌥-glisser = dupliquer, ⌘X/C/V/D, ⌫, ⌘Z via `UndoManager`.
- Édition titre / sous-titre / couleur ; sauvegarde automatique.
- **Terminé quand** : la troupe monte un spectacle complet et le rouvre sur l'autre Mac.

### J5 — Inspecteur et design final 🚧 (branche `j5/inspecteur-design`, empilée sur `j4/edition-spectacles`)
**Avancement** — étape 1/5 ✅ icônes Iconoir + police Fredoka (ADR 0005) · étape 2/5 ✅ réglages audio du pad (élagage, fondus, boucle, nouvel appui) + forme d'onde (Accelerate, cache) · étape 3/5 ✅ inspecteur complet (transport, forme d'onde, poignées, tête de lecture ; pad lumière : Tester) · étape 4/5 ✅ pré-écoute dans la bibliothèque · étape 5/5 ✅ fader vertical, égaliseur des pads, accessibilité (vumètre réel reporté). **Reste : validation côte à côte avec la maquette et essai réel.**
- **Fait (étape 2)** : `AudioClip.trimmed` / `withFades` (bornés au fichier, poignées qui ne se croisent pas, fin du fichier = pas de fin), `ShowController.setTrim` / `setFades` / `setLoops` / `setRetrigger` (⌘Z, refusés si verrouillé), `Waveform.analyze` (pics par blocs avec `vDSP_maxmgv`, fichier jamais chargé entier), `WaveformStore` (mémoire + disque, clé chemin + taille + date). Moteur : modifier les réglages d'un pad qui joue ne coupe plus son son (nouveaux réglages au prochain appui). 4 + 6 + 4 tests.
- **Fait (étape 3)** : `InspectorView` en trois panneaux — transport (Lecture / Relancer, Pause / Reprendre, Stop, temps écoulé / durée utile, badge « En pause », nom + format du fichier via `AudioFileInfo.describe`, fondus avec durée, boucle, nouvel appui), `WaveformEditor` (zones élaguées assombries, poignées déplaçables = une modification annulable au relâchement, courbes de fondu en pointillés, tête de lecture, accessible au clavier / VoiceOver), pad lumière (bouton Tester, rappel de la note envoyée à LightKey), apparence (titre, sous-titre, 16 teintes, intensité LED). 3 tests (`AudioFileDescriptionTests`). **Rendu à valider à l'œil dans l'app** (glisser des poignées, tête de lecture).
- **Fait (étape 4)** : zone de pré-écoute en bas de la bibliothèque (bouton lecture / stop, nom, mini forme d'onde avec avancement) ; double-clic sur un son = pré-écoute. `AudioPreviewing` / `AVAudioPreviewer` (`AVAudioPlayer`, joue sur la sortie choisie pour le spectacle, séparé du moteur : pas de fader ni de pad), `PreviewController` (un son à la fois, refusé et arrêté si verrouillé, erreur affichée, « Tout arrêter » l'arrête aussi). 7 tests avec faux lecteur ; **le vrai lecteur n'a pas de test automatique** (à écouter : la sortie choisie est-elle respectée ?).
- **Fait (étape 5)** : `VerticalFader` (rail, poignée blanche arrondie, valeur en dB via `Gain.formatDecibels`, double-clic = 80 %, réglable au clavier / VoiceOver, actif même verrouillé), `MiniEqualizer` animé sur les pads en lecture (figé en pause), 4 tests d'affichage des dB. **Reporté : le vumètre.** Il faut mesurer le vrai signal de chaque colonne dans le moteur audio (tap sur les mélangeurs, calcul de crête sans verrou ni allocation côté audio) ; un vumètre factice serait trompeur sur scène. À faire au J6 avec les tests de charge. **Non fait aussi** : badge « ON » des cues lumière (l'état de LightKey n'est pas connu de Lalabob, ADR 0004) ; contrastes à auditer (sous-agent d'accessibilité Xcode disponible).
- **Décision du 30/10/2026** : icônes **Iconoir** au lieu de Phosphor (ADR 0005).
- **Fait (étape 1)** : 25 icônes en SVG (23 Iconoir + projecteur et cadenas ouvert dessinés), `Icon`, `IconLabel`, `Button(…, icon:)`, Fredoka enregistrée au lancement (`Fonts.register()`), licences livrées ; tous les symboles système de l'app remplacés. 27 tests (`LalabobDesignTests`).
- Panneau du bas : nom du fichier, fondus, boucle, nouvel appui, forme d'onde (pics calculés avec Accelerate, cache disque), poignées d'élagage, tête de lecture, lecture / pause / stop.
- Palette 16 teintes, intensité LED, police Fredoka (logo), icônes Iconoir + projecteur sur mesure, animations, accessibilité (VoiceOver, contrastes).
- **Terminé quand** : l'app est fidèle à la maquette, validée côte à côte.

### J5b — Inspecteur compact (branche `j5b/barre-propertes-compacte`, empilée sur `j5/inspecteur-design`)
**Décision du 31/10/2026** : le panneau du bas construit au J5 (étape 3) grandissait librement et dupliquait
le titre/sous-titre (en-tête + champs toujours visibles). Nouvelle version, dans l'esprit de la maquette
mise à jour le même jour : hauteur plafonnée à `Metrics.inspectorHeight` (196 px, ≈ 1/5 d'une fenêtre de
régie), titre et sous-titre éditables en double-cliquant dans l'en-tête (plus de champs séparés), contrôles
réduits (`controlSize(.mini)`), ligne de métadonnées et rappel « Glissez les poignées » retirés.
- **Fait** : `InspectorView.swift` réécrit (en-tête `InspectorHeader` avec édition par double-clic,
  `TransportPanel` et `AppearancePanel` compactés, `LightPanel` resserré) ; `Metrics.inspectorHeight` ajouté
  (`LalabobDesign/Theme.swift`). Aucun test automatique touché (pas de cible de tests sur `App/`).
- **Non compilé** : écrit sans Mac, comme indiqué dans `CLAUDE.md`. Relecture attentive faite (accolades et
  parenthèses comptées, API de `ShowController` vérifiées dans leurs fichiers sources), mais à compiler et
  essayer dans Xcode avant de fusionner.
- **Essai à faire** : ☐ ça compile ☐ le panneau ne dépasse pas ~196 px même avec un titre long ☐ double-clic
  sur le titre puis sur le sous-titre : édition, Entrée valide, Échap annule, un clic ailleurs valide aussi
  ☐ fondu entrée/sortie : interrupteur et réglage fin de la durée toujours accessibles ☐ pad lumière : Tester,
  couleur, intensité LED ☐ au clavier / VoiceOver, les boutons et champs restent accessibles.
- **Limite connue** : à la taille minimale de la fenêtre (1100 × 720), 196 px représente plus que 1/5 de la
  hauteur (≈ 27 %) ; la proportion visée (1/5) correspond à une fenêtre de régie d'environ 950–1000 px de haut.

### J5c — Inspecteur « solution B » (branche `j5c/inspecteur-solution-b`, empilée sur `j5b/barre-propertes-compacte`)
**Décision du 31/10/2026** : parmi les pistes A / B / C / D de la maquette, on implémente la **B** (deux bandes).
- **Bande du haut (52 px)** : transport (lecture/relance, pause, stop, boucle, temps, badge « PAUSE ») · titre et
  sous-titre (double-clic) · nom du fichier d'origine · « Nouvel appui » (Relancer / Arrêter) ·
  **couleur = un seul bouton (pastille de la teinte en cours, sans son nom) qui ouvre un popover** (16 teintes + intensité LED) · menu Actions.
  Filets verticaux entre les groupes sans rapport.
- **Bande du bas (120 px)** : **jauge de volume du pad** (−60…+12 dB, valeur en dB, double-clic = 0 dB) + forme d'onde
  pleine largeur. Total ≈ 195 px (≤ `Metrics.inspectorHeight`).
- **Fait** : `AudioClip.gainRange` / `withGain`, `ShowController.setGain` (⌘Z, refusé si verrouillé),
  `Gain.gaugePosition` / `decibels(forGaugePosition:)` / `formatDecibels(db:)`, `Surface.loopAccent`,
  `InspectorView.swift` réécrit. Tests écrits d'abord : `ClipSettingsTests` (+2), `ClipEditingTests` (+2),
  `TrackGainGaugeTests` (+5).
- **Écarts avec la maquette B (à valider)** : (1) **Fondus** : absents de la maquette ; réglés **sur l'onde** (puces sous la courbe + poignée de durée, repris de J5b, décision du 31/10) — le popover « Fondus » est supprimé ;
  (2) **Couper / Copier / Coller / Dupliquer / Vider** regroupés dans un menu « Actions » (raccourcis inchangés) ;
  (3) pastille de position (C2·L5) retirée de l'en-tête, gardée en infobulle ; (4) pas de chevron système (Iconoir
  uniquement) : petit chevron dessiné ; (5) jauge de 46 px de large (au lieu de 34) pour tenir « −12,0 dB ».
- **Volume du pad en direct (31/10/2026)** : la jauge agit **pendant la lecture**. Le volume n'est plus « cuit » dans les
  échantillons : chaque voix a un nœud de gain (`AVAudioUnitEQ`, `globalGain`), réglable en direct et capable de dépasser 0 dB
  (jusqu'à +12 dB, ce que le volume d'un lecteur 0…1 ne permet pas). Pendant le glisser, chaque position part au moteur
  (`ShowController.previewGain` → `AudioEngineControlling.setPadGain`, sans écrire dans le spectacle) ; au relâchement,
  `setGain` valide la valeur (une seule annulation). Un changement de volume dans le spectacle (annulation comprise)
  ne recharge ni ne relance le son. 14 tests (`PadGainTests`, `ClipEditingTests`).
- **Limites connues** : à la largeur minimale de fenêtre, l'en-tête est
  dense (le nom de fichier est tronqué en premier) ; le clic simple sur la jauge ne déplace pas la poignée (glisser
  seulement, pour que le double-clic reste fiable).
- **Retouches du 31/10/2026 (retour d'essai)** : (a) fondus remis **sur l'onde** (`WaveformEditor` de J5b, `AudioLibrary.formatFade` + 5 tests
  repris) ; (b) lecture / pause / stop / boucle **regroupés** dans une capsule ; (c) **nom de la teinte retiré** du bouton couleur
  (reste lu par VoiceOver et en infobulle sur chaque pastille). Aperçu Xcode « Inspecteur — pad son » ajouté.
- **Correction au passage** : la version J5b utilisait `Color(hex:)` (interne à `LalabobDesign`) depuis `App/` — erreur de
  compilation latente, supprimée par cette réécriture.
- **Non compilé** : écrit sans Mac. `swift` n'est pas disponible ici, les tests n'ont **pas** été exécutés.
- **Essai à faire** : ☐ ça compile ☐ `make test` vert (nouveaux tests inclus) ☐ la barre ne dépasse pas ~196 px
  ☐ double-clic titre / sous-titre : édition, Entrée valide, Échap annule ☐ pause : le bouton s'ambre + badge PAUSE,
  reprise ok ☐ boucle ☐ « Nouvel appui » Relancer / Arrêter se comporte comme annoncé sur un pad qui joue
  ☐ popover couleur : choisir une teinte met la LED du contrôleur à jour ; l'intensité LED aussi ☐ popover Fondus
  ☐ jauge : glisser = une seule annulation (⌘Z), double-clic = 0 dB, effet audible au prochain appui
  ☐ pad lumière : Tester, couleur ☐ case vide : Coller dans le menu Actions ☐ VoiceOver : jauge ajustable.

### J6 — Fiabilisation et livraison · palier « prêt pour le spectacle »
- ~~Vumètre réel par colonne~~ ✅ fait (01/11/2026, voir ci-dessous). Mode Spectacle : fait au J4 sous forme de cadenas (voir J4) ; reste à verrouiller aussi la pré-écoute. Tests de charge et d'endurance (3 h), scénarios de panne (contrôleur, carte son, LightKey), journal `OSLog`.
- Installation sur les deux Mac de régie, guide d'utilisation d'une page.
- **Terminé quand** : une répétition générale se déroule sans incident.

### J7 — Appairage lumière et retour de LightKey 🟡 code terminé, essai réel à faire (branches `j7/…`, empilées sur `j6/curseurs-infobulles`)
Plan détaillé : `docs/plan-appairage-lumiere.md` ; décision : **ADR 0006** (remplace la 0004) ; relevé : `docs/hardware/lightkey-feedback.md`.
**Avancement** — étape 0 ✅ relevé (cas A) · étape 1 ✅ relais · étapes 2 et 3 ✅ état sur pads et LED · étape 4 ✅ mode d'appairage (+ faders) · **étape 5 : essai réel sur le Mac de régie** (check-list du plan détaillé).
**Reste du J7** : essai réel ; fixtures Swift d'après le journal brut (`lightkey-feedback-session-2026-11-01.txt`) ; relever « cue supprimée » et le retour éventuel d'un fader ; comportement à la fermeture de LightKey (rien ne le signale en MIDI).
**Branches** : `j7/relais-lumiere` (banc d'essai, relevé) → `j7/etat-lumiere` → `j7/relais-physique` → `j7/mode-appairage` → `j7/appairage-faders` → `j7/icone-app` → `j7/documentation`.
**Historique détaillé des étapes** (ce qui suit est le journal de bord, dans l'ordre où les choses ont été faites ; les mentions « à retirer » ou « pas encore » y sont des états passés).
- **Fait (01/11/2026)** : destination virtuelle **« Lalabob Retour Lumière »** (`CoreMIDISession`, identifiant unique conservé), flux
  `MIDITransport.lightingFeedback` (séparé de `incoming`), journal `OSLog` (sous-système `fr.lalabob.app`, catégorie `lighting`) des **mots UMP bruts**
  (`UMPDescription`) : on voit ce que `UMPDecoder` écarte. Rien n'était branché sur l'interface ni sur les sons à ce stade. 5 tests (`UMPDescriptionTests`) ; 204 tests Engine verts.
- **Banc d'essai lumière (01/11/2026, demande de l'utilisateur)** : fenêtre **Fenêtre ▸ Banc d'essai lumière** (⌥⌘L) pour essayer l'appairage sans Terminal : état du contrôleur et des
  deux ports, grille 8×8 (clic = Note On tant que le bouton est enfoncé, numéros de note, retour de LightKey affiché sur la case), journal en direct (contrôleur / vers LightKey /
  de LightKey, **Copier**), canal d'envoi réglable (1–16, répond à la question ouverte 1), option **relais d'essai** des appuis physiques sur les colonnes lumière (jamais les colonnes sons) — retirée à l'étape 1 : le relais est devenu permanent.
  `LightingTestBench` (Engine, inactif fenêtre fermée : aucun coût en scène) ; tout l'envoi vers LightKey passe par une seule file (`sendToLightKey`). 7 tests (`LightingTestBenchTests`).
  **À essayer** : ouvrir la fenêtre, cliquer une case, voir la note partir ; appuyer sur un pad ; déclencher une cue dans LightKey et lire le retour.
- **Relevé fait (01/11/2026) → cas A** (voir `docs/hardware/lightkey-feedback.md`) : LightKey répond **seulement** à la destination du **même nom que l'entrée** (« Lalabob Lumière ») ;
  retour = Note On vélocité 127 (cue allumée) / Note Off vélocité 0 (éteinte), canal 1, notes de la disposition APC ; une **rafale d'état complet** à l'ouverture du spectacle ; une cue en éteint d'autres → un Note Off
  par cue éteinte ; chaque Note On **bascule** la cue. Pas de couleur dans le retour. **Conséquences** : la destination « Lalabob Retour Lumière » est inutile (retirée à l'étape 1) ; un double envoi
  (LightKey qui écoute aussi l'APC) bascule deux fois = aucun effet visible, piège à éviter ; le canal 16 dédié est à reconsidérer (le retour revient sur le canal appris, ici 1).
- **Étapes 2 et 3 — état des cues sur les pads (01/11/2026, branche `j7/etat-lumiere`)** : le retour de LightKey (cas A) alimente `ShowController.lightStates`
  (`LightState` : inconnu / éteint / allumé, jamais enregistré, **par case** : c'est la note du contrôleur, la même sur toutes les grilles). Le **dernier message gagne** (une rafale de couleur ne change rien).
  `ControllerDriver.lightFeedback(for:)` (pilote pur : Note On > 0 = allumée, Note Off = éteinte, canal ignoré), `ControllerSession` tient l'état pour tous les spectacles et le donne à chaque fenêtre rattachée.
  **LED** (`LEDPlanner`) : cue allumée = pulsation, éteinte = teinte atténuée (25 %), inconnue = comme avant. **Pad** (`GridView`) : cue allumée = contour et halo à la couleur vive, ampoule vive ; éteinte = ampoule
  atténuée ; inconnue = rien ; VoiceOver lit « Allumée / Éteinte ». `isPaired` n'existait pas encore (ajouté à l'étape 4). **Non fait** : état remis à « inconnu » à la fermeture de
  LightKey (impossible à détecter par MIDI) ; ne jamais en déduire « allumé » d'un envoi (LightKey n'a pas toujours répondu, voir relevé). 6 tests Engine, 4 tests pilotes ; 217 Engine et 43 pilotes verts.
  **À essayer** : lancer une cue dans LightKey (pad allumé à l'écran, LED qui pulse), l'éteindre, ouvrir le spectacle LightKey (rafale d'état), deux fenêtres.
- **Étape 1 — relais des appuis physiques (01/11/2026, branche `j7/relais-physique`, ADR 0006)** : un appui sur une colonne lumière est **relayé** à LightKey (Note On vélocité 127 à l'appui, Note Off au relâchement réel,
  canal 1) et ne passe plus par `pressFromController` (aucun son touché) ; les **faders physiques** des colonnes lumière sont relayés (CC du pilote, une valeur identique n'est pas répétée). Le port « Lalabob Retour Lumière »
  est **supprimé** (un seul appareil « Lalabob Lumière », source + destination du même nom). Le canal 16 est abandonné. Le relais ne dépend plus du banc d'essai (option retirée ; le banc garde un canal pour ses propres clics).
  **Prérequis côté LightKey** : n'écouter que « Lalabob Lumière » (contrôleur physique désactivé), sinon chaque cue bascule deux fois. 217 tests Engine verts.
  **À essayer** : APC débranché de LightKey ; un appui sur un pad lumière lance la cue **une seule fois** ; fader 7 / 8 ; aucun son ne s'arrête ; débrancher l'APC : les clics à l'écran marchent encore.
- **Étape 4 — mode « Appairage lumière » (01/11/2026, branche `j7/mode-appairage`)** : bouton **Appairage** dans l'en-tête (déverrouillé seulement ; verrouiller quitte le mode ; aucun appairage en scène).
  Barre du bas `PairingBar` (même hauteur que l'inspecteur) : déroulé en 3 temps, case cible, « En attente de LightKey… » / « Appairée ✓ », **C'est appairé** (confirmation à la main : une cue éteinte peut ne rien
  répondre), **Retirer l'appairage** (ne touche pas à LightKey), Terminer. Sur la grille : cases lumière en pointillés ambrés, la **cible** pulse (fixe avec « Réduire les animations »), une cue appairée a un contour
  plein, et chaque case lumière a une **ampoule** qui envoie sa note. Un appui sur le contrôleur désigne la case cible (le relais de l'étape 1 a déjà envoyé la note). La cible est appairée **quand LightKey répond pour sa note**
  (`lightFeedbackArrived`) ou sur confirmation ; la cue est créée si la case était libre (`isPaired` dans `LightCue`, absent des anciens fichiers = non appairé ; une seule annulation par appairage). Puis le **nom** se saisit en place (tout
  sélectionné) ; Entrée / clic ailleurs valide et la **case libre suivante** devient la cible. Clic droit sur une cue appairée : « Retirer l'appairage ». **Écarts avec le plan** : pas d'état `LightPairingMode` (un booléen suffit, la cible
  est la sélection) ; **Échap reste « Tout arrêter »** (règle de sécurité, on quitte par Terminer ou le cadenas). 12 tests (`LightPairingTests`). **À essayer** : voir la check-list de l'étape 5 ci-dessous, dans l'app.
- **Appairage des deux faders lumière (01/11/2026, branche `j7/appairage-faders`)** : dans le mode d'appairage, le fader de chaque colonne lumière est aussi une cible (`pairingFader`, exclusive avec la case cible). Bouger un fader
  **à la main** (le CC est relayé, étape 1) **ou à l'écran** (CC envoyé comme avant) le désigne comme cible ; l'étiquette « Appairer » sur sa carte le désigne sans rien envoyer. Appairé quand **LightKey répond par le CC du fader**
  (non vérifié : le relevé ne contient aucun CC de retour) ou sur **C'est appairé** ; puis le fader libre suivant devient la cible. `Column.isFaderPaired` (absent des anciens fichiers = non appairé), une annulation par appairage,
  « Retirer l'appairage » dans la barre. Pointillés ambrés (qui pulsent sur la cible), contour plein une fois appairé, étiquette « Appairer / En attente… / Appairé ✓ ». 7 tests (`FaderPairingTests`) ; 245 Engine verts.
  **À essayer** : dans LightKey, « Add Trigger… » sur un réglage d'intensité, bouger le fader 7 de l'APC puis le curseur à l'écran ; vérifier si LightKey renvoie un CC (le journal du banc d'essai le montrera) et sinon confirmer à la main.
- **Flèches du clavier dans la grille (01/11/2026)** : ← → ↑ ↓ déplacent la sélection d'un pad (arrêt aux bords, la première flèche sélectionne la case en haut à gauche), **Maj + flèche** étend / rétrécit le rectangle depuis le pad
  principal (comme un Maj-clic), maintenir la touche répète ; verrouillé, une seule case ; ignorées pendant la saisie d'un texte et avec ⌘ / ⌥ / ⌃. `ShowController.moveSelection(dx:dy:extend:)`, 9 tests (`ArrowNavigationTests`).
  La grille doit avoir le focus (un clic sur un pad le lui donne).
- **Icône de l'app (01/11/2026)** : `AppIcon.appiconset` complet (10 tailles, de 16 à 1024 px, `idiom: mac`) ; compilée dans l'app (`AppIcon.icns`, `CFBundleIconName`). À vérifier à l'œil dans le Dock et le Finder (macOS garde l'ancienne icône en cache : relancer l'app ou `killall Dock`).
- **Aide intégrée (01/11/2026, branche `j7/aide-integree`)** : menu **Aide ▸ Aide de Lalabob** (⌘?) → fenêtre `HelpView` (rubriques à gauche, texte à droite, recherche) : pour commencer, votre matériel (**AKAI APC mini mk2** et **Novation Launchpad Mini MK3**, matériel confirmé de la troupe), jouer, préparer un spectacle, lumière et LightKey, raccourcis, dépannage. Contenu dans `App/HelpContent.swift` (à garder d'accord avec `docs/GUIDE.md`). Pas de test automatique (pas de cible de tests sur `App/`) ; aperçu Xcode « Aide » vérifié.
- **Étalonnage des LED du Launchpad (01/11/2026, branche `j7/etalonnage-led`, demande : couleurs « un peu pâles »)** : les teintes de l'écran envoyées telles quelles étaient délavées. `LEDCalibration` (ControllerDrivers, pur) : **saturation**, **gamma**, **luminosité** appliqués à la couleur vive, puis l'intensité du pad (100 / 50 / 25 % / pastel) **ensuite** sur la commande de la LED.
  Réglage conseillé au départ : 1,2 / 2,0 / 1,0 (à affiner à l'œil sur le Mini MK3). `ControllerSession.setLEDCalibration` renvoie les 64 LED à chaque mouvement et mémorise le réglage (`UserDefaults`, borné) ; popover **Étalonnage des LED** en cliquant le nom du contrôleur dans l'en-tête (Launchpad seulement ; l'APC mini mk2 a la palette d'Akai). `LaunchpadDriver(model:calibration:)` : `.neutral` par défaut (tests), l'étalonnage vient de la session. 9 tests pilotes + 3 tests session ; 248 Engine et 52 pilotes verts. **À essayer** : comparer l'écran et le Mini MK3 en bougeant les curseurs ; les teintes proches (vert / turquoise, rose / fuchsia) restent-elles distinctes ?
- **Étalonnage de l'APC mini mk2 (01/11/2026, branche `j7/etalonnage-apc`, demande : « une fonctionnalité similaire sur l'APC »)** : la palette d'Akai (128 couleurs fixes) n'est pas étalonnable ; le panneau de couleurs (clic sur le nom du contrôleur, maintenant pour **les deux contrôleurs**) propose pour l'APC un mode **« RVB libre (essai) »** : SysEx « pad RVB » (`F0 47 7F 4F 24 00 08 …`, une couleur libre par pad), avec les mêmes réglages que le Launchpad (saturation, gamma, luminosité). **Palette Akai reste le défaut** (`LEDSettings.usesRGB = false`) : le SysEx n'est pas validé sur le matériel ⚠︎ (doc `docs/hardware/apc-mini-mk2.md`) ; un clic ramène à la palette. La pulsation reste celle de la palette. Réglages **par famille** (`ControllerModel.ledFamily` : Launchpad / APC), mémorisés ; changer de mode éteint la grille puis renvoie les couleurs, un simple curseur ne fait pas scintiller. `LEDSettings`, `APCMiniMK2Driver(calibration:usesRGB:)`, `ControllerSession.ledSettings(for:)` / `setLEDSettings(_:for:)`. 5 tests pilotes + 1 test session ; 249 Engine et 57 pilotes verts. **À essayer** : basculer l'APC en RVB libre, regarder si les 64 pads s'allument à la couleur de l'écran, régler le gamma ; sinon revenir à la palette et me dire ce qui se passe (journal du banc d'essai).
- **Boutons stop de colonne et extinction à la fermeture (01/11/2026, branche `j7/boutons-stop-extinction`)** : (1) **APC mini mk2** : les 8 boutons ronds sous les colonnes (notes 100–107) deviennent des **stop de colonne** : LED **rouge** pour les colonnes **son**, éteinte pour les colonnes lumière (qui n'ont pas de stop) ; un appui arrête **tous les sons joués ou en pause de la colonne de la grille affichée**, avec le fondu de 40 ms (`ShowController.stopColumn`, marche verrouillé, jamais « Tout arrêter »). `ControllerInput.columnStop`, `ControllerDriver.stopButtonMessages` (exigence du protocole : une simple extension n'est pas appelée sur `any ControllerDriver`, bug trouvé par les tests). (2) **Interface** : petit bouton rond rouge ■ en bas à droite de la carte de volume de chaque colonne son. (3) **Fermeture** : `ControllerSession.shutdown()` éteint tous les pads et les boutons, remet le contrôleur dans son mode d'origine (le Launchpad quitte le mode Programmeur) et attend que les messages soient partis ; appelé par `applicationShouldTerminate` (`AppLifecycle`, 1,5 s au plus), ne coupe aucun son, et la session n'envoie plus rien ensuite. 18 tests (11 Engine, 7 pilotes) ; 260 Engine et 64 pilotes verts. **À essayer** : les 6 boutons rouges de l'APC, un appui pendant que 2 sons de la colonne jouent ; quitter l'app (⌘Q) : l'APC et le Launchpad sont éteints, le Launchpad revient en mode normal ; la LED de l'APC en palette et en RVB libre.
- **Boutons ronds plus gros, icônes pleines (01/11/2026, branche `j7/boutons-transport-agrandis`)** : nouvelles icônes `playFill`, `pauseFill`, `stopFill` (mêmes tracés arrondis, remplis ; le triangle est décalé de 7 % pour paraître centré). **Pad** : bouton lecture / stop de 20 à 22-30 pt selon la hauteur du pad (titre et sous-titre restent visibles), icône pleine à moitié du diamètre ; icône « pause » du pad en pleine. **Colonne** : bouton stop 22 → 28 pt. **Panneau du bas** : lecture 32 → 40 pt, pause / stop / boucle 30 → 36 pt, capsule 38 → 46 pt. **Bibliothèque** : lecture 34 → 42 pt. « Relancer » garde l'icône de relance (trait). Aperçu « Plein écran portable » vérifié ; 48 tests Design verts (chaque icône existe et est teintable). **À essayer** : viser les boutons à la souris sur un pad de petite hauteur (fenêtre basse).
- **Filtre de colonne, potard à arc (01/11/2026, branche `j7/filtre-colonne`, empilée sur `j7/bouton-cue-rond`)** : un filtre DJ à un seul potard par colonne son, comme le bouton « Filter » de djay Pro
  (centre = son intact, gauche = passe-bas, il reste les basses ; droite = passe-haut, il reste les aigus). Pas d'égaliseur 3 bandes (peut venir plus tard). Décisions : filtre seul ;
  **ni annulation (⌘Z) ni verrouillage**, comme le volume ; réglé **en direct** et enregistré avec le spectacle ; coupures de départ à régler à l'oreille (voir ci-dessous).
  Modèle : `Column.filter` (−1…+1, 0 = neutre ; absent des anciens fichiers = 0, comme `isFaderPaired`), borné par `Show.validate()`. `FilterCurve` (LalabobModel, pure) : position → coupure
  logarithmique (**gauche : 20 kHz → 200 Hz ; droite : 20 Hz → 5 kHz**), étiquettes (« Neutre », « Bas 800 Hz », « Haut 2 kHz »), aimantation au neutre (±4 %).
  Audio : un `AVAudioUnitEQ` à 2 bandes (passe-bas, passe-haut) entre le mélangeur de chaque colonne et le mélangeur principal ; au neutre les deux bandes sont en bypass ; seuls des paramètres
  changent (aucun rebranchement, aucune allocation ni verrou côté audio, le son ne s'arrête pas). **Les vumètres mesurent désormais après le filtre.** Le branchement et le réglage survivent
  à un changement de sortie (`rebuild`). `AudioEngineControlling.setColumnFilter(_:value:)` (version vide pour `SilentAudioEngine`).
  Moteur : `ShowController.setColumnFilter` / `resetColumnFilter` (file de commandes existante, dernière valeur gagnante), renvoyé au moteur à chaque changement d'onglet et à l'ouverture
  (`syncColumnLevels`) ; la copie du document est tenue à jour (`onShowChange`), donc le réglage est enregistré à la prochaine sauvegarde, **comme le volume**. **Point ouvert** : le plan voulait
  aussi marquer le document « modifié », mais SwiftUI ne le déduit que d'une action d'annulation enregistrée ; sans ⌘Z ce n'est pas possible proprement. À trancher : filtre annulable (un pas de ⌘Z
  par geste, enregistré au relâchement comme « Volume » du pad) ou comme le volume. Interface : `RotaryKnob` (`App/RotaryKnob.swift`) à côté du fader dans la carte de
  volume des colonnes son ; arc à la couleur de la colonne, repère central, étiquette sur deux lignes ; glisser (haut / droite = passe-haut), double-clic = neutre, flèches du clavier,
  VoiceOver (réglable + action « Remettre au neutre »), actif verrouillé ; plus petit (28 pt) quand la piste des faders rétrécit. Maquette : planche « Filtre de colonne · 4 propositions » (variante A).
  Tests écrits d'abord : `FilterCurveTests`, `ColumnFilterTests` (modèle), `ColumnFilterOfflineTests` (bruit blanc : intact au neutre, sans aigus à gauche, sans graves à droite, survit au
  redémarrage du moteur), `ColumnFilterControllerTests`. **Écrit sans pouvoir compiler (pas de Mac) : lancer `make test` et `make build`.**
  **À essayer à l'oreille** : coupures de 200 Hz et 5 kHz (à ajuster dans `FilterCurve`) ; aucun clic ni coupure en tournant le potard pendant un son ; le vumètre baisse quand on filtre ;
  le potard tient dans la carte étroite et avec les pads de hauteur minimale (fenêtre basse), sans passer sous le bouton ■ ; changement d'onglet : chaque grille garde son filtre.
  **Non fait** : égaliseur 3 bandes ; APC (ses 8 faders servent déjà au volume, on n'y touche pas).
- **Filtre : retour progressif au neutre (28/11/2026, branche `j7/filtre-retour-progressif`, demande de l'utilisateur)** ✅ code. Le double-clic sur le potard
  ne remet plus le filtre au neutre d'un coup : il **glisse en 1,5 s** (courbe en cosinus, ~33 pas/s), le son s'ouvre doucement et l'aiguille suit.
  Toucher le potard pendant le glissé l'interrompt (seulement s'il bouge d'au moins 2 pt : corrigé le 28/11, le clic du double-clic interrompait le retour avant le neutre) ; changer de grille ne l'arrête pas (la grille de départ finit au neutre). `ShowController.resetColumnFilter`
  / `filterResetDuration`. 5 tests (`ColumnFilterControllerTests`). **À essayer** : ☐ double-clic sur un passe-haut puis un passe-bas en jouant : aucun clic ni
  à-coup ☐ l'aiguille et l'étiquette suivent ☐ reprendre le potard pendant le retour ☐ la durée convient (1 ou 2 s ?).
- **Reste pour l'étape 0** : « cue supprimée » n'a pas été relevé ; les fixtures Swift d'après le journal brut ne sont pas écrites.

### J10 — Types de colonnes et de pads 🟡 (plan : `docs/plan-types-et-grilles.md`, fiches : `docs/taches/`)
- **Colonnes de même largeur (25/11/2026, branche `j10/colonnes-egales`, fiche 04)** ✅ code, à regarder à l'œil. `GridView` : une seule rangée
  de 8 colonnes égales dans leur ordre réel (fin de la zone lumière fixe de 264 pt et de la ligne ambrée) ; liseré de type de 2 pt dans le bas
  de l'en-tête de chaque colonne (blanc 6 % son, ambre plein lumière), sans changer la hauteur : les pads ne bougent pas. Aperçu Xcode
  « Colonnes égales : une colonne lumière en position 3 ». Pas de test automatique (vues). **Non vérifié à l'œil** (capture refusée dans cette
  session). **À essayer** : ☐ fenêtre à 1320 pt, bibliothèque ouverte, rien de coupé (potard, bouton ■) ☐ plein écran portable ☐ glisser-déposer
  et sélection multiple inchangés ☐ colonne lumière en position 3 (aperçu) bien à sa place.
- **Modèle : types de colonnes et de pads, format v2 (25/11/2026, branche `j10/types-modele`, fiche 05, ADR 0008)** ✅ code, aucun changement visible.
  `Pad.content` / `PadContent` supprimés : un pad a `audio: AudioClip?` et `light: LightCue?` (plus `awaitsSound`, `lightRetrigger`) ; `Pad.kind` (`PadKind` :
  son, lumière, mixte) est déduit ; `ColumnKind.mixed`, `accepts(_:)`, `hasAudio`. Format `.lalabob` **version 2** ; la version 1 (`content`) se lit et se
  réécrit en version 2 (test sur un vrai `show.json` v1, `Fixtures/show-v1.json`). **Une ancienne version de l'app ne lit pas la version 2** : mettre à jour
  les deux Mac ensemble. Usages migrés (moteur, audio, app) en gardant le comportement ; un pad qui aurait les deux parties se comporte comme un son jusqu'à la
  fiche 06. 15 tests (`PadTypesTests`) ; tout le package est vert (576 tests). **À essayer** : ☐ ouvrir un vrai spectacle (copie !) : tout est là, ⌘S, rouvrir
  ☐ sons, cues, appairages, glisser-déposer, ⌘Z comme avant.
- **Règles : conversions de type et jeu d'un pad mixte (25/11/2026, branche `j10/types-regles`, fiche 06)** ✅ code, sans interface (fiche 07).
  `ConversionPlan` (modèle pur : pads supprimés, pads qui perdent leur cue appairée ou leur son, appairage du fader oublié, filtre remis au neutre ;
  `Column.converted(to:)`, `Pad.converted(to:)`) ; commandes `ShowController.setColumnKind`, `setPadKind`, `setLightRetrigger`, `conversionPlan(…)` (pour la
  feuille de confirmation), `columnKindProblem` ; une annulation par conversion, refusées verrouillé. **Jouer** : un pad son et lumière lance le son puis sa cue ;
  « allumer seulement » (défaut) n'envoie la note que si LightKey ne dit pas la cue déjà allumée, « basculer » à chaque appui ; pause / stop / Échap ne touchent jamais
  la lumière. **Contrôleur** : `ShowController.controllerPress` route chaque appui (colonne lumière → relais, son → son, mixte → selon le pad) ; le Note Off ne part que
  si le Note On a été relayé. **Appairage** : les colonnes mixtes comptent ; un pad son d'une colonne mixte reçoit sa cue en s'appairant (sans jouer son pendant
  l'appairage). Glisser un son sur une cue d'une colonne mixte la rend son et lumière ; sur un pad son et lumière, seul le son est remplacé. LED : le son prime, sinon l'état de la cue.
  `Column.empty(kind: .mixed)` a un niveau de volume (0,8). 21 tests de modèle (`ConversionPlanTests`) + 32 tests moteur (`MixedColumnsTests`) ; tout le package vert (629).
  **Décisions et limites** : (1) **règle 5 de la fiche 01b reportée** : avec les colonnes lumière communes actives, une colonne commune ne change pas de type et
  aucune colonne ne devient lumière (`columnKindProblem` explique : désactiver l'option d'abord) ; (2) **Lumière → Son** (pad seul) n'a aucun son à garder : le pad
  disparaît, le plan le dit avant ; (3) un pad qui perd son son est **coupé net** par le moteur audio (comme quand on supprime un pad aujourd'hui), pas avec le fondu de 40 ms ;
  (4) une cue vierge non appairée se retire sans confirmation ; (5) l'interface (menus, confirmation) arrive avec la fiche 07. **À essayer au contrôleur** : ☐ pad son et lumière :
  son + cue, réappui sans éteindre la cue ☐ mode « basculer » ☐ stop / Échap : la lumière reste ☐ appairage d'un pad son en colonne mixte.
- **Interface des types de colonnes et de pads (25/11/2026, branche `j10/types-interface`, fiche 07)** ✅ code, **à regarder à l'œil** (rien n'a été vu : aucun test
  automatique sur `App/`). Pastille de type de colonne (bouton + popover), clic droit sur l'en-tête (Renommer…, Type de colonne, Arrêter les sons, Vider la colonne…
  — `ShowController.clearColumn`, nouveau), feuille de confirmation (`ConversionPrompter` / `ConversionSheet`, même texte pour colonnes et pads, avec la sortie sans perte
  « Passer en Son et lumière »), liseré pointillé pour mixte, capsule lecture + ampoule sur les pads son et lumière (verticale ≥ 54 pt de haut, horizontale en dessous),
  ampoule = `testCue` (la cue seule), badge « + Son », case vide coupée en deux (« + Son » / bouton « + Cue »), menu « Type du pad » (clic droit et segmenté du panneau),
  groupe Lumière et menu « Nouvel appui » du panneau du bas, VoiceOver (« Titre, son et lumière, en lecture, cue allumée », action « Tester la cue »),
  appairage sur les colonnes mixtes, barre de repos (compte des pads son et lumière, indication adaptée) et astuce. Aperçus Xcode : « Colonne son et lumière : types
  et états des pads », « Inspecteur — pad son et lumière (largeur minimale) », « Inspecteur — pad lumière dans une colonne son et lumière ».
  **Écarts avec la fiche** : le panneau du bas d'un pad mixte réunit les deux « nouvel appui » dans un menu, n'écrit pas le canal dans le groupe Lumière (infobulle) et abrège
  le nom du fichier, pour tenir à la largeur minimale (1047 pt de panneau, bibliothèque ouverte) — **à vérifier à l'œil** ; pas d'astuce « Garder Son et lumière » (identique à Annuler).
  2 tests moteur de plus (`clearColumn`, `testCue`) ; tout le package est vert (631). **À essayer** : ☐ changer le type d'une colonne pleine, lire la feuille, ⌘Z ☐ créer un pad
  mixte par les trois chemins (menu, glisser un son sur une cue, appairage d'un pad son) ☐ capsule lisible sur un pad de 38 pt ☐ verrouillé : aucun menu de type ☐ VoiceOver.


### J9 — Grilles et contrôleurs 🟡 (plan : `docs/plan-types-et-grilles.md`, fiches : `docs/taches/`)
- **9e fader de l'APC → volume d'Apple Music (25/11/2026, branche `j9/volume-apple-music`, fiche 03, ADR 0009)** ✅ code, essai réel à faire.
  Remplace le script Python : `ControllerInput.auxiliaryFader`, `MediaVolumeRelay` (seuil 2 %, un envoi / 66 ms, dernière valeur gagnante, extrêmes 0 / 100 toujours envoyés),
  `AppleMusicVolume` (ScriptingBridge, ne lance jamais Music), pastille « Apple Music » dans l'en-tête (APC branché) avec interrupteur, préférence par Mac (activée par défaut).
  Entitlements Apple Events + `NSAppleEventsUsageDescription` dans `project.yml`. 8 tests (pilote, relais, session) ; `AppleMusicVolume` sans test automatique.
  ⚠︎ **Message du 9e fader non relevé** : CC 56 canal 1 *et* CC 7 canal 3 acceptés. **À essayer** : ☐ arrêter le script Python ☐ autorisation macOS à la première utilisation
  ☐ le fader suit sans à-coups ☐ Music fermé : rien, il ne s'ouvre pas ☐ refus : pastille « à autoriser » ☐ aucun effet sur les sons de Lalabob ☐ latence des pads inchangée.
- **Changer de grille depuis le contrôleur (25/11/2026, branche `j9/changement-grille-controleur`, fiche 02)** ✅ code, essai sur le matériel à faire.
  **APC mini mk2** : boutons de scène (notes 112–119) = grilles 1 à 8, **Shift** (note 122) tenu = grilles 9 à 16 ; LED du bouton de la grille affichée.
  **Launchpad** : CC 91 = grille précédente, CC 92 = suivante (vert si une grille existe de ce côté, bornés, pas de boucle). Marche verrouillé, ne coupe aucun son,
  seule la fenêtre attachée change. `ControllerInput.gridSelect / gridStep / shift`, `ControllerDriver.gridButtonMessages` (exigence du protocole), éteints à la fermeture.
  11 tests pilotes + 6 tests session ; tout le package vert (643).
  ⚠︎ **Constantes à confirmer au banc d'essai** : notes 112–119 et 122 (APC), CC 91 / 92 et vert 21 (Launchpad) ; ce que donnent les vélocités 1, 2, 3 de l'APC.
  **À essayer** : ☐ relever ces valeurs et les reporter dans `docs/hardware/` ☐ changement de grille pendant un son : il continue ☐ Shift + bouton ☐ flèches du Launchpad et leurs LED ☐ ⌘Q éteint ces boutons.
- **Boutons de scène de l'APC : sons en cours ailleurs (08/12/2026, branche `j22/led-boutons-scene`)** ✅ code, essai sur l'APC à faire.
  Relevé sur le matériel (`docs/hardware/apc-mini-mk2.md`) : notes 112–119 et Shift 122 confirmées ; LED turquoise, canal 1 seulement ;
  0 = éteinte, 1 = fixe, 2 = clignotante ; Shift sans LED. Bouton de la grille affichée **fixe**, d'une **autre grille où un son joue**
  (pas en pause) **clignotant**, éteint sinon ; avec Shift, mêmes règles pour les grilles 9 à 16. `ShowController.gridsWithPlayingSounds`,
  `gridButtonMessages(…, playingGrids:)`. 4 tests (2 pilotes, 2 moteur). **À essayer** : ☐ lancer un son, changer de grille : l'ancien
  bouton clignote ☐ arrêter le son : il s'éteint ☐ Shift tenu avec un son sur la grille 9+ ☐ Launchpad inchangé.
- **Vue « Pads en cours » : Shift tenu (08/12/2026, même branche, plan `docs/plan-vue-en-cours.md`)** ✅ code, **pas regardé à l'œil**.
  Shift tenu 0,3 s sans autre appui → `ShowController.openNowPlaying()` : les sons en cours (lecture ou pause) **de toutes les grilles**, en haut
  de leur colonne (grille affichée d'abord), figés jusqu'au relâchement (un son arrêté garde sa place) ; pads lumière exclus ; plus de 8 : « +N ».
  Appui sur un pad = vrai pad (son ou morceau, pas la lumière) ; bouton rouge = arrête la colonne de la vue, toutes grilles ; LED et boutons stop
  suivent la vue. Écran : **barre verte à la place des en-têtes de colonnes** (piste A de la maquette, `NowPlayingHeaderBar`), pastilles « G2 », fondu de 0,25 s (`PadsPager.nowPlayingPage`). Débrancher, changer de fenêtre :
  la vue se ferme. **Lumières allumées aussi** (état connu : console DMX, ou retour de LightKey sur le canal de leur grille) ; appui = vraie case ; bouton rouge = Noir en DMX. 12 tests (`NowPlayingTests`). **À essayer** : ☐ Shift tenu avec des sons sur 2 grilles ☐ relancer / arrêter depuis la vue
  ☐ bouton rouge ☐ Shift + bouton de scène : pas de vue ☐ lisibilité de la notification à 1320 pt.
- **Canal LightKey par grille (25/11/2026, branche `j9/canal-par-grille`, fiche 01)** ✅ code, essai réel à faire.
  `PadGrid.lightChannel` (1…16, `null` = « Sans canal », toujours écrit) ; nouvelle grille = premier canal libre, réordonner ne change rien,
  supprimer libère. Migration à la lecture (`ShowPackage.decodeMigrating`) : grille N → canal N, appairages des grilles 2+ remis à faux,
  alerte unique à l'ouverture. `ControllerSession` : clics, appuis relayés (Note Off sur le canal du Note On), faders lumière et retour par
  canal ; `ControllerDriver.lightFeedback` renvoie le canal ; état des cues par canal (`ShowController.lightStatesByChannel`, `lightStates` =
  canal de la grille affichée). Interface : clic droit sur l'onglet › « Canal LightKey » (confirmation) ; **pas de pastille permanente** (retirée le 25/11/2026 : trop de place), le canal est dans l'infobulle de l'onglet.
  Format inchangé en version 1 (clé facultative). 21 tests (`LightChannelTests` modèle et moteur, pilotes) ; tous les tests du package verts.
  **Limite** : l'interface (menu, alerte) n'a pas été regardée à l'œil, seulement compilée.
  **À essayer** : ☐ banc d'essai sur le canal 2 : LightKey distingue-t-il la même note sur les canaux 1 et 2 ? ☐ deux grilles, même pad, deux
  cues ☐ retour : la cue allumée ne s'affiche que sur sa grille ☐ ancien spectacle : alerte, grille 1 toujours appairée ☐ aucun son ne s'arrête.
- **Colonnes lumière communes (25/11/2026, branche `j9/lumiere-commune`, fiche 01b)** ✅ code, essai réel à faire.
  `Show.sharedLight` (canal commun, grille d'origine, positions) et `PadGrid.parkedColumns` (`LalabobModel/SharedLight.swift`). Choix
  d'implémentation : **chaque grille porte une copie identique** des colonnes communes, recopiée après chaque modification
  (`ShowController.commit` et le fader, `propagateSharedLight`) ; tout le code qui lit une grille (écran, LED, relais, moteur) reste inchangé.
  Activer depuis la grille affichée (son canal devient le canal commun, elle en prend un autre) ; les autres grilles mettent de côté ce qui
  occupe ces positions et leurs propres colonnes lumière (remplacées par des colonnes son vides) ; désactiver rend tout (aller-retour testé
  identique) et la grille d'origine reprend le canal commun. Les sons des colonnes mises de côté restent dans le paquet. Envoi et retour par
  colonne (`ShowController.lightChannel(forColumn:)`). Interface : Spectacle › **Réglages du spectacle…** (⌥⌘,), confirmation qui liste ce
  qui est mis de côté, badge « Commune » sur l'en-tête. 20 tests (`SharedLightTests` modèle et moteur) ; tout le package est vert.
  **Limites** : la copie des colonnes communes répète les identifiants de pads d'une grille à l'autre (sans effet connu : un pad lumière n'a
  pas de lecture) ; interface compilée mais pas regardée à l'œil ; la règle 5 (changer le type d'une colonne vaut pour toutes les grilles)
  attend la fiche 06.
  **À essayer** : ☐ activer, appairer une cue une fois, la lancer depuis chaque grille ☐ LED des colonnes lumière inchangées en changeant de
  grille ☐ désactiver : les anciennes colonnes reviennent ☐ ⌘S puis rouvrir avec l'option active ☐ aucun son ne s'arrête.
- **Étape 5 — documentation (28/11/2026, branche `j14/documentation-dmx`, empilée sur `j14/interface-dmx`)** ✅ texte seul, aucun code ni test touché.
  `GUIDE.md` (section « Projecteurs pilotés par Lalabob », dépannage, règle **LightKey fermé en mode Projecteurs**, mise en garde strobo), aide intégrée
  (rubrique « Projecteurs pilotés par Lalabob », dépannage, renvoi depuis « La lumière »), `LEXIQUE.md` (vocabulaire DMX), `DESIGN.md` (section DMX).
  **Check-list d'essai sur la vraie barre** (à cocher) : ☐ Réglages du spectacle lisibles (adresse 50, boîtier, « 4 projecteurs en blanc ») ☐ pastille « Projecteurs » et cadenas carré (1320 pt)
  ☐ repères et sous-titres des pads lumière ☐ panneau du bas à la largeur minimale, ≤ 196 pt ☐ aperçu : la barre suit sans fondu, ⌘Z d'un seul pas, retour en fondu ☐ fondus fluides, sans scintillement
  ☐ Noir (écran et bouton rond de l'APC) ☐ fader 7 = Général, fader 8 = Couleurs, changer de grille ne change rien ☐ mini-barre : couper un projecteur ☐ alternance sur un son rythmé, réglage de l'avance
  ☐ programmes 1–12 et « sur le son » (⚠︎ valeurs déduites du manuel) ☐ strobo ☐ ouvrir / fermer le banc d'essai DMX en jouant ☐ débrancher le boîtier en jouant : aucun son ne s'arrête ☐ ⌘Q : fondu au noir
  ☐ LightKey ouvert en même temps : confirmer l'avertissement ☐ **copie d'un vrai spectacle : ⌘S, rien ne change** ☐ mettre les deux Mac à jour ensemble (format 4).
  **Questions encore à trancher à l'essai** : fondu au noir à la fermeture par défaut (Q5), mini-barre qui agit sur l'état sans modifier le pad (Q6), durée du Noir 1,5 s (Q9), dernier son lancé = tempo (Q8).

### J20 — Bibliothèque : sous-dossiers 🟡 code terminé, à essayer (branche `j20/bibliotheque-arborescence`)
- **Fait (05/12/2026, piste C)** : `AudioLibrary.contents(of:)` (sous-dossiers triés + nombre de sons directs + sons ; un paquet n'est pas un dossier),
  `AudioLibrary.search(in:query:)` (tous les sous-dossiers, 300 résultats au plus, chemin relatif), `LibraryRow`, `LibraryController` : `rows`
  (arbre ou résultats), `toggleFolder`, `enterFolder`, `goToCrumb`, `breadcrumb`, `search`, `item(withID:)` ; dossiers ouverts retenus par favori
  (`UserDefaults`, clé `libraryExpandedFolders`). Vue : chevrons dessinés, décalage plafonné au 4ᵉ niveau, fil d'Ariane, flèche « Entrer », résultats
  avec leur chemin. 4 tests (`AudioLibraryTests`). Compilé, **pas regardé à l'œil**.
- **Pas fait** : glisser un dossier entier sur une colonne (proposé, à décider).
- **À essayer** : ☐ banque de sons de la troupe (`Banque Sergent Bob`) : déplier, entrer, remonter ☐ recherche « pluie » dans toute la banque
  ☐ glisser un son d'un sous-dossier sur un pad (accès bac à sable) ☐ relancer l'app : dossiers ouverts retenus ☐ noms longs dans 272 pt.

### J22 — Boutons stop qui clignotent 🟡 code terminé, essai sur l'APC à faire (branche `j22/stop-clignotant`, depuis la 1.5.0)
- **Fait (05/12/2026, demande de l'utilisateur)** : sur l'APC mini mk2, le bouton rond d'une colonne **clignote** tant qu'un son (ou le morceau Apple Music)
  **joue** dans cette colonne **de la grille affichée** ; fixe s'il n'y a rien, ou si le son est en pause ; les colonnes lumière ne clignotent jamais.
  Ces LED n'ont pas d'intensité : clignotement de l'APC (vélocité 2, vitesse fixe), pas de battement doux. `ShowController.blinkingStopColumns`,
  `ControllerDriver.stopButtonMessages(litColumns:blinkingColumns:)` ; un message n'est envoyé que si l'état change. 3 tests (pilote, moteur, session).
- **À essayer** : ☐ un son lancé : le bouton de sa colonne clignote ☐ pause : fixe ☐ fin du son ou ■ : fixe ☐ changer de grille : les boutons suivent la grille affichée
  ☐ deux sons dans la même colonne, un s'arrête : clignote encore ☐ si la vélocité 2 ne clignote pas, revenir à la 1.5.0.

### J28 — Apple Music : deux courses entre tâches 🟡 code terminé, essai à faire (branche `j28/concurrence-apple-music`)
Relecture de la concurrence (06/12/2026, skill `swift-concurrency`) : socle sain (fils temps réel sans allocation ni verrou, acteurs, files d'envoi
ordonnées) ; deux courses trouvées, toutes deux dans des chemins Apple Music.
- **Fait** : (1) **pont audio** (`MusicPlaybackCoordinator`) : démarrer, arrêter et relancer la capture passent par une **file** (`onBridgeLane`), chaque
  opération attend la précédente et relit l'état quand elle s'exécute. Avant, couper « Son de Music par Lalabob » pendant que la capture s'installait passait
  avant elle : la capture démarrait quand même et **Music restait muet, option coupée** ; un pad lancé pendant l'activation pouvait démarrer **deux** captures.
  Une relance (changement de sortie) qui échoue débranche maintenant le son de la colonne. (2) **9e fader** (`MediaVolumeRelay`) : les mouvements et
  l'activation entrent par une seule file (`faderMoved` / `setEnabled` ne lancent plus chacun leur tâche) et **un seul envoyeur** envoie la dernière position,
  au plus toutes les 66 ms. Avant, deux envois pouvaient partir en même temps et Music finir sur une ancienne position (ex. 90 % fader en bas).
  Tests écrits d'abord : `MusicBridgeTests` (+3, dont deux qui échouaient avant la correction), `MediaVolumeTests` (+2) ; 924 tests du paquet verts (cible audio
  non lancée, non touchée) ; app compilée.
- **Non fait** : scripts AppleScript recompilés à chaque envoi (`MusicScripting.execute`) : à mesurer avec Instruments avant d'y toucher.
- **À essayer** : ☐ activer puis couper aussitôt « Son de Music par Lalabob » pendant un morceau : Music reste audible ☐ lancer un pad Music juste après avoir
  activé l'option ☐ changer de sortie audio pendant un morceau avec le pont ☐ 9e fader : monter puis descendre vite jusqu'en bas : Music finit à 0 % ☐ couper / réactiver
  le 9e fader dans le Centre de contrôle.

### J27 — Interface : filtre en direct et affichages à 30 images/s 🟡 code terminé, essai à faire (branche `j27/filtre-en-direct`)
Audit de performance de l'interface (06/12/2026, lecture du code avec la skill `swiftui-performance-audit`, **sans mesure Instruments**) : quatre causes probables,
les deux plus coûteuses traitées ici.
- **Fait** : (1) **filtre de colonne en direct** (`ShowController.liveFilters`, `columnFilter(_:)`, `commitLiveFilters()`) : tourner le potard ou son retour au neutre
  (33 pas/s pendant 1,5 s) réécrivait le spectacle à chaque pas, donc redessinait toute la fenêtre (64 pads, en-tête, barre du bas) et recopiait le spectacle pour le
  document. Comme le volume (J23) : le son et le potard suivent tout de suite, le spectacle n'est écrit qu'au repos du potard (`levelSettleDelay`), à la fin du retour au
  neutre, avant toute modification, ⌘Z ou changement de grille ; un retour au neutre continue sur la grille quittée. (2) **Barres de progression des pads et tête de
  lecture de l'onde à 30 images/s** (`Motion.liveDisplayInterval`, aussi utilisé par les vumètres) au lieu de la fréquence de l'écran (jusqu'à 120 Hz par pad en lecture).
  Tests : `LiveFilterTests` (8), `MotionTests` (1) ; 928 tests du paquet verts (cible audio non lancée, non touchée), app compilée.
- **Reste de l'audit (non fait)** : (3) chaque pad lit tout `playback` et `selectedPositions` : lancer un son ou changer la sélection réévalue les 64 pads (objet observé par
  pad, effort moyen) ; (4) `ColumnView` lit `columnLevel` dans son `body` : un fader qui bouge réévalue les 8 pads de sa colonne (sortir la carte du fader dans sa vue).
- **À essayer** : ☐ tourner un potard pendant qu'un son joue : le son suit sans à-coup, l'aiguille et l'étiquette aussi ☐ double-clic : retour au neutre en 1,5 s, fluide
  ☐ changer de grille pendant un retour au neutre ☐ ⌘S juste après un réglage, rouvrir : le filtre est enregistré ☐ barres de progression et tête de lecture fluides à l'œil
  ☐ Instruments (modèle SwiftUI, Release) : 8 sons, potard, double-clic, fader de l'APC — comparer avec la 1.7.0.

### J26 — Mémoire et disque (lot 2 du plan d'optimisation) 🟡 code terminé, essai à faire (branche `j26/memoire-et-disque`)
Relevés du 06/12/2026 dans le code et sur le Mac de développement : (1) chaque pad joué une fois gardait sa **voix** (lecteur + nœud de volume et de filtre)
branchée au moteur toute la soirée, et le fil audio les calculait toutes à chaque cycle, même silencieuses : une charge qui grandit pendant le spectacle ;
(2) **197 dossiers de travail** (15 Go) dans `Caches/Spectacles ouverts` et 755 Mo de copies du spectacle d'entraînement : chaque spectacle efface le sien
en se fermant, mais rien ne le fait quand on quitte l'app ; (3) le cache des **formes d'onde** avait, comme celui des tempos (J25), le chemin du dossier de
travail dans sa clé : tout était recalculé à chaque ouverture et le cache grossissait (1 192 entrées).
- **Fait** : (1) une voix arrêtée depuis **20 s** est débranchée (`AVAudioEngineController.idleVoiceLifetime`, `voiceCount`) ; un son en lecture ou en pause n'est
  jamais touché, un pad relancé entre-temps garde la sienne, un pad débranché rejoue normalement (voix recréée à l'appui, comme au premier appui).
  (2) **`WorkingFolders`** : chaque spectacle ouvert et chaque copie d'entraînement déclarent leur dossier ; au lancement, en arrière-plan, les dossiers
  non déclarés et inchangés depuis 5 minutes sont effacés. (3) Clé des formes d'onde = **nom**, taille, date (« v3 ») ; **`CacheVersions`** vide une fois les
  caches dont la clé a changé (tempos → 2, formes d'onde → 3). Tests : `IdleVoiceTests` (3), `WorkingFoldersTests` (2), `CacheVersionsTests` (1).
- **À savoir** : le vidage du cache des tempos suppose la nouvelle clé du J25 : **fusionner #47 avant cette PR** (sinon le cache des tempos recommence à grossir
  jusqu'à la fusion de #47). Le premier lancement recalcule les formes d'onde affichées et, avec #47, les tempos.
- **À essayer** : ☐ premier lancement : `Caches/Spectacles ouverts` ne garde que le spectacle ouvert (≈ 15 Go libérés sur ce Mac) ☐ un spectacle ouvert depuis
  le Finder pendant la purge s'ouvre normalement ☐ jouer un pad, attendre 30 s, le rejouer : il part sans délai audible ☐ longue session (1 h) : charge du
  processeur stable ☐ visite guidée : « Essayer maintenant » ouvre toujours le spectacle d'entraînement.
### J29 — Saisie sur place uniforme 🟡 code terminé, à essayer (branche `j29/edition-texte-uniforme`)
Demande du 10/12/2026 : renommer par double-clic doit marcher partout comme dans les interfaces classiques. `InlineTextField` + `InlineTextEdit` (LalabobDesign) : **tout le texte est sélectionné** à l'ouverture
(taper remplace, une flèche place le curseur), Entrée ou clic ailleurs valide, **Échap annule**, un titre ou un nom vide est refusé, un texte inchangé n'enregistre rien. Le champ ne fixe ni largeur ni fond ni taille : l'appelant les pose
(police et couleur passées, ou héritées du pad). Branché sur les 4 endroits : titre et sous-titre du pad, nom de colonne, titre et sous-titre du panneau du bas, nom de grille (onglet). Changements : le curseur n'est plus à la fin
(titre de pad) ; Échap annule aussi sur l'onglet (il validait). 5 tests (`InlineTextEditTests`) ; tout le paquet vert hors cible audio ; app compilée.
**Essayé le 10/12/2026 : bon.** Sous-titre du panneau du bas : la sélection est réappliquée quand le champ prend le focus en retard. À revoir au besoin : ☐ double-clic sur chacun des 4 : tout est sélectionné, taper remplace, flèche → complète ☐ taille du texte et cadre identiques avant / pendant la saisie (pad bas, onglet, colonne étroite) ☐ Échap annule partout ☐ clic ailleurs valide ☐ vider un titre : refusé ; vider un sous-titre : accepté ☐ appairage d'une lumière : le nom se saisit comme avant ☐ ⌘Z.

### J25 — Ouverture rapide (lot du plan d'optimisation) 🟡 code terminé, essai sur un gros spectacle à faire (branche `j25/ouverture-rapide`)
Constat du 06/12/2026 (spectacle de 350 Mo, plus de 200 pads, version Debug) : à l'ouverture, un appui sur le contrôleur sélectionnait le pad sans le jouer ;
au bout d'environ 40 s, **tous les appuis partaient d'un coup**. Causes mesurées : (1) le **cache des tempos** avait le chemin du fichier dans sa clé ; chaque
ouverture copie les sons dans un dossier de travail neuf, donc **tous les sons étaient réanalysés à chaque ouverture** (0,7 s par son en Debug, toutes les
analyses lancées en même temps sur le réservoir de fils partagé avec le moteur audio ; 4 504 entrées de cache accumulées) ; (2) le moteur chargeait tous
les sons courts d'un bloc (7,5 s en Debug sur le v7, ralenti par les analyses) et la file des commandes audio gardait les appuis derrière.
- **Fait** : clé du cache des tempos = **nom**, taille, date (la copie de travail garde la date) ; analyses **une à la fois**, file `.background`, hors du réservoir
  de fils (`TempoStore`, analyse injectable pour les tests) ; **chargement progressif** du moteur en temps réel (`AVAudioEngineController.loadsProgressively`,
  `pendingLoadCount`) : `configure` rend la main tout de suite, les sons se chargent un par un dans l'ordre des grilles, l'acteur laisse passer les appuis
  entre deux sons, et **un pad appuyé avant son tour est chargé à l'instant** puis joue. Hors ligne (tests), tout est chargé dans `configure` comme avant.
  Tests : `TempoStoreTests` (3), `ProgressiveLoadingTests` (4).
- **Pas fait** : indicateur « Chargement des sons… » (inutile si les pads jouent tout de suite ; à ajouter si l'essai le demande) ; purge des 4 504 anciennes
  entrées du cache des tempos et des copies de travail (lot 2).
- **À essayer** : ☐ ouvrir le gros spectacle et appuyer tout de suite sur des pads de plusieurs grilles : chaque son part à l'appui ☐ deuxième ouverture :
  plus d'analyse de tempo (charge du processeur basse) ☐ l'alternance lumineuse au tempo du son marche toujours.
### J24 — Apple Music fiable (lot 3 du plan d'optimisation) 🟡 code terminé, essai avec Music à faire (branche `j24/apple-music-fiable`)
Retour du premier spectacle (05/12/2026) : la commande de Music « hasardeuse », un stop qui ne s'arrêtait pas.
**Causes relevées dans le code** : tous les scripts passaient par une seule file, dans l'ordre d'arrivée (un stop attendait derrière les 20 réglages de volume
par seconde d'un fondu, le 9e fader et le suivi de l'état) ; aucun délai maximum (2 minutes par défaut d'AppleScript) ; un fondu attendait chaque réponse de
Music ; l'échec du stop était ignoré (`try?`) et le pad s'éteignait quand même.
- **Fait (06/12/2026)** : (1) **`ScriptLane`** : les gestes de jeu (lecture, pause, reprise, stop, coupure du son) passent **avant** tout ce qui attend ; un volume,
  une lecture d'état ou un déplacement remplace celui de même clé qui attend encore (seul le dernier compte ; le remplacé finit par `CancellationError`,
  ignorée par le relais du 9e fader). (2) **Délai maximum** de 2 s (3 s pour lancer un morceau) posé dans le script (`with timeout`) ; au-delà, « Music ne répond
  pas » au lieu d'attendre. Pas pour les lectures de la bibliothèque (longues, hors scène). (3) **Fondus calés sur l'horloge**, 10 pas par seconde au lieu de 20 :
  un Music lent fait moins de pas mais le fondu dure toujours sa durée ; une réponse de plus de 0,5 s abandonne le fondu (le stop part tout de suite).
  (4) **Stop vérifié** : après l'ordre, l'état de Music est relu ; jusqu'à 3 essais. (5) **Plan B** si Music ne s'arrête pas (ou ne répond pas au stop) : le pad
  s'éteint, le **son est coupé tout de suite** (pont audio : dans Lalabob, sans attendre Music ; sinon volume de Music à 0 en urgence), bandeau « Apple Music ne
  répond pas : son coupé, l'arrêt est réessayé… », nouvel essai chaque seconde (10 fois) ; réussi : volume rendu, « Apple Music est arrêté. » ; sinon le son
  reste coupé et le bandeau dit d'arrêter Music à la main. Un nouveau morceau lancé entre-temps l'emporte et rend le volume. `MusicPlayerControlling.mute()`,
  `MusicPlaybackCoordinator.isRescuing`. Tests : `ScriptLaneTests` (3), `MusicPlaybackTests` (+6, faux Music qui ignore le stop, ne répond pas, ou traîne).
- **Limites** : un script déjà en cours n'est jamais interrompu (au pire 2 s) ; si Music est complètement figé, la coupure du son ne marche **qu'avec le pont audio**
  (sans pont, couper le son passe aussi par Music) ; une lecture de la bibliothèque (panneau des playlists, déverrouillé) peut retarder un stop ; aucun test
  avec la vraie app Music (scripts non testables automatiquement).
- **À essayer avec Music** : ☐ lancer un morceau, ré-appui : arrêt en fondu, rien ne traîne ☐ Échap pendant un morceau ☐ bouger le 9e fader pendant un fondu
  puis stopper ☐ enchaîner vite plusieurs pads Music puis stopper ☐ Music occupé (télécharger une playlist en même temps) puis stopper ☐ pont audio actif : stop
  ☐ bandeau du plan B (difficile à provoquer : forcer Music à ramer)
### J23 — Réactivité du contrôleur (lot 1 du plan d'optimisation) 🟡 code terminé, essai sur l'APC à faire (branche `j23/reactivite-controleur`)
Retour du premier spectacle (05/12/2026, Cabaret de Noël v7, APC mini mk2 + barre DMX) : faders lents à agir, un pad qui ne répondait plus.
**Cause relevée dans le code** : chaque message de fader passait seul par le fil principal (spectacle réécrit, grille entière redessinée, LED recalculées,
console DMX reconstruite) ; la file des messages étant sans limite, le retard s'accumulait et un appui attendait derrière tous les mouvements de fader.
- **Fait (06/12/2026)** : (1) **faders regroupés** (`ControllerSession`) : seule la dernière valeur de chaque fader est appliquée, au plus 60 fois par seconde ;
  les appuis, stops et changements de grille sont traités sans attendre ; les extrêmes du chemin parcouru servent à la prise en main (`FaderPickup.move(path:)`),
  le relais vers LightKey garde chaque valeur. (2) **Volume en cours de geste** (`ShowController.liveLevels`, `columnLevel(_:)`, `commitLiveLevels()`) :
  le son, la lumière et la carte du fader suivent tout de suite ; le spectacle n'est écrit qu'au repos du fader (150 ms), avant toute modification, ⌘Z
  ou changement de grille (`levelSettleDelay`, réglé par `ShowController.live`). (3) **Fondus sans saut** (`Glide`, durées dans `LiveSmoothing`) :
  volume de colonne 60 ms (moteur audio, pas de 4 ms), Général 150 ms et Couleurs 200 ms (console DMX, évalués à chaque trame), poignée du fader à l'écran
  60 ms quand la valeur vient du contrôleur (un glisser à la souris suit sans délai). (4) **Mesure** (`LivePerformance`) : heure de réception de chaque message
  (`IncomingMIDI.receivedAt`), repères Instruments « Attente contrôleur », « Appui pad », « Faders appliqués » ; journal `performance` au-delà de 30 ms d'attente.
  Tests : `GlideTests` (6), `ControllerResponsivenessTests` (4, dont « 130 valeurs de fader puis un appui »), `LiveLevelTests` (6), `LightConsoleTests` (+2), `FaderPickupTests` (+1).
- **Pas fait (lots suivants)** : 9e fader et Apple Music (lot 3) ; voix qui restent branchées après l'arrêt, copies de travail jamais effacées
  (15 Go dans les caches sur le Mac de développement) (lot 2) ; volume du pad (jauge du panneau du bas) sans glissement.
- **À essayer sur l'APC** : ☐ monter / descendre vite un fader en jouant : le son suit sans retard ni clac ☐ bouger deux faders et appuyer sur des pads en même
  temps : chaque appui part tout de suite ☐ fader 7 / 8 en mode Projecteurs : intensité et couleurs glissent sans à-coup ☐ changer de grille puis reprendre un fader
  (prise en main) ☐ ⌘Z après un geste de fader ☐ ⌘S juste après un geste : le volume est enregistré ☐ journal : `log stream --predicate 'subsystem == "fr.lalabob.app" AND category == "performance"'`
  ne dit rien en jeu normal ☐ les durées (60 / 150 / 200 ms) conviennent.

### J22 — Revue de design (10/12/2026) 🟡 lots P0 à P2 codés, à regarder sur le vrai Mac de régie
Revue d'après les règles de design d'Apple, avec captures de l'app en plein écran et contrastes calculés ; rapport et plan d'action dans Claude Design
(https://claude.ai/artifact/9u1fekwesn3mRx2fD5Hqpu). Trois lots, une branche chacun, **empilées** : `j30/lisibilite-scene` → `j31/accessibilite-menus` → `j32/reglages-typographie`.
La tâche « invites des cases vides au survol » (n° 6) a été **retirée du plan** par l'utilisateur : pas faite.
- **P0 · lisible en scène** : titre des pads sur deux lignes (plusieurs mots, pad > 44 pt ; un mot seul reste sur une ligne, sinon « Applaudissement / s »), infobulle avec le texte entier ;
  bouton ▶ d'un son à l'arrêt au survol ou sur le pad sélectionné seulement (en surimpression) ; chevron de type de colonne au survol ; « Tout arrêter » `Surface.danger` #CF3A40 (4,85 : 1 au lieu de 3,91 : 1).
- **P1 · accessibilité et menus** : forme par état dans la capsule (point, triangle, croix, anneau) ; filets décoratifs qui suivent « Augmenter le contraste » (`Hairline`) — « Réduire la transparence » :
  rien à faire, l'app n'a ni matériau ni flou ; plancher de 10 pt vérifié par un test sur les sources ; menu **Jouer** (Lecture / Pause / Reprendre, Relancer, Arrêter le pad, Tout arrêter, Noir ; marche verrouillé).
  Espace, Retour et Échap ne sont pas des raccourcis de menu (ils volent les touches aux champs de texte) : indiqués dans les libellés.
- **P2 · finition** : hauteur minimale de la fenêtre 720 → 792 pt (`Metrics.minimumWindowHeight`, testée : à 720 la grille débordait de 72 pt et coupait les cartes de faders, y compris à la taille par défaut ;
  `GridDensity.fixedHeight` était juste) ; cases vides qui peuvent recevoir le pad glissé (contour 28 %, fond 4 %) ; fenêtre **Réglages (⌘,)** (Général, Contrôleurs, Lumière, Apple Music) qui réutilise `LEDCalibrationView`
  et `MusicVolumePopover` ; cadenas fermé visible ; textes de la barre de repos raccourcis ; **échelle de texte à six tailles** `TextSize` (10, 11, 12, 13, 15, 24 ; 196 tailles migrées, test qui interdit les tailles en dur).
- **Correction du rapport** : il annonçait 19 tailles de texte ; il y en avait 12 (le reste était des tailles d'icônes).
- **Vérifié** : tout le paquet vert hors cible audio (non lancée, voir J1) ; app compilée ; **vue dans l'app en plein écran** (APC branché) : grille verrouillée et déverrouillée, capsule, cadenas, fenêtre Réglages, menu Jouer (« Tout arrêter »).
  **Pas vu** : le survol / sélection du ▶ en souris réelle (l'outil de test presse par accessibilité), le glisser avec cases cibles, « Augmenter le contraste » activé, VoiceOver.
- **À essayer** : ☐ plein écran sur le Mac de régie, titres lisibles à 3 m ☐ bibliothèque ouverte ☐ « Augmenter le contraste » (Réglages Système › Accessibilité › Affichage) : filets visibles ☐ filtre daltonien : capsule lisible
  ☐ glisser un pad : cases vides visibles ☐ menu Jouer verrouillé ☐ Réglages (⌘,) ☐ fenêtre à 792 pt sur le plus petit écran de la troupe.
- **Reste (P3 du rapport)** : passe d'accessibilité (Inspecteur d'accessibilité, VoiceOver) et ADR « régie en sombre ».

### J33 — Pad son et lumière : lecture au survol 🟡 code fait, à regarder à l'œil (branche `j33/pad-mixte-survol`)
- **Fait (11/12/2026, demande de l'utilisateur, option 1)** : au repos, un pad son et lumière ne montre que son **ampoule** ; au survol ou sélectionné, la capsule
  ▶ + ampoule se pose **par-dessus** (fond du pad), l'ampoule exactement à sa place, le ▶ à sa gauche sur la fin du titre ; en lecture ou en pause, la capsule reste dans la rangée.
  Capsule toujours horizontale (avant : verticale sur un grand pad). Même règle que le ▶ des pads son (`PadChrome.showsTransportButton`). `App/GridView.swift` seulement ; compilé, pas de test
  automatique (vue). **À essayer** : ☐ survol : l'ampoule ne bouge pas, le ▶ apparaît ☐ pad sélectionné au clavier ☐ lecture, pause, arrêt ☐ pad bas (fenêtre basse) et pad haut ☐ ampoule allumée (couleur vive)
  ☐ mode Relier aux projecteurs ☐ verrouillé.
- **Icônes (11/12/2026, choix sur la planche https://claude.ai/artifact/BiYjUk6ZfqFvzQBopwdbo5)** : en-tête d'une colonne son et lumière = **une seule icône**
  (proposition A : note grise + les 3 rayons ambre du projecteur ; `SoundLightIcon`, actifs `soundLightNote` / `soundLightRays`) ; bouton lumière des pads, de la carte Lumière
  et des cases du mode Relier = **projecteur plein** (proposition 3, `spotlightFill`) au lieu de l'ampoule (l'ampoule reste pour les astuces). Textes d'aide et guide : « bouton projecteur ».
  **À regarder** : ☐ l'icône à 14 pt dans l'en-tête ☐ le projecteur lisible dans un bouton de 22 pt (pad bas).

### J35 — Morceaux Apple Music retrouvés sur un autre Mac 🟡 code terminé, essai sur le 2ᵉ Mac à faire (branche `j35/musique-retrouver`)
Constat du 13/12/2026 (v17 copiée sur un second Mac, même compte Music, playlist téléchargée) : tous les pads de la grille Apple Music affichaient « Introuvable ».
**Cause** : un pad garde l'identifiant persistant du morceau, **propre à chaque bibliothèque Music** ; le même titre en a un autre sur un second Mac. Titre, artiste, album et durée étaient
enregistrés « pour retrouver le morceau » (spec) mais jamais utilisés. **Correctif** : `MusicTrackMatcher` (titre normalisé sans accents ni ponctuation, artiste égal ou contenu, durée à ±2 s, préférence
au même album puis au morceau téléchargé) et `MusicTrackResolver` : quand l'identifiant du pad est absent de la bibliothèque, le morceau est cherché par ses informations ; l'identifiant trouvé est
retenu **par Mac** (`UserDefaults`, clé `musicTrackIDMap`), **jamais dans le spectacle** (le même `.lalabob` sert sur tous les Mac). Utilisé par la disponibilité (☁ / « Introuvable », rangée sous
l'identifiant du pad : l'affichage ne change pas), la lecture (`MusicPlaybackCoordinator.resolver` ; un identifiant refusé par Music déclenche une recherche puis un second essai ; le suivi de fin de morceau
utilise l'identifiant local) et la pochette. Une correspondance devenue fausse (morceau supprimé) est oubliée. 11 tests (`MusicTrackResolverTests`) ; essai sur la vraie bibliothèque de ce Mac avec les 45 morceaux de la v17 :
43 trouvés par identifiant, « Petit garçon » (Graeme Allwright, identifiant différent) retrouvé par ses informations, « Silent Night » (Klaus Nomi) absent de la bibliothèque.
**Écart avec ce qui a été annoncé** : deux candidats de même titre, artiste et durée (±2 s) sur des albums différents ne rendent pas « Introuvable » : le meilleur est pris (c'est le même enregistrement).
**Limites** : la recherche part du titre seul (25 résultats) ; un morceau dont le titre diffère légèrement d'un Mac à l'autre n'est pas retrouvé ; première ouverture d'une grille de 45 morceaux sur un Mac neuf =
quelques secondes de recherches en arrière-plan, ensuite instantané. **À essayer sur le 2ᵉ Mac** : ☐ ouvrir la v17 : les pads de la grille 5 ne sont plus « Introuvable » (sauf les absents de la bibliothèque)
☐ un appui joue le bon morceau, barre de progression et fin de morceau ok ☐ pochette dans le panneau du bas ☐ les morceaux restés dans le nuage affichent ☁ ☐ ⌘S : le spectacle ne change pas.

### J34 — Deuxième fenêtre d'un spectacle 🟡 code terminé, à essayer sur deux écrans (branche `j34/deuxieme-fenetre`, plan : `docs/plan-deuxieme-fenetre.md`)
Demande du 13/12/2026 : une copie de la fenêtre du spectacle ouvert, à poser sur un écran étendu, synchrone avec la première.
Décisions : **miroir strict** (même grille, même sélection, même cadenas), **copie complète** de la fenêtre, **pas de réouverture
automatique** au relancement. Principe : la 2e fenêtre affiche **la même `ShowController`** (un seul moteur audio, rien à synchroniser).
Points délicats : ⌘Z depuis le miroir (`UndoManager` du document), ne pas détacher le contrôleur MIDI / DMX en fermant le miroir,
alertes affichées dans la fenêtre active seulement.
**Fait (13/12/2026)** : `ShowWindowRegistry` (Engine, références faibles, 6 tests), `LalabobDocument.id`, scène `WindowGroup(for: UUID)` + `MirrorWindow`
(`App/LalabobDocument.swift`), Fenêtre › Nouvelle fenêtre du spectacle (⌥⌘N), `isMirrorWindow` (la copie ne prend jamais l'`UndoManager`),
Annuler / Rétablir remplacés par des commandes qui passent par le spectacle de la fenêtre active (un champ de texte en saisie garde son ⌘Z),
alertes de `ContentView` seulement dans la fenêtre active, la copie ne détache jamais le contrôleur MIDI / DMX. `make build` vert ; tests verts
sauf `MusicBridgeTests` « Audio Hijack » (dépend du temps : échoue dans la suite complète, passe seul). **Écart avec le plan** : une seule copie par
spectacle (rouvrir la commande ramène la fenêtre existante). **Limite** : le menu Annuler n'est pas grisé quand il n'y a rien à annuler.
**Non essayé** : aucun essai sur deux écrans (check-list dans `docs/plan-deuxieme-fenetre.md`).

## Risques suivis

| Risque | Parade |
| --- | --- |
| Latence / craquements à forte charge | Test de charge dès J1, Instruments |
| Comportements MIDI non documentés (APC surtout) | Pilotes isolés, messages enregistrés, essais matériels tôt |
| Glisser-déposer SwiftUI limité (⌥ pour dupliquer) | Repli AppKit pour la grille si besoin |
| Format MIDI attendu par LightKey | Relevé le 01/11/2026 : Note On / Note Off, canal 1, notes de la disposition du contrôleur (ADR 0006) |
- **Tête de lecture déplaçable et menu « ⋯ » (31/10/2026)** : un clic ou un glisser sur l'onde place la tête de lecture
  (la position est appliquée au relâchement ; le son reprend à ce point, en restant en pause s'il l'était ; sur un pad à l'arrêt,
  il démarre à ce point). `AudioEngineControlling.seek`, `AudioClip.playbackOffset` (borné à la partie élaguée),
  `ShowController.seek` (ignoré si verrouillé). Limite : le déplacement relance la voix (micro-coupure possible).
  Le menu « Actions » devient un menu **trois petits points** (icône `more`) qui affiche ses raccourcis : ⌘X, ⌘C, ⌘V, ⌘D, ⌘⌫.
  Tests : `SeekTests` (10), `ClipSettingsTests` (+4), `ClipEditingTests` (+2). **À essayer** : les raccourcis du menu ne
  doivent pas gêner l'édition du titre / sous-titre (⌘C / ⌘V dans un champ).
- **Menu contextuel des pads et panneau verrouillé (31/10/2026)** : (a) clic droit sur un pad de la grille =
  menu avec les principales actions du panneau — Lecture / Relancer, Pause / Reprendre, Arrêter, Boucle, Nouvel appui,
  Couleur, puis Couper / Copier / Coller / Dupliquer / Vider avec leurs raccourcis (⌘X ⌘C ⌘V ⌘D ⌘⌫) ; le pad cliqué devient la
  sélection au moment de l'action. Case vide : Coller. Pad lumière : Tester, Couleur, actions. (b) **Panneau du bas en mode
  verrouillé**, version lecture seule : il s'affiche **dès qu'un son est lancé** (clic, contrôleur physique ou menu) et montre
  ce son ; lecture / relance, pause, stop et tête de lecture (clic ou glisser sur l'onde) restent actifs ; couleur, actions,
  « Nouvel appui », titre et sous-titre (plus de double-clic), volume du pad, boucle, fondus et élagage sont figés ou masqués.
  `ShowController.playPad(at:)` (lecture sans refus quand verrouillé) ; `seek` n'est plus refusé verrouillé (il ne modifie pas le
  spectacle) ; verrouillé, un son lancé devient la sélection. 6 tests (`LockTests`). **À essayer** : clic droit sur un pad non
  sélectionné puis ⌘C / ⌘V ; en mode verrouillé, lancer un son au contrôleur et voir le panneau apparaître.
- **Volume et fondus réglables verrouillé (31/10/2026)** : réglages de jeu, autorisés par `commit(…, allowedWhenLocked:)` pour
  `setGain` et `setFades`, et `previewGain` (direct) ; élagage, boucle, « Nouvel appui », couleur, textes et actions restent refusés.
  Dans le panneau verrouillé : jauge de volume et fondus sur l'onde actifs, poignées d'élagage masquées. Ces réglages sont
  enregistrés dans le spectacle ; ⌘Z reste refusé verrouillé (comme toute annulation). Tests : `ClipEditingTests` (+1, 2 adaptés).
- **Couleurs dans le menu contextuel (31/10/2026)** : le sous-menu « Couleur » propose les 16 teintes avec leur pastille (fond + point vif,
  dessinée en image car un menu n'affiche pas de vue SwiftUI), coche sur la teinte en cours, et un sous-menu « Intensité de la LED ».
  Rendu à vérifier à l'œil (les pastilles doivent rester en couleur).
- **Cases vides verrouillé (01/11/2026)** : plus de « Déposer un son » / « Nouvelle cue » quand le spectacle est verrouillé ; la case garde sa bordure pointillée discrète.

### J5 — clôture du volet code (01/11/2026)
- **Audit des contrastes fait** (WCAG, calcul automatisé) : pour les 16 teintes, titre de pad ≥ 5,76 : 1, sous-titre (88 %) ≥ 4,87 : 1, couleur vive sur
  le fond de fenêtre ≥ 5,58 : 1 (AA = 4,5 ; 3 pour les éléments d'interface). Textes d'interface sur fond : principal ≥ 15 : 1, secondaire ≥ 8,5 : 1,
  tertiaire ≥ 5,7 : 1. Verrouillé par 48 tests (`ContrastTests`) : une teinte modifiée trop pâle ou trop sombre fera échouer `make test`.
  Reste à l'œil : les états désactivés et les bordures décoratives (case vide, 11 % de blanc) ne sont volontairement pas soumis au seuil.
- **Badge « ON » des cues lumière : abandonné** (l'état de LightKey n'est pas connu de Lalabob, ADR 0004). **Vumètre réel : reporté au J6.**
- **Reste du J5 = validation humaine** : comparer l'app à la maquette côte à côte (je ne peux pas ouvrir l'artefact), puis essai réel.
- **Noms de colonnes modifiables (01/11/2026)** : double-clic sur le titre d'une colonne (déverrouillé) pour le renommer ; Entrée ou clic ailleurs valide,
  Échap annule. `ShowController.renameColumn(at:to:)` (nom vide refusé, 80 caractères, une annulation, refusé verrouillé). 4 tests (`EditingTests`).
  Le nom de la colonne apparaît aussi dans l'infobulle de position des pads (ex. « C2·L5 »).
- **Alignement des colonnes lumière (01/11/2026)** : la zone ambrée ajoutait 8 px de marge en haut, ce qui décalait en-têtes et pads des colonnes lumière par rapport aux colonnes sons. Marge horizontale seulement ; le cadre ambré déborde de 8 px et occupe toute la hauteur de la grille. Vérifié sur l'aperçu.
- **Sélection multiple (01/11/2026)** : **⇧-clic** = rectangle de cases depuis l'ancre (le pad principal), **⌘-clic** = ajout / retrait d'une case, clic simple = une seule case.
  `ShowController.selectedPositions` (+ `selection` = case principale ; l'affecter désélectionne le reste), `press(at:mode:)`. Sur plusieurs pads :
  **⌘C / ⌘X / ⌘V** gardent la disposition (collé à partir du coin haut-gauche de la sélection ; ce qui sort de la grille ou tombe dans une colonne d'un
  autre type est ignoré, le reste est collé), **⌫** vide tout, **⌘D** copie chaque pad dans la première case libre en dessous, **glisser** un pad
  de la sélection déplace tout le groupe du même décalage (refusé s'il sortirait de la grille, changerait de type de colonne ou écraserait un pad hors
  sélection), **⌥-glisser** le copie (cases libres exigées). Une seule annulation par opération ; refusé verrouillé (où le clic joue, sans sélection multiple).
  L'inspecteur reste pour un pad seul ; avec plusieurs pads, une barre indique le nombre et propose les actions (menu « ⋯ », Désélectionner).
  Le menu contextuel agit sur toute la sélection si le pad cliqué en fait partie. Limites : couleur, volume etc. ne s'appliquent qu'à un pad à la fois ;
  pas de ⌘A ni de sélection au lasso. 22 tests (`MultiSelectionTests`). **À essayer** : ⇧-clic, glisser un groupe, ⌥-glisser, ⌘V d'un groupe sur la grille.
- **Aperçu des cases cibles d'un glisser de groupe (01/11/2026)** : pendant le survol, chaque case où le groupe tomberait est teintée en blanc (contour pointillé) ;
  en rouge si le dépôt serait refusé (hors grille, colonne d'un autre type, pad écrasé) ; badge « Copie » avec ⌥. `ShowController.updateDragPreview` /
  `dragPreview` / `beginDrag` / `endDrag`, qui partagent le même plan de calcul (`blockPlan`) que le déplacement réel : l'aperçu ne peut pas mentir.
  Pas d'aperçu pour un pad seul ni pour un fichier venu du Finder. 7 tests (`MultiSelectionTests`). **À essayer** : glisser un groupe et regarder les cases s'allumer.

### J6 — avancement (01/11/2026)
- **Cartes sous les colonnes sons : volume + vumètre réel** ✅ code terminé, essai sur le vrai son à faire. Chaque colonne son a sous sa grille une carte
  (fond `Surface.panel`, coins arrondis) avec le fader vertical, un **vumètre stéréo** (deux barres fines : vert, ambre au-delà de 82 %, rouge à 0 dB)
  et la valeur en dB. Le signal affiché est **réel** : une prise de mesure (`installTap`) sur la sortie de chaque mélangeur de colonne, donc **après
  le fader**, calcule la crête de chaque bloc (`vDSP_maxmgv`, une écriture atomique ; ni verrou ni allocation) dans `ColumnMeters` (`Synchronization.Atomic`,
  bibliothèque standard : pas de dépendance tierce). L'interface lit `ShowController.meters` à 30 images/s ; `MeterBallistics` : montée immédiate,
  descente à 0,45 hauteur/s ; échelle −60 dB … 0 dB (`Gain.meterFraction`). La prise est reposée au redémarrage du moteur (changement de sortie) et
  les crêtes remises à zéro (pas de barre figée). Colonnes lumière : pas de carte (les faders lumière en CC sont abandonnés, ADR 0004).
  Actif aussi verrouillé. 12 tests audio (`MeterTests`, dont la mesure réelle en rendu hors ligne) + 1 test Engine.
  **À essayer** : plusieurs sons simultanés, les barres suivent-elles à l'oreille ? Pas de charge CPU anormale (8 vumètres à 30 images/s) ; changement de sortie en jouant.
- **Faders des colonnes lumière (01/11/2026, retour de l'utilisateur : « comme l'Akai »)** : les colonnes lumière ont leur carte sous la grille, avec un fader
  (0–100 %, double-clic = 100 %), un soleil dont l'opacité suit le niveau, et « 75 % · CC 54 ». Même principe que les notes (ADR 0004) : **fader physique** →
  l'écran suit (LightKey l'a reçu du contrôleur, rien n'est renvoyé) ; **fader à l'écran** → `ShowController.setLightFader` règle le niveau et
  `ControllerSession` envoie le **CC du fader de la même colonne** (APC : 48 + colonne, canal 1, valeur 0…127) sur « Lalabob Lumière » ; LightKey doit avoir
  le même mapping sur ce port. Envoi ordonné (file unique : la dernière valeur gagne), valeur inchangée sur 7 bits non renvoyée, un mouvement physique remet
  le dernier envoi à zéro. **Launchpad (sans fader) : on emprunte la correspondance de l'APC** (choix à confirmer) ; **aucun contrôleur connu : rien n'est envoyé**
  (le niveau change à l'écran). Le 9e fader (CC 56) n'est jamais produit. `ControllerDriver.faderEvent` (pilote pur) + 5 tests, 8 tests Engine.
  **À essayer** : dans LightKey, ajouter « Lalabob Lumière » avec le mapping des faders 7 et 8 de l'APC ; bouger les faders à l'écran et à la main.
- **Grille adaptée à la hauteur de la fenêtre (01/11/2026)** : en plein écran d'un portable (900 pt), grille, cartes de volume et barre du bas tiennent sans défiler.
  `GridDensity.fitting(availableHeight:)` (LalabobDesign, pure) fait rétrécir ensemble les **pads** (56 → 38 pt au minimum) et la **piste des faders** (120 → 64 pt)
  selon la hauteur disponible = fenêtre − en-tête (57) − barre du bas (197, **toujours réservée** : la grille ne bouge pas quand un son démarre ou qu'on
  sélectionne un pad). Posée dans l'environnement par `ContentView` (`\.gridDensity`). Marges verticales de la grille : 20 → 12. Sous ~ 520 pt de grille
  (fenêtre < ≈ 775 pt de haut), la zone défile. Vérifié sur l'aperçu « Plein écran portable (1440 × 900) ». 10 tests (`GridDensityTests`).
- **Lecture à la souris : double-clic (01/11/2026, demande de l'utilisateur)** : un clic simple ne joue plus, **verrouillé comme déverrouillé** ; il sélectionne le pad
  (verrouillé : le panneau de jeu s'ouvre pour un son, pas de sélection multiple), le **double-clic** joue (son ou cue lumière → LightKey). Le contrôleur physique joue
  toujours d'un appui. `ShowController.press(at:mode:)` = sélection seule ; `audition(at:)` joue même verrouillé ; VoiceOver : l'action par défaut joue, « Sélectionner » en
  action nommée ; infobulle « Clic : sélectionner · Double-clic : jouer ». Remplace la règle du 30/10 « verrouillé = un clic joue ». 5 tests adaptés ou ajoutés.
  Interprétation : j'ai appliqué la règle aux deux modes ; si seul le mode verrouillé devait garder le clic simple, c'est une ligne à changer.
- **Barre d'en-tête réorganisée (01/11/2026)** : tout à gauche, dans l'ordre — bouton de la bibliothèque, logo « Lalabob », nom du spectacle, onglets de grilles
  (collés à gauche même peu nombreux, défilement horizontal au-delà de la place disponible) ; tout à droite — contrôleur, sortie audio, cadenas, Tout arrêter.
- **Bande vide en haut de la fenêtre (01/11/2026, corrigé après capture de la vraie fenêtre)** : titre masqué, SwiftUI laissait la barre de titre invisible (~ 31 pt) en bande vide
  au-dessus de l'en-tête, et la zone à gauche des boutons de fenêtre avait une autre teinte. `ContentView` ignore maintenant la zone de sécurité du haut : l'en-tête remonte
  jusqu'au bord et les boutons de fenêtre se posent sur sa partie gauche. Verrouillé, le bouton de la bibliothèque n'est plus qu'absent (plus de trou avant le logo).
  Largeur minimale de la fenêtre portée de 1100 à **1320 pt** : à 1100, bibliothèque ouverte, la zone lumière était coupée à droite.
- **Marge de l'en-tête à gauche : 88 pt (01/11/2026)** : les boutons de fenêtre finissent vers 70 pt ; 72 pt laissait le logo (ou le bouton de la bibliothèque, déverrouillé) à ~ 4 pt du bouton vert. 88 pt = 18 pt d'air. Vérifié sur une capture de la vraie fenêtre.
- **Forme d'onde des MP3 (01/11/2026, bug trouvé en essai)** : la barre du bas n'affichait rien pour de nombreux MP3 (« Forme d'onde indisponible »). Cause, reproduite sur 13 des 17 MP3
  d'un vrai spectacle : `AVAudioFile.length` est une **estimation** pour les formats compressés (MP3 à débit variable : 1 à 3 000 trames de trop) ; l'analyse lisait jusqu'à cette
  longueur et la lecture échouait avec `eofErr`. `Waveform.analyze` lit désormais **jusqu'à la vraie fin**, garde un pic par bloc de 1 024 trames puis regroupe selon le nombre réel de
  trames lues ; une erreur de lecture après du son donne une forme tronquée plutôt qu'absente. Le cache disque passe en « v2 » (les anciennes formes, parfois tronquées, sont ignorées).
  Le moteur audio n'est pas touché : `read(into:)` lit simplement un peu moins que `length` (≤ 70 ms) sans erreur (vérifié sur les mêmes fichiers). 3 tests (AAC, fichier plus court
  que son en-tête, fichier vide). Limite : durée annoncée du MP3 et durée lue diffèrent de quelques dizaines de ms (sans effet audible).
- **Mouvements (01/11/2026)** — principe : courts (≈ 0,3 s), utiles (ils expliquent un changement), jamais décoratifs ; rien sur les vumètres ni les faders ; coupés par « Réduire les animations ».
  **Faits** : (1) la **bibliothèque** glisse depuis la gauche (fondu) en s'ouvrant, se fermant, ou au verrouillage ; (2) la **barre du bas** (inspecteur ou barre de sélection multiple) glisse depuis
  le bas, seulement à l'apparition / disparition (passer d'un pad à l'autre ne l'anime pas) ; (3) **changement de grille (onglet)** : **défilement de page, seuls les 64 pads bougent** (décision de l'utilisateur) — en avançant dans les onglets la nouvelle page arrive par le bas et l'ancienne sort par le haut, en reculant l'inverse ;
  noms de colonnes et cartes de volume restent en place ; la molette ne change jamais de grille (onglets, ⌘1…⌘9 et contrôleur seulement : sûr en spectacle) ; `PadsPager` (`GridView.swift`) garde la page affichée en état et
  montre l'ancienne grille en image sans interaction pendant 0,42 s ; la grille n'est pas recréée, le focus clavier est conservé ; `Motion.pageScroll` ; (4) le **bandeau « verrouillé »** entre et sort en glissant. Réglages dans `Motion` (LalabobDesign). **Faits ensuite (01/11/2026, branche `j7/bouton-cue-rond`)** : (5) la **pastille de l'onglet actif** glisse d'un onglet à l'autre (`matchedGeometryEffect`, `Motion.tabSelection`) ; (6) ~~valeurs en dB en `numericText`~~ **retiré** (retour d'essai : gênant pendant un glisser de fader) ; (7) la **bascule du cadenas** fond et se contracte (`Motion.value`, 0,3 s) ; (8) la **lueur d'un pad** (contour et halo) s'éteint en fondu de 0,7 s à l'arrêt du son, sans animer l'allumage (`Motion.glowOut`). Tous coupés par « Réduire les animations ». Compile ; pas de test automatique (vues). **À voir à l'œil.** **Non faites, volontairement** : retour visuel de l'appui sur un pad (mouvement sur les pads en jeu), fondu enchaîné de l'en-tête de l'inspecteur (intérêt faible), `numericText` (dB, temps). À éviter : tout mouvement sur les pads pendant le jeu, rebonds, parallaxe.
- **Zone lumière sans carte (01/11/2026, demande de l'utilisateur)** : la grande carte ambrée (fond + cadre arrondi) autour des 2 colonnes lumière est supprimée ; une **ligne verticale ambrée** (1 pt) les sépare des
  colonnes sons, au même emplacement, avec les marges de la grille (réponses : « même emplacement » et « touche d'ambre discrète » — ligne, icône projecteur, liseré des cartes de fader). Zone de largeur fixe (264 pt).
- **Fondu à l'arrêt, anti-clic (01/11/2026, demande de l'utilisateur)** : chaque arrêt d'un son de la grille descend à zéro en **40 ms** (quart de cosinus, `StopFade`) au lieu d'une coupure nette : bouton Stop,
  menu contextuel, nouvel appui en mode « Arrêter », « Tout arrêter » (Échap). L'état passe tout de suite à « arrêté » (interface, LED, vumètre) ; le lecteur n'est coupé qu'à la fin du fondu ; un son **en pause**
  s'arrête net (rien ne sonne) ; un nouveau départ pendant le fondu l'annule et repart à plein volume. En temps réel, le volume du lecteur est abaissé par pas de 4 ms ; en rendu hors ligne (tests), le fondu avance
  trame par trame (blocs de 64) : déterministe. **Non concerné** : le **redémarrage** d'un son qui rejoue (nouvel appui en mode « Relancer ») reste une coupure suivie d'un départ immédiat (un fondu retarderait l'attaque ;
  un vrai enchaînement demanderait un 2ᵉ lecteur), et la pré-écoute de la bibliothèque. 11 tests (`StopFadeTests` : courbe, pas de marche > 0,02, monotone, stopAll, retrigger-arrêt, redémarrage pendant le fondu, pause) ;
  2 tests existants attendent désormais le silence après le fondu. **À écouter** : un son soutenu (nappe, voix) qu'on arrête — plus de clac ?
- **Raccourcis de lecture du pad sélectionné (01/11/2026, demande de l'utilisateur)** : **Espace** = pause si le son joue, reprise s'il est en pause, lecture s'il est arrêté (cue lumière : envoi) ;
  **Retour** = lecture / relance (selon « Nouvel appui »). Actifs quand la grille a le focus, aussi verrouillé ; Échap = Tout arrêter inchangé. `ShowController.togglePlaybackOfSelection` / `playSelection`
  (`GridView.onKeyPress`). 4 tests (`LockTests`), verts dans Xcode (196 tests Engine). **À essayer** : Espace après un double-clic sur un pad,
  puis après un clic dans l'inspecteur (le focus doit revenir à la grille en recliquant un pad). Non fait : arrêt du seul pad sélectionné au clavier.
- **Curseurs, infobulles et survol (01/11/2026, demande de l'utilisateur)** : voir `docs/DESIGN.md`. `interactiveCursor` / `hoverHighlight` / `HelpText`
  (`LalabobDesign/Interaction.swift`), 4 tests (`HelpTextTests`). Compile ; tests Design verts. **À essayer à la souris** : chaque zone survolée, verrouillé puis déverrouillé ;
  le curseur repasse-t-il bien en flèche sur un bouton grisé ? la main fermée pendant un glisser de fader ?
- **Poids des spectacles : sons embarqués, nettoyés (01/11/2026, étude « embarquer ou lier », piste A)** : les sons restent **dans** le paquet `.lalabob` (un seul fichier à copier sur
  l'autre Mac, aucun lien cassé possible en scène). Trois corrections : (1) à l'enregistrement, **un son que plus aucun pad n'utilise quitte le paquet**
  (`ShowPackage.wrapper` filtre sur `Show.usedAudioFileNames` ; annuler la suppression d'un pad le réintègre tant que le spectacle reste ouvert) ; (2) à l'ouverture,
  **seuls les sons utilisés sont copiés** dans le dossier de travail (un ancien paquet alourdi s'ouvre plus vite) ; (3) l'**infobulle du nom du spectacle** (en-tête)
  affiche le poids des sons et ce qui sera retiré (`AudioFolderUsage`). 4 tests modèle + 4 tests Engine. Pistes écartées : liens (cassés, signets sandbox par fichier) et
  mode double (Ableton / QLab), à rouvrir seulement si un vrai spectacle devient trop lourd. **À essayer** : ouvrir un vrai `.lalabob`, retirer un pad, ⌘S, comparer
  la taille du paquet ; survoler le nom du spectacle.
- **Grille : les pads suivent la hauteur, les faders non (01/11/2026, demande de l'utilisateur)** : `GridDensity.fitting` donne maintenant toute la hauteur libre aux **pads**
  (plus hauts dans une grande fenêtre, jusqu'à `maximumPadHeight` = 110 pt) ; la **piste des faders reste à 120 pt**. Elle ne rétrécit (jusqu'à 64 pt) qu'en dernier recours,
  quand les pads ont atteint leur minimum (38 pt) dans une fenêtre basse. 12 tests (`GridDensityTests`). **À essayer** : agrandir et réduire la fenêtre, plein écran.
- **Bouton lecture / stop sur chaque pad son (01/11/2026, demande de l'utilisateur)** : un bouton rond à deux états à côté de l'égaliseur, dans la rangée du titre : triangle (à l'arrêt ou en pause) /
  carré (en lecture). `ShowController.togglePlayStop(at:)` : joue un son à l'arrêt, **reprend** un son en pause, arrête un son qui joue ; marche verrouillé ; sans effet sur une case vide ou une cue
  lumière (pas de bouton). 4 tests (`LockTests`). Pas de bouton sur les pads lumière. **À essayer** : cliquer le bouton sans que le pad se déplace ; glisser un pad par ailleurs ; pad de 38 pt (fenêtre basse).
- **Titre et sous-titre modifiables sur le pad (01/11/2026, demande de l'utilisateur)** : déverrouillé, un **double-clic sur le titre ou le sous-titre d'un pad** (dans la grille) le modifie sur place
  (`InlinePadText`, `GridView.swift`) ; Entrée ou clic ailleurs valide, Échap annule, un titre vide est refusé (comme dans l'inspecteur) ; un double-clic ailleurs sur le pad le joue toujours.
  Verrouillé : rien ne change (le double-clic joue). Passe par `updatePad` : une annulation (⌘Z). Sans test automatique (vue SwiftUI).
  **À essayer** : double-clic sur le titre, sur le sous-titre (même vide), Échap, changer d'onglet pendant la saisie, ⌘Z.

### J8 — Import d'un Live Set Ableton ⏸ mis de côté (25/11/2026)
Le brouillon (module `LalabobImport`, `AbletonImporter`, menu Fichier › « Importer un Live Set Ableton… », ADR 0007) n'a jamais été
compilé ni essayé : il est **retiré de `main`** et conservé tel quel sur la branche **`j8/import-ableton`** (issue de `j7/filtre-colonne`
1.1.1). À reprendre plus tard : rebaser cette branche sur `main`, compiler, `make test`, essai avec le dossier `Bob play`.

### J11 — Grilles Apple Music 🟡 code terminé, essai réel à faire (spec : `docs/spec-grilles-apple-music.md`, maquette : https://claude.ai/artifact/D4SxFzh7BsjY6vbmTasWoZ)
Décisions (27/11/2026) : Apple Events (pas de compte développeur) ; grilles Music + lumière ; un morceau à la fois, fondu enchaîné de 1 s ;
ré-appui = pause / reprise ; fin = silence (`play … once`) ; extrait de 30 s pour la pré-écoute ; dépôt multiple colonne par colonne ;
Échap arrête Music avec un fondu de 0,3 s ; départ à un moment précis : plus tard.
- **Étape 0 — socle (27/11/2026)** : volume d'Apple Music par AppleScript (`NSAppleScript`) au lieu de ScriptingBridge, erreur exacte affichée,
  « Vérifier la connexion » (lit le volume) ; autorisation `com.apple.security.scripting-targets` (groupes d'accès déclarés par Music :
  `playback`, `library.read`, `library.read-write`). Lecture du dictionnaire de Music (`com.apple.Music.sdef`) : `play … once`, `folder playlist`
  + `parent`, `download`, `artwork` (`raw data`), `player position` / `player state` existent ; **aucune propriété « téléchargé »** pour un morceau :
  à déduire (classe `file track` = local, `shared track` = nuage) ⚠︎ à vérifier sur le Mac. Prototype de capture du son : reporté à l'étape 5.
- **Étape 1 — modèle et types de grille (27/11/2026, branche `j11/grilles-apple-music-modele`)** ✅ code. `GridKind` (standard / Apple Music),
  `ColumnKind.music`, `Pad.music` (`MusicTrackRef`), format **version 3 écrite seulement si nécessaire** ; validation (types permis par grille,
  identifiant hexadécimal) ; conversions (grille, colonne, pad ; un morceau ne devient rien d'autre). Colonnes lumière communes : une grille
  Apple Music reçoit des colonnes Music. Moteur : `addGrid(kind:)`, `setGridKind`, `gridKindRemovedPads` (une annulation, refusé verrouillé),
  type de colonne limité par la grille, fader physique ignoré sur une colonne Music. Interface : bouton + des onglets (Sons et lumière / Apple Music),
  Grilles › Nouvelle grille Apple Music (⌥⌘T), clic droit sur l'onglet › Type de grille (confirmation qui nomme les pads supprimés), note rose
  sur l'onglet, types de colonne proposés selon la grille, carte « Volume : 9e fader » sous une colonne Music. 19 tests (`MusicGridTests`,
  `MusicGridEditingTests`). **Pas encore** : panneau des playlists, lecture (étapes 2 et 3). Interface compilée, pas regardée à l'œil.
- **Étape 2 — panneau des playlists et dépôt (27/11/2026, branche `j11/grilles-apple-music-playlists`)** ✅ code. `MusicScripting` (une seule
  façon d'adresser Music, texte échappé), `AppleMusicLibrary` (dossiers et playlists, morceaux, recherche dans la bibliothèque, téléchargement,
  « Ouvrir Music » ; ne lance jamais Music tout seul), `MusicLibraryController` (arbre des dossiers, recherche, sélection Maj / ⌘, nuage,
  « Téléchargés seulement »). Dépôt : `musicDropPositions` (case visée vers le bas, cases occupées sautées, puis colonne Music suivante),
  `dropMusicTracks` (une annulation, teinte stable par morceau, reste signalé), aperçu numéroté pendant le glisser, jeton validé (`MusicDragToken`).
  Interface : `MusicLibraryView` à la place de la bibliothèque sur une grille Apple Music ; panneau du bas d'un pad Music (morceau d'origine,
  playlist, vignette, ce qui n'est pas disponible). 13 tests (fausse bibliothèque). **Rien n'a été essayé avec la vraie app Music** :
  les scripts AppleScript (`AppleMusicLibrary`) n'ont pas de test automatique. **Pas encore** : lecture (étape 3), onglet Internet,
  extraits, vraies pochettes (étape 4).
- **Étape 3 — lecture (27/11/2026, branche `j11/grilles-apple-music-lecture`)** ✅ code. `AppleMusicPlayer` (AppleScript : `play … with once`,
  pause, reprise, stop, position, état ; scripts compilés et lecture d'état vérifiées sur le vrai Music), `MusicPlaybackCoordinator` (un morceau à
  la fois pour toute l'app ; ré-appui = pause / reprise ; autre pad = fondu enchaîné de 1 s par le volume de Music ; stop de colonne = fondu de 1 s ;
  Échap = fondu de 0,3 s ; fin du morceau ou changement de morceau dans Music détectés 4×/s ; le 9e fader change la cible d'un fondu en cours ;
  Music fermé / morceau introuvable → bandeau). L'état est publié comme celui d'un son : lueur, progression, LED qui pulse, bouton stop rouge des
  colonnes Music sur l'APC. Contrôleur : un appui sur un pad Music le joue (verrouillé aussi). Disponibilité des pads (☁ nuage, « Introuvable »)
  relue à l'affichage d'une grille Apple Music (script vérifié). Panneau du bas : lecture / pause, stop, temps, barre de position cliquable.
  9 tests (faux lecteur). **Pas essayé en vrai** : lancer un morceau, fondu enchaîné à l'oreille, fin détectée.
- **Étape 4 — extraits, recherche internet, pochettes (27/11/2026, branche `j11/grilles-apple-music-extraits`)** ✅ code. `ITunesCatalog` (recherche publique
  d'Apple, sans clé : seul le texte cherché part ; seules les adresses https d'Apple sont suivies), onglet **Internet** du panneau (pochette, titre,
  artiste, durée, extrait, « Ajouter… » qui ouvre le morceau dans l'app Music, car sans compte développeur Lalabob ne peut pas l'ajouter lui-même),
  bouton ▶ d'**extrait de 30 s** sur chaque morceau (téléchargé une fois dans un cache, joué par la pré-écoute de Lalabob, sans toucher à Music ;
  pour un morceau de la bibliothèque, l'extrait est cherché d'après le titre et l'artiste), **pochette** dans le panneau du bas (celle de Music par
  AppleScript, vérifié : JPEG ; sinon celle du catalogue). Autorisation réseau (`network.client`). 7 tests (faux catalogue, réponse JSON réelle
  reproduite). **Limite** : l'extrait d'un morceau de la bibliothèque peut être celui d'une autre version du même titre.
- **Étape 5 — vumètre d'Apple Music, essai (27/11/2026, branche `j11/grilles-apple-music-finitions`)** ✅ code, **non essayé**. `ProcessAudioMeter`
  (LalabobAudio) : capture du son de Music par `CATapDescription` (son non modifié), agrégat privé, crête par bloc sur le fil audio (sans verrou ni
  allocation) ; activé par l'interrupteur « Vumètre d'Apple Music (essai) » du panneau ; le vumètre apparaît sous la colonne du morceau en cours.
  À vérifier : autorisation d'enregistrement audio dans le bac à sable, et **si un morceau protégé est capté ou donne du silence**.
- **Étape 6 — documentation** : `docs/GUIDE.md` (grilles Apple Music, dépannage), aide intégrée (rubrique « Grilles Apple Music »), ADR 0010.
- **Pont audio (27/11/2026, branche `j11/pont-audio-apple-music`, ADR 0011)** ✅ code, **non essayé**. Option « Son de Music par Lalabob » :
  `ProcessAudioBridge` capte Music (`CATapDescription`, `mutedWhenTapped` : Music muet pendant la capture, audible de nouveau si Lalabob s'arrête),
  `AudioRingBuffer` (un écrivain, un lecteur, ~40 ms d'avance, rattrapage de dérive, gain lissé ; seule exception `@unchecked Sendable`, ADR 0011),
  `attachExternal` (nœud source branché sur le mélangeur de la colonne du morceau, suit un changement de sortie). Le coordinateur fait ses fondus
  dans Lalabob, branche le son sur la colonne du pad joué, et défait le pont si la capture s'arrête ou reste muette (morceau protégé ?).
  Colonnes Music avec pont : fader, vumètre et filtre comme une colonne son (fader physique de l'APC aussi). Le prototype de vumètre seul est
  remplacé. 15 tests (tampon, rendu hors ligne du moteur, coordinateur avec fausse capture). **À essayer** : ☐ autorisation demandée ☐ un morceau
  d'abonnement passe-t-il (ou silence → option coupée) ? ☐ fader et filtre de la colonne ☐ fondu enchaîné à l'oreille ☐ changer de sortie en jouant
  ☐ quitter Lalabob en plein morceau : Music redevient audible ☐ décalage audible ?
- **Pont audio, retour d'essai (27/11/2026)** : le son passe (un morceau protégé **est** capté) mais **grésille**. Corrections : la capture suit
  l'horloge de la **sortie choisie dans Lalabob** avec la compensation de dérive de macOS (`kAudioSubTapDriftCompensationKey`), fréquence réelle de
  l'agrégat (et non celle annoncée par la capture), entrées de la sortie (ex. MOTU M2) sautées avant le son capté, lecture du tampon à **vitesse
  ajustée** (±1 %, interpolation) au lieu de sauts, avance de ≈ 65 ms, capture relancée au changement de sortie ; **diagnostic** dans le panneau
  (fréquences, coupures, sauts). 3 tests de plus. À réessayer.
- **Pont audio, fidélité (28/11/2026, branche `j11/pont-audio-fidelite`, retour d'essai : écho et son « pas exactement le même »)** ✅ code, **non essayé à l'oreille**.
  (1) Lecture du tampon **à vitesse fixe**, sans interpolation (la vitesse ajustée faisait onduler la hauteur et ternissait les aigus ; l'horloge est déjà suivie par la capture) ;
  (2) **tous les processus audio de Music** captés (relevé : Music n'en a qu'un ; `bundleIDs` essayé puis retiré). **Cause de l'écho à l'essai : Audio Hijack captait aussi Music** (deux copies ; et la capture de Lalabob devenait muette, d'où l'option coupée) : aucune autre app ne doit capter Music, **avertissement** dans le panneau si Audio Hijack / Loopback / SoundSource / Piezo est ouvert (`CaptureAppConflicts`) ;
  (3) avance 65 → ~43 ms. Tests : sinusoïde identique à la sortie du tampon, vitesse fixe. **À essayer** : ☐ plus d'écho ni de reverb ☐ comparer avec Music direct ☐ diagnostic « N processus captés » ☐ Audio Hijack fermé, option réactivée
  ☐ fader de colonne à fond bas : plus aucun son de Music (sinon, une fuite reste) ☐ coupures / sauts toujours à 0.
- **Lecture : arrêt au ré-appui, bug de synchro (27/11/2026, branche `j11/lecture-arret-synchro`)** ✅ code. (1) **Bug** (retour d'essai : en enchaînant,
  un morceau lancé restait affiché arrêté alors que Music le jouait) : une lecture de l'état de Music partie avant un changement de morceau et revenue
  après éteignait le nouveau pad (et arrêtait le suivi) ; de même, juste après `play`, Music annonce un instant l'ancien morceau. Corrigé : réponse
  périmée ignorée (numéro de geste et morceau attendu), délai de grâce de 1,5 s après un départ, deux lectures de suite pour conclure à la fin. Deux
  tests reproduisent le bug. (2) **Comportement** (décision du 27/11) : appui sur un morceau qui joue = **arrêt** en fondu de 1 s, appui suivant =
  départ au début ; en pause, un appui le **reprend** ; la pause est dans la barre du bas et sur Espace ; bouton du pad = lecture / stop.

- **Dossiers de playlists sous macOS 27 (03/12/2026, PR le 05/12, branche `j11/dossiers-playlists`)** ✅ code, compilé, **pas essayé avec la vraie app Music**. Sous macOS 27, `every user playlist`
  ne contient plus les dossiers : `AppleMusicLibrary` les lit par `every folder playlist` (nom et parent), avant les playlists, comme la barre latérale de Music. Panneau : chevron (dessiné) et dossier roses,
  nom en gras, dossier ouvert teinté, filet rose par niveau, nombre de playlists du dossier (sous-dossiers compris, `MusicLibraryController.playlistCount(inFolder:)`), liste jusqu'à 260 pt. 1 test.
  **À essayer** : ☐ dossiers et sous-dossiers de Music bien rangés (macOS 26 et 27) ☐ ouvrir / fermer un dossier ☐ compte affiché juste.

### J12 — Visite guidée 🟡 faite et essayée dans l'app, essai avec la troupe à faire (branche `j12/tutoriel`, empilée sur `j11/lecture-arret-synchro`)
Dossier : `docs/tutoriel/` (voir son `README.md`). Décisions (27/11/2026) : public de tous niveaux ; sons d'ambiance et de bruitage **CC0**
(Freesound) seulement, car redistribués ; **visite guidée sur le modèle d'Impro Match** (étapes à gauche, copie de l'app à droite, un geste par
étape, « Suivant » fait le geste) après l'abandon d'un premier tutoriel en longue page, jugé trop long et impossible à suivre en manipulant l'app.
- **Fait** : 30 sons téléchargés, préparés (`sons/prepare_sons.py` : 48 kHz, niveau homogène, boucles sans clic vérifiées) et crédités
  (`CREDITS.md`) ; spectacle d'entraînement **fabriqué** par `docs/tutoriel/generateur` avec `LalabobModel` (2 grilles, 30 pads).
  Visite `docs/tutoriel/visite/index.html` : 14 étapes, 5 chapitres, copie recalée sur une capture de la vraie fenêtre, **vrais sons** (9, dans
  `sons.js`) avec fader, filtre et vumètres qui marchent (Web Audio). Dans l'app : **Aide ▸ Visite guidée** (`App/TourView.swift`, proposée une
  fois à l'ouverture du premier spectacle), « Essayer maintenant » ferme la visite et ouvre une copie neuve du spectacle d'entraînement ;
  **Aide ▸ Ouvrir le spectacle d'entraînement** (`TrainingShow.freshCopy`). 4 tests (`TrainingShowTests`). **Essayé** : tout le parcours avec
  « Suivant » et avec les vrais gestes (double-clic, Espace, Échap, fader) dans un navigateur ; dans l'app, la visite s'affiche, joue la pluie,
  « Essayer maintenant » ouvre le spectacle et ferme la visite.
- **À essayer** : ☐ les sons à l'oreille (voir `docs/tutoriel/sons-selection.md`) ☐ faire suivre la visite à un membre débutant de la troupe,
  sans l'aider ☐ premier lancement sur un Mac neuf (la visite s'ouvre avec le premier spectacle).
- **Limite connue** : au tout premier lancement, macOS montre d'abord la fenêtre « Ouvrir » ; la visite n'apparaît qu'une fois un spectacle ouvert
  ou créé.
- **Reste** : publication en ligne (dépôt public dédié + GitHub Pages, comme Impro Match).
- **Refonte du 27/11/2026 (retour d'essai : « la colonne de gauche contraint tout, on a du mal à manipuler »)** : la copie occupe tout
  l'écran, l'élément à utiliser est mis en lumière et une **bulle** le suit ; 17 bulles en 5 chapitres ; chapitre **lumière** refait
  (pads Plein feu, Douche bleue, Contre rouge, Salle, Noir dans la copie ; une petite scène dans la bulle montre les faisceaux et
  l'intensité). Essayée dans un navigateur (parcours entier, 1440 × 880 et 1024 × 680) et dans l'app (accueil, saut de chapitre,
  double-clic réel sur Plein feu).
- **Vocabulaire de la lumière (27/11/2026, `docs/LEXIQUE.md`)** : « cue » → **lumière**, « appairage » → **relier aux projecteurs**
  (bouton **Relier**, « Reliée ✓ », « Délier », « C'est relié »), fader lumière → **Intensité 75 %** (le CC n'est plus affiché),
  « Tester » → **Essayer**, nouvel appui « laisse allumé / allume ou éteint », « Port Lalabob Lumière actif » → **Liaison avec les
  projecteurs prête**, canal LightKey → **canal des lumières** (réglage avancé), colonnes communes → **Mêmes lumières sur toutes les
  grilles**. LightKey n'est plus nommé que pour sa mise en route, le dépannage et le banc d'essai. Textes seuls (interface, aide, guide,
  DESIGN) ; identifiants du code inchangés. Compilé, 721 tests verts, vérifié à l'écran sur le spectacle d'entraînement.

### J14 — Lumière autonome en DMX 📝 à l'étude (plan : `docs/plan-lumiere-dmx.md`)
Proposition du 27/11/2026 : pour une petite salle (Chauvet DJ 4BAR LT BT, 4 projecteurs RVB, DMX 15 canaux ; boîtier FTDI type Open DMX), Lalabob pilote
la lumière lui-même, **sans retirer LightKey** (mode lumière au choix). États lumineux sur les pads (couleur et intensité de chaque
projecteur, strobo, fondu), carte de jeu sous les colonnes lumière (4 projecteurs, intensité, Noir). Rien n'est codé :
relevé du matériel fait, maquette faite (https://claude.ai/artifact/CZZXroPPftVsPD9Zkd8CTT) : couleurs chacun / ensemble (roue), alternance au tempo du son, programme et micro de la barre, faders à rôle (Général, Couleurs) et mini-barre dans la carte Général (piste C), Noir en fondu sur le bouton rond de l'APC ; cadenas compact (bouton carré, icône seule) dans l'en-tête.
- **Étape 0 — relevé et banc d'essai (27/11/2026, branche `j14/releve-dmx`)** ✅ : relevé recopié (`docs/hardware/chauvet-4bar-ltbt.md`), ADR 0012
  (proposée), banc d'essai en ligne de commande `tools/banc-dmx` (Open DMX, 30 Hz). Le boîtier accepte 250 kbit/s et le break ; cadence mesurée
  33,3 ms en moyenne, pire ≈ 40 ms. Sur la barre (adresse 50) : chenillard conforme, gradateur ✅, **perte du signal : la barre garde la dernière couleur**, strobo ✅. 
- **Étape 1 — module `LalabobDMX` (27/11/2026, branche `j14/module-dmx`, empilée sur `j14/releve-dmx`)** ✅ code, essai sur la barre à faire.
  `DMXFrame` (canaux 1…512, seuls les premiers canaux utiles partent, 24 au moins), `DMXPortDiscovery` (ports `cu.usbserial-…`, CH340, CP210x ;
  boîtier choisi par numéro de série, sinon le premier), `POSIXSerialOpener` / `POSIXSerialLine` (réglages du banc en ligne de commande + accès
  exclusif), `OpenDMXWriter` (break 120 µs, mark 16 µs, code de départ, attente de l'envoi), `DMXRefreshLoop` (un pas par rafraîchissement :
  ouverture, envoi, débranchement → « en erreur », nouvel essai chaque seconde, la trame en cours repart au rebranchement), `DMXOutput` (fil
  dédié `userInteractive`, 30 Hz par défaut, 1…44 ; état sous `Mutex` jamais tenu pendant un envoi ; `shutdown(finalFrame:)` envoie la trame
  finale 5 fois puis ferme), protocole `DMXTransport` + `SilentDMX`. **Rebranchement par essai chaque seconde** (pas de notifications IOKit :
  plus simple, et rien ne coûte tant que le boîtier est là). Autorisation `com.apple.security.device.serial` (`project.yml`).
  **Banc d'essai DMX** dans l'app (Fenêtre ▸ Banc d'essai DMX) : `DMXTestBench` (Engine) + `App/DMXBenchView.swift` — état du boîtier, choix du
  boîtier (mémorisé sur ce Mac, `dmxPortSerial`, repris par la console à l'étape 3), adresse (1…498, mémorisée), « 4 projecteurs en blanc », Noir,
  un curseur par canal (noms du manuel). La sortie ne tourne que fenêtre ouverte ; fermer arrête le signal sans noir (la barre garde sa couleur).
  Tests : 25 (`LalabobDMXTests`, faux port et octets du relevé) + 5 (`DMXTestBenchTests`) ; tout le package vert (751). App compilée et lancée :
  **le bac à sable laisse ouvrir le boîtier** (« Boîtier USB-DMX AU0483EN · signal envoyé »), adresse 50 et « 4 projecteurs en blanc » envoyés
  sans erreur (barre non regardée par l'agent).
  **À essayer** : ☑ Fenêtre ▸ Banc d'essai DMX : « Boîtier USB-DMX AU0483EN · signal envoyé » (27/11/2026)
  ☑ adresse 50, « 4 projecteurs en blanc » ☑ débrancher le boîtier pendant l'envoi : détecté ; le rebrancher : tout revient, y compris les
  couleurs changées entre-temps (essai de l'utilisateur, 27/11/2026) ☒ LightKey ouvert en même temps : **les deux envoient à la barre**, aucune
  erreur. Cause probable : LightKey parle à la puce FTDI directement par USB (pilote D2XX), sans passer par `/dev/cu.usbserial-…`, donc
  l'accès exclusif du port série (`TIOCEXCL`) ne le voit pas. Lalabob ne peut pas le détecter. **Règle d'usage** : en mode Projecteurs, LightKey
  ne doit pas piloter le boîtier (à écrire dans le guide et l'aide à l'étape 5). Un vrai boîtier Enttec Pro ne changerait rien à ce point.
  ☐ régularité à l'œil (pas de scintillement) avec l'interface chargée.
  **Note outillage** : `make test` utilise `swift test` ; avec les outils en ligne de commande sélectionnés (`xcode-select`), le module Testing
  manque. Lancer `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer make test` (idem pour `make build`).
- **Étape 2 — modèle DMX (27/11/2026, branche `j14/modele-dmx`, empilée sur `j14/module-dmx`)** ✅ code, aucun changement visible dans l'app.
  `LalabobModel/Lighting.swift` : `LightingMode` (LightKey / DMX) et `LightingSettings` (mode + appareil, **gardés tous les deux** : revenir
  en LightKey ne perd rien), `LightColor` (teinte 0–360° + saturation, jamais un RVB ; `rgb` = roue HSV), `FixtureProfile` (**données** :
  canaux avec rôle et projecteur, strobo lent→rapide, programmes, « sur le son », gamma ; profil intégré `chauvet4BarLTBT`), `DMXRig`
  (profil, adresse 1…498, fondu du noir 1,5 s, `onQuit` fondu au noir / laisser, couleurs favorites ≤ 16), `LightLook` (fondu d'entrée +
  `colors` / `alternate` / `fixtureProgram` / `soundActive`), `HeadLook`, `ColorsLook` (Chacun / Ensemble, strobo `nil` par défaut),
  `AlternateLook`. `LightCue.look` : une cue garde **sa note MIDI et son état** (chaque mode lit sa partie) ; `MIDIMessageSpec.unassigned`
  pour une cue créée en DMX. `Show.lighting`. **Format version 4**, écrite seulement si le spectacle sert au DMX (mode, appareil réglé ou
  un état lumineux) : `requiredFormatVersion` 4 / 3 / 2 ; un spectacle sans DMX ne change pas d'un octet (`lighting` non écrit).
  Validation de tout ce qui vient d'un fichier (adresse, profil cohérent, nombres finis et bornés, projecteurs de l'état = ceux du profil,
  états des colonnes mises de côté compris). 28 tests (`DMXModelTests`) ; deux anciens tests « version inconnue » passent de 4 à 5.
  Tout le package vert, app compilée. **Écarts avec le plan** : `Show.lighting` est une structure (mode + appareil) et non un `.dmx(DMXRig)`
  (pour ne rien perdre en changeant de mode) ; la correction des couleurs est un simple gamma du profil. ⚠︎ **Les valeurs des 12 programmes
  de la barre (10 → 249 réparties à égalité) et de « sur le son » (250) sont déduites du manuel** : à confirmer au banc d'essai DMX avant
  l'étape 4. **Une ancienne version de l'app ne lit pas la version 4** (mettre les deux Mac à jour ensemble avant d'enregistrer un spectacle DMX).
  **À essayer** : ☐ ouvrir un vrai spectacle (copie !), ⌘S, rouvrir : rien ne change, `show.json` toujours en version 2 ou 3.
- **Étape 3 — console et moteur (27/11/2026, branche `j14/console-dmx`, empilée sur `j14/modele-dmx`)** ✅ code, **aucune interface encore**
  (le mode Projecteurs se choisit à l'étape 4 ; d'ici là, seuls les tests et `ShowController.setLightingMode` le mettent en marche).
  `LightConsole` (Engine, pure) : état joué → trame à un instant t. Fondu d'entrée **depuis la lumière en cours** (fondu interrompu
  compris, sans saut), Noir en fondu (« Fondu du noir » du spectacle), général (gradateur, en direct), rotation des couleurs (le blanc
  reste blanc), strobo de l'état ou réglé en direct, projecteurs coupés / rallumés à la main en fondu (0,4 s, sans changer le pad),
  programmes de la barre et « sur le son » (sensibilité 11…255 ⚠︎ à confirmer comme les programmes), **alternance** au tempo de repli
  (le tempo du son viendra à l'étape 3b : `tempoBPM`). Canaux qui ne se mélangent pas (programme, strobo) : changés au début du fondu,
  sauf vers le noir (un programme s'éteint par le gradateur, puis pilotage direct). **La trame est recalculée par la sortie DMX à chaque
  rafraîchissement, sur son fil** (`DMXFrameSource`, `DMXClock`, `DMXTransport.setSource`) : un fondu avance même si l'interface rame.
  `DMXSession` (Engine) : une console pour l'app, rattachée à la fenêtre active comme la session MIDI ; démarre la sortie en mode
  Projecteurs (boîtier mémorisé par le banc d'essai), l'arrête sans noir en mode LightKey ; à la fermeture, **fondu au noir d'1 s au plus**
  puis trame noire répétée, ou lumière laissée (`DMXRig.onQuit`), en même temps que l'extinction du contrôleur.
  `ShowController` : en mode DMX, double-clic / Retour / Espace / contrôleur jouent l'**état lumineux** du pad (rien ne part vers LightKey) ;
  « nouvel appui » (laisse allumé / allume ou éteint) ; **Essayer** rejoue toujours ; une cue sans état lumineux joue les 4 projecteurs
  à la **couleur du pad** (`LightColor(approximating:)`) ; état des pads **connu** (celui que joue la console = allumé, LED qui pulse) ;
  `blackout()` (actif verrouillé) ; **bouton rond d'une colonne lumière (APC) = Noir**, LED rouge ; faders des colonnes lumière par **rôle**
  (`DMXFaderRole` : 1re = Général, 2e = Couleurs ; à l'écran et à la main, rien vers LightKey) ; « Relier aux projecteurs » refusé ;
  Échap ne touche pas la lumière. `setLightingMode`, `setDMXRig` (⌘Z). App : `DMXSession` créée au lancement, rattachée à chaque fenêtre active.
  Tests : 19 (`LightConsoleTests` : trames à t = 0, mi-fondu, fin), 20 (`DMXSessionTests`), 3 (`DMXFrameSourceTests`), 2 (couleur d'une teinte) ;
  tout le package vert (822), app compilée.
  **Décisions du 27/11/2026 (après le code)** : (1) **un seul Général et un seul fader Couleurs pour tout le spectacle** : bouger l'un recopie
  son niveau sur la colonne de même rôle de chaque grille (`Show.alignDMXFaders`), et passer en Projecteurs aligne toutes les grilles sur la
  grille affichée — changer de grille ne change jamais la lumière ; (2) **fader Couleurs relatif** : sa position au départ d'un état donne
  les couleurs du pad, le bouger fait tourner toute la roue (toute la course = un tour, dans les deux sens) ; (3) **le banc d'essai DMX prend
  la main** : l'ouvrir arrête la sortie du spectacle sans noir (la console continue de suivre le jeu), le fermer la rend
  (`DMXSession.suspendForBench` / `resumeAfterBench`) ; (4) **menu Spectacle** : interrupteur « Projecteurs pilotés par Lalabob » et
  « Noir », pour essayer la barre avant l'étape 4. Rôles des faders encore fixes (choix par colonne avec l'interface).
  **À essayer** (Spectacle ▸ Projecteurs pilotés par Lalabob ; les pads lumière sans état jouent la couleur du pad) : ☐ fondus fluides sur la barre ☐ Noir au bouton rond de l'APC
  ☐ fader 7 = général, fader 8 = couleurs (relatif) ☐ changer de grille : rien ne bouge ☐ ouvrir / fermer le banc d'essai DMX en jouant
  ☐ ⌘Q : la barre s'éteint en fondu ☐ aucun son ne s'arrête.
- **Étape 3b — tempo des sons (27/11/2026, branche `j14/tempo-sons`, empilée sur `j14/console-dmx`)** ✅ code, **sans interface** (affichage du
  BPM et boutons de correction à l'étape 4). Décisions du 27/11 : analyse **automatique en arrière-plan** ; sous un seuil de confiance,
  **« pas de tempo »** ; le tempo vient du **dernier son lancé** (puis du précédent qui joue encore, sinon tempo de repli) ; **« Avance de la
  lumière »** réglable par spectacle (0 par défaut, 0…0,5 s).
  `TempoDetector` (LalabobAudio, hors ligne) : flux spectral (Accelerate), autocorrélation avec préférence douce autour de 120 BPM, peigne pour
  la position des temps, 120 premières secondes ; seuil de confiance 0,2, attaque minimale (une nappe tenue n'a pas de tempo). `TempoStore`
  (Engine) : cache mémoire + disque comme les formes d'onde ; branché dans chaque fenêtre. Modèle : `BeatGrid`, `SoundTempo` (`AudioClip.tempo`,
  seule la correction à la main est enregistrée, ignorée par les anciennes versions), `DMXRig.lightLead`. `ShowController` : `detectedTempos`,
  `beatGrid(for:)`, `tempoSource` (boucles : la grille repart à chaque tour), `doubleTempo` / `halveTempo` / `setTempo` (pas de tempo, revenir
  à la détection) / `tapTempo` (4 appuis, médiane ; sur un son qui joue, le dernier appui marque un temps), ⌘Z, refusés verrouillé.
  `LightConsole.beatClock` : l'alternance bascule **sur les temps du son**, en avance de `lightLead`. Tests : 8 (détection, signaux fabriqués),
  9 (moteur), 4 (modèle), 1 (console) ; tout le package vert, app compilée.
  **Relevé sur la banque de la troupe** (`~/Music/Banque de sons Bob - Pad`, 163 sons, < 0,3 s chacun ; test `realSounds` avec
  `LALABOB_TEMPO_DIR`) : morceaux rythmés justes (Alors on danse ≈ 120, Louxor ≈ 136, jingle techno 128, Let's Get Loud 131, Makeba 116) ;
  ambiances écartées (mer, pluie, vent, feu, fontaine) ; **erreurs d'octave** possibles (Here Comes the Sun donné 64 au lieu de ~129 → ×2) ;
  quelques faux tempos sur des sons réguliers (sonnettes, insectes, cigales → « pas de tempo » à la main).
  **Limites** : chaque appui de « taper le tempo » après le 4e est une étape d'annulation ; le premier temps détecté est pris pour le début
  d'une mesure (bascule « 1 mesure » parfois décalée d'un temps).
  **À essayer** : ☐ un pad Alternance sur un morceau rythmé : bascules sur les temps ☐ régler l'avance à l'œil ☐ deux sons rythmés : le dernier
  lancé mène ☐ son arrêté : tempo de repli.
- **Étape 4 — interface (27/11/2026, branche `j14/interface-dmx`, empilée sur `j14/tempo-sons`)** ✅ code, en 5 commits (4a à 4e), **aucune vue n'a été regardée à l'œil**
  (compilée seulement : `make build`). Tests : tout le package vert sauf la cible `LalabobAudioTests`, qui ne se termine pas sous `swift test` dans cet
  environnement (non touchée ; à lancer par Xcode, voir la note outillage du J1) : 464 Engine, 178 Modèle, 57 pilotes, 28 DMX.
  - **4a Réglages** : Spectacle › Réglages du spectacle… (déverrouillé) = deux grands choix « Logiciel lumière » / « Projecteurs pilotés par Lalabob » ; en mode
    Projecteurs : adresse (1…498, rappel « MENU → 15Ch → d 050 »), boîtier de ce Mac et son état, fondu du noir, avance de la lumière, « En quittant Lalabob »,
    « Essayer : 4 projecteurs en blanc » (`DMXSession.testWhite`), Noir, Banc d'essai DMX. Pastille « Projecteurs » dans l'en-tête (mode DMX) ; bouton Relier masqué
    en DMX ; **cadenas compact** (bouton carré, icône seule). **Bug corrigé** : `setDMXRig` perdait `lightLead`.
  - **4b Pads** : repère de 4 points (couleur et intensité, gris si éteint), ⇄ alternance, ϟ strobo, arc-en-ciel + P3 / MIC ; sous-titre par défaut (« Ensemble · 2 et 3 »,
    « ⇄ 124 BPM · son en cours »…) quand le pad n'en a pas. `LightLook.summary` (modèle pur, testé). Pas de repère sur un pad plus bas que 44 pt ni sur un pad son et lumière.
  - **4c Panneau du bas** (`App/LookEditor.swift`) : bande du haut (Essayer, titre, aperçu, fondu − / +, nouvel appui, couleur du pad) ; bande du bas : type (Couleurs ·
    Alternance · Programme · Sur le son), Chacun / Ensemble, cartes de projecteurs, strobo (arrêté par défaut), alternance (A, B, bascule, fondu, tempo de repli), programme 1–12,
    micro ; **roue des couleurs** (teinte + saturation, curseurs, couleurs du spectacle). `ShowController.setLook` / `setLookStyle` / `effectiveLook` / `toggleFavoriteColor` (⌘Z,
    refusés verrouillé, état injouable refusé), `LightLook.converted(to:)` (garde ce qui se garde). Un glissé est un brouillon, une seule annulation au relâchement.
    « Nouvel appui » d'un pad lumière seul accepté (`setLightRetrigger`).
  - **4d Carte de jeu** : clic droit sur la carte d'un fader lumière = **rôle** (Général, Couleurs, Strobo, Aucun) ; `Column.faderRole` (**format 4** dès qu'un rôle est choisi,
    sinon inchangé ; une colonne qui quitte la lumière l'oublie) ; deux colonnes au même rôle règlent la même chose ; une colonne qui prend un rôle reprend son niveau (la lumière
    ne bouge pas). La carte **Général** porte la mini-barre : 4 projecteurs aux couleurs réelles de la barre (fondus compris), clic = couper / rallumer en fondu, bouton **Noir**,
    tempo « ⇄ 124 » avec un point qui bat. `DMXFaderRole` est passé dans `LalabobModel`.
  - **4e Aperçu en direct** : interrupteur « Aperçu » du panneau (mémorisé sur ce Mac, actif par défaut) ; chaque réglage, même un glissé, s'applique à la barre **sans fondu** et
    sans désigner le pad comme joué ; en quittant le pad, retour **en fondu de 0,5 s** à la lumière d'avant ; un appui ou un Noir pendant l'aperçu l'emporte ; jamais verrouillé ni
    en mode LightKey ; **régler (ou annuler par ⌘Z) le pad qui éclaire met la barre à jour**.
  - **Pas fait** : pas de planche « Réglages » à l'identique de la maquette (mise en page libre) ; pas de commandes de la barre sans colonne Général (menu Lumière et panneau de repos,
    « à maqueter ») ; la couleur des pads lumière n'est pas ambrée en DMX (contour à la teinte du pad) ; pas d'astuce DMX dans `Tips.swift` ; documentation (`GUIDE.md`, aide, `LEXIQUE.md`)
    = étape 5. Un état modifié pendant un glissé revient à la valeur enregistrée si autre chose relance la console au même moment (rare).
  - **À regarder à l'œil, puis à essayer sur la barre** : ☐ Réglages du spectacle : lisible, adresse, boîtier, « 4 projecteurs en blanc » ☐ pastille « Projecteurs » et cadenas carré dans
    l'en-tête (largeur minimale 1320 pt) ☐ pad lumière d'un spectacle DMX : points, sous-titre ☐ panneau du bas à la largeur minimale (4 types, Chacun et Ensemble, roue) : rien de coupé,
    hauteur ≤ 196 pt ☐ glisser un curseur : la barre suit sans fondu, ⌘Z revient d'un seul pas ☐ quitter le pad : retour en fondu ☐ régler le pad qui joue ☐ clic droit sur la carte d'un fader :
    rôles ; fader 7 / 8 sur l'APC suivent le rôle choisi ☐ mini-barre : couper un projecteur, Noir ☐ tempo ⇄ sur un son rythmé ☐ **ouvrir un vrai spectacle (copie !) puis ⌘S : rien ne change**.
- **Ambiances lumineuses animées (04/12/2026, branche `j14/ambiances-lumineuses`, demande de l'utilisateur)** ✅ code, **à voir sur la barre**.
  Nouveau type d'état lumineux **Ambiance** : la lumière est calculée par Lalabob à chaque trame, chaque projecteur bouge de son côté. 10 ambiances
  retenues par la troupe sur la maquette animée (https://claude.ai/artifact/6FtexLymEk12xPrBij4kNt) : feu de cheminée, néon qui grésille, orage, sous l'eau,
  sous-bois, coucher de soleil, battement de cœur, enfer / volcan, rêve / flash-back, lampe torche (écartées : bougies, télé, lever du jour, gyrophare, alerte).
  Modèle : `AmbianceKind`, `AmbianceLook` (intensité, vitesse 0,25…3, agitation, teinte ±60°) et ses formules (`LalabobModel/Ambiance.swift`, pures : fonction du
  temps, bruit calculé et non tiré au sort) ; `LightLook.Content.ambiance`, validé ; **format 5**, écrit seulement si un pad contient une ambiance (une ancienne app
  ne lit pas la version 5 : mettre les deux Mac à jour ensemble). Console : recalcul à chaque trame en pilotage direct (fondu d'entrée, Noir, fader Couleurs et
  projecteurs coupés à la main s'appliquent comme aux autres états). Interface : type « Ambiance » du panneau du bas (menu, 4 réglages, aperçu en direct), points
  du pad = ambiance figée à 2 s. Tests : 18 (`AmbianceTests`, dont 4 répétés sur les 10 ambiances), 3 (`LightConsoleTests`) ; tout le package vert hors cible audio (non lancée).
  **Pas fait** : synchro avec le son (le feu qui suit le niveau du son, un éclair sur chaque coup de tonnerre : prévu, la maquette le montre) ; sons manquants
  (rêve, sous l'eau, néon) à chercher sur La Sonothèque / Freesound CC0. **Interface compilée, pas regardée à l'œil.**
  **À essayer** : ☐ chaque ambiance sur la vraie barre, régler vitesse et agitation à l'œil (valeurs par défaut à reprendre de la maquette) ☐ fondu d'entrée et Noir
  ☐ aperçu en direct en glissant un réglage, ⌘Z d'un seul pas ☐ panneau du bas à la largeur minimale (1320 pt) ☐ ⌘S puis rouvrir : `show.json` en version 5.
- **Astuces (28/11/2026, branche `j14/astuces-recentes`)** : 3 astuces de plus dans `App/Tips.swift` — morceaux Apple Music sur les pads (déverrouillé), changer de grille depuis le contrôleur, Noir en mode Projecteurs (bouton rond de l'APC ; affichée aussi en mode LightKey, le texte précise « En mode Projecteurs »). **À regarder à l'œil** : ☐ textes lisibles dans la barre de repos à la largeur minimale.

- **Pad son et lumière en mode Projecteurs (04/12/2026, branche `j14/ambiances-lumineuses`, bug signalé)** ✅ code, compilé, **pas regardé à l'œil**. Le panneau du bas
  d'un pad son et lumière ne proposait que « À relier » (LightKey) : impossible de régler sa lumière DMX. En mode Projecteurs, le groupe Lumière montre l'état (un point par
  projecteur), **Essayer** (la lumière seule) et **Régler ›**, qui remplace le panneau par celui d'un pad lumière (types, couleurs, ambiance…) avec **‹ Son** pour revenir
  (retour au son en changeant de pad). Régler la lumière d'un pad son et lumière ne change plus son titre ni sa couleur (ceux du son). 1 test (`DMXLookEditingTests`).
  **À essayer** : ☐ pad son et lumière, Régler › puis ‹ Son ☐ ambiance sur un pad son et lumière : double-clic = son + lumière ☐ largeur minimale (1320 pt, bibliothèque ouverte).

- **Panneau du bas d'un pad son et lumière : piste C (04/12/2026, branche `j14/ambiances-lumineuses`)** ✅ code, compilé, **pas regardé à l'œil**. Maquette des 3 pistes :
  https://claude.ai/artifact/LFjxH8hybvNxiqHmVCzgbq (C retenue). Le son garde la disposition d'un pad son seul (son propre « Nouvel appui » Relancer / Arrêter) ; la lumière a une **carte ambrée de
  300 pt à droite**, sur toute la hauteur : en-tête (ampoule, « Lumière », résumé ou « Reliée ✓ / À relier », menu ⋯ : type du pad, retirer la lumière), les **4 projecteurs** en grand (mode Projecteurs ;
  une ambiance allumée bouge à l'écran) ou note et canal (LightKey), « Nouvel appui » de la lumière, **Essayer** et **Régler la lumière ›** (Projecteurs). Le menu commun « Nouvel appui » et le segmenté
  « Type du pad » quittent la bande du haut. **Boucle** active : à la couleur du pad (et non plus verte). **À essayer** : ☐ largeur minimale (1320 pt, bibliothèque ouverte) : rien de coupé ☐ mode LightKey
  ☐ verrouillé ☐ ⋯ › Son seul : feuille de confirmation.

- **Réglages d'une lumière en mode Projecteurs : piste 3 (04/12/2026, branche `j14/ambiances-lumineuses`)** ✅ code, compilé, **pas regardé à l'œil**. Maquette : https://claude.ai/artifact/LFjxH8hybvNxiqHmVCzgbq
  (pages « Réglages lumière DMX » et « Piste 3 · tous les types »). Bande du bas : à gauche **l'aperçu du pad** (`LookPreview`, 250 pt : ses projecteurs calculés d'après son état — ambiance qui bouge,
  alternance qui bascule à son tempo de repli, strobo ; un arc-en-ciel pour un programme ou « sur le son ») ; au centre le **type en segmenté** (+ Chacun / Ensemble) et ses choix (cartes de projecteurs et
  couleurs du spectacle ; couleurs A et B avec **⇄ pour les échanger** et la ligne de tempo « donné par … » / « tempo de repli » ; ambiance avec ‹ › ; grille des 12 programmes ; explication du micro) ;
  à droite **les réglages alignés** (nom, curseur, valeur). **Saturation des ambiances** (`AmbianceLook.saturation`, 0…1, 1 par défaut, absente d'un fichier = 1) : 0 = blanc, le mouvement reste.
  `ShowController.tempoLead(atUptime:)` (tempo et titre du son qui le donne). Tests : `AmbianceTests` (+2), `SoundTempoTests` (+1). **Note** : `MediaVolumeTests` (« Le 9e fader règle Apple Music… ») échoue
  dans la suite complète et passe seul, **déjà avant ces changements** (test dépendant du temps). **À essayer** : ☐ les 5 types à la largeur minimale, ≤ 196 pt ☐ saturation à 0 sur le feu ☐ ⇄ et ⌘Z ☐ ‹ › avec l'aperçu sur la barre.

### J15 — Fenêtre d'accueil 🟡 code terminé, essai réel à faire (branche `j15/fenetre-accueil`, spec : `docs/spec-fenetre-accueil.md`)
Décision du 28/11/2026 : au lancement, une fenêtre **Bienvenue** (960 × 520) remplace la fenêtre « Ouvrir » de macOS et l'ouverture d'office de la visite guidée.
À gauche **Avant de jouer** (son : où sort le son ; contrôleur ; lumière : boîtier USB-DMX ou LightKey), statuts en mots et phrases qui suivent l'état ;
à droite **Découvrir Lalabob** (visite guidée, spectacle d'entraînement) et les **3 spectacles récents** avec un aperçu 8 × 8 de leur première grille.
Maquette : https://claude.ai/artifact/PBWK8eEPvzXV6o3RDscfm7 (planche « Version retenue »).
- **Fait (28/11/2026)** : `ShowThumbnail` (LalabobModel), `WelcomeChecklist` / `HardwareStatus` / `HardwareProbe` / `RecentShowPreview` / `AudioOutputKind`
  (`LalabobEngine/Welcome.swift`), `AudioOutputDevices.current(preferredUID:)`, `ControllerSession.connectedModel` (contrôleur connu sans spectacle ouvert),
  `Surface.primaryAction` (#4D70A6) ; `App/WelcomeView.swift`, scène `Window` « Bienvenue dans Lalabob » (⇧⌘1, `defaultLaunchBehavior` selon la préférence),
  `AppLifecycle` : plus de fenêtre « Ouvrir » ni de spectacle sans titre au lancement, clic sur le Dock sans fenêtre = accueil ; la session MIDI démarre dès l'accueil ;
  la visite guidée ne s'ouvre plus d'office (`FirstLaunchTour` retiré). 22 tests (`ShowThumbnailTests`, `WelcomeTests`) + 1 contraste ; tout le package vert (sauf `LalabobAudioTests`, non lancée).
- **Vu dans l'app (28/11/2026)** : lancement → accueil seul (960 × 520), états réels de ce Mac (haut-parleurs, pas de contrôleur, rien pour la lumière), ouvrir un spectacle ferme l'accueil,
  le spectacle apparaît ensuite dans les récents avec son aperçu (« 30 sons · 2 grilles · Aujourd'hui »).
- **Relevés** : haut-parleurs = transport « bltn », source « ispk », `BuiltInSpeakerDevice` (MacBook Pro) ; LightKey = `de.monospc.Lightkey`.
  **À relever encore** : la prise casque avec une enceinte branchée (source « hdpn » attendue).
- **Limites** : lancée en arrière-plan (`open -g`), l'app n'affiche pas l'accueil (comportement de SwiftUI) ; `dismissWindow` ne ferme pas l'accueil depuis la fenêtre d'un spectacle, d'où `Welcome.close()` (AppKit) ;
  la session MIDI démarre à l'accueil : un Launchpad passe en mode Programmeur (LED éteintes) avant l'ouverture d'un spectacle.
- **Essai réel (à cocher)** : voir la check-list de la spec.

### J16 — Volumes et filtres entre les grilles 🟡 code terminé, essai à l'oreille à faire (branche `j16/volumes-filtres-grilles`)
Constat du 28/11/2026 : le moteur n'avait qu'un volume et un filtre par numéro de colonne ; en changeant de grille, un son qui jouait encore
prenait d'un coup le volume et le filtre de la nouvelle grille. Décisions (28/11/2026) :
- **Volume de colonne commun à toutes les grilles** (colonnes qui jouent du son : son, son et lumière, Music). Changer de grille ne le change pas ;
  les faders de l'APC restent accrochés. Le dosage de chaque son = volume du pad. Une colonne **lumière** garde son intensité par grille ; si la même
  colonne est son ici et lumière là, les deux réglages restent séparés. **Format inchangé** : `level` recopié sur chaque grille
  (`Show.setSharedColumnLevel`, `LalabobModel/ColumnLevels.swift`) ; un ancien spectacle s'aligne sur la grille 1 à l'ouverture ; ⌘Z ne ramène plus le volume en arrière.
- **Filtre propre à chaque colonne de chaque grille**, et **chaque son garde celui de sa grille** (piste A) : le moteur porte le filtre sur le nœud de
  chaque voix (volume du pad + filtre), réglé d'après la colonne de sa grille (`setColumnFilter(grid:column:value:)`) ; le pont Apple Music a son propre
  nœud. Les vumètres mesurent maintenant à la sortie du mélangeur de colonne (après le fader et les filtres des sons).
  Essai écarté : un mélangeur + un filtre par colonne de grille, branchés à la demande — AVAudioEngine tient alors le lecteur pour « débranché » (relevé, exception à la lecture).
- **Stop de colonne** : les sons de la colonne **de la grille affichée** seulement (déjà le cas). Échap arrête tout.
Tests : `ColumnLevelsTests` (6), contrôleur (+3 volume, filtre par grille), rendu hors ligne `eachGridHasItsOwnFilter`. Tout le paquet vert ; les suites audio
passent une par une (la cible audio complète ne se termine toujours pas sous `swift test`).
**À essayer** : ☐ un son de la grille 1 joue, passer à la grille 2 : ni son volume ni son filtre ne bougent ☐ régler le potard sur la grille 2 : seul le son de la
grille 2 change ☐ fader de l'APC après un changement de grille : il agit tout de suite ☐ ouvrir un ancien spectacle à volumes différents par grille ☐ pont Apple Music : filtre de sa grille
☐ charge CPU avec beaucoup de pads (une voix porte maintenant 2 bandes de filtre en plus, en bypass au neutre).
### J17 — Panneau de repos : carte Éclairage selon le mode 🟡 code terminé, à regarder à l'œil (branche `j17/repos-eclairage`, empilée sur `j15/fenetre-accueil`)
Constat du 29/11/2026 : la carte « Éclairage » de la barre de repos affichait toujours « Liaison avec les projecteurs prête » en vert, en mode LightKey comme en mode Projecteurs.
- **Mode Projecteurs** : titre « Projecteurs Lalabob » ; boîtier USB-DMX branché / absent / en erreur / « Banc d'essai DMX ouvert » ; ce qui éclaire (« Allumé : *titre du pad* », « Lumière allumée », « Noir ») ;
  « Fermez LightKey : les deux enverraient à la barre » si LightKey est ouvert, sinon le nombre de lumières de la grille.
- **Mode LightKey** : titre « LightKey » ; « LightKey ouvert / fermé / non installé » ; « 4 lumières reliées sur 6 » (ou « toutes reliées »). Plus de « prête » (ADR 0006).
- `LightingSummary` (Engine, pur, textes testés), `LightKeyWatcher` (prévenu par macOS à l'ouverture et à la fermeture d'une app, aucune interrogation ; posé dans l'environnement par `LalabobApp`) ; `App/IdleBar.swift` ne fait qu'afficher.
  11 tests (`LightingSummaryTests`). Compilé ; **pas regardé à l'œil**. Copie de la visite guidée, `DESIGN.md` et `LEXIQUE.md` mis à jour.
- **Ligne Apple Music (29/11/2026)** : la carte « Contrôleur et audio » a une 3ᵉ ligne : « Apple Music fermé » (orange seulement si la grille affichée est une grille Apple Music), « ouvert », « en lecture »,
  « à autoriser » (macOS refuse), « erreur » ; le volume du 9e fader s'ajoute (« · 62 % ») si l'APC est branché et le réglage actif. `AppleMusicSummary` + `RunningAppWatcher` (prévenu par macOS, aucune interrogation) ;
  **ne demande jamais l'autorisation d'elle-même** (l'accès n'est relu que par la pastille « Apple Music » de l'en-tête). 5 tests. **À essayer** : ☐ ouvrir / fermer Music : la ligne suit ☐ morceau en lecture ☐ grille Apple Music, Music fermé : orange ☐ texte coupé à la largeur minimale (infobulle).
- **À essayer** : ☐ mode LightKey, ouvrir puis fermer LightKey : la ligne change seule ☐ relier une lumière : le compte suit ☐ mode Projecteurs, boîtier débranché puis rebranché ☐ jouer un pad lumière, puis Noir
  ☐ ouvrir le banc d'essai DMX ☐ textes lisibles à la largeur minimale (1320 pt), rien de tronqué d'important.

### J18 — En-tête « Centre de contrôle » (piste B) 🟡 code terminé, à essayer (branche `j18/entete-centre-de-controle`, empilée sur `essai/accueil-volumes`)
Constat du 29/11/2026 : au-delà de 3–4 grilles l'en-tête est chargé (onglets qui défilent, quatre états au même poids). Pistes A à E et
recommandation : https://claude.ai/artifact/MkvWv1jPzrXdVgUVMbgBbT ; **piste B retenue** ; plan : `docs/plan-entete-centre-de-controle.md`.
- **Fait** : logo et nom sur la même ligne de base, séparateur ; onglets compacts (nombre de pads sur l'onglet affiché seulement), débordement
  masqué et menu **« +N »** des grilles cachées, onglet affiché toujours visible (`TabOverflow`, LalabobDesign, 5 tests) ; **capsule d'état**
  (sortie, contrôleur, lumière, Apple Music ; règles des couleurs : `HeaderStatus`, LalabobEngine, 9 tests) ; **Centre de contrôle**
  (`App/ControlCenterView.swift`) qui reprend ce qui sort de l'en-tête (sortie audio, couleurs des LED, Relier, Réglages lumière, bancs
  d'essai, 9e fader, pont Apple Music). Aide intégrée et `GUIDE.md` mis à jour. Tout le paquet vert (hors cible audio, non lancée).
- **Vu dans l'app** (spectacle d'essai à 8 grilles, 1320 pt) : 5 onglets + « +3 », capsule avec point ambre (boîtier DMX absent).
  **Pas vu** : le Centre de contrôle ouvert et le menu « +N » déroulé (fenêtre sur un autre bureau pendant l'essai).
- **Retouches du 29/11/2026 (retour d'essai)** : interrupteurs Apple Music collés à droite ; entrée et retour des sous-pages animés (glissement,
  fondu si « Réduire les animations ») ; « Tout arrêter » à 30 pt comme ses voisins ; Couleurs des LED sur toute la largeur ; **Réglages du
  spectacle → « Réglages lumière »**, page du Centre de contrôle au lieu d'une feuille (panneau élargi à 520 pt), ouverte aussi par le menu Spectacle.
  Page **réorganisée en cinq boîtes** (Qui allume les projecteurs ? · Boîtier USB-DMX · Comportement · Essai · Grilles), lignes « nom à
  gauche, commande à droite » séparées par des filets, précisions sous chaque ligne ; la page défile dans le panneau (560 pt au plus).
- **À essayer** : voir la check-list du plan. **Pas fait** : écrire le problème en clair hors de la capsule (planche « Recommandée »).
- **Plein écran (01/12/2026)** : en plein écran les boutons de fenêtre disparaissent ; la marge gauche de l'en-tête passe de 88 à 20 pt (celle du bord droit) et le contenu glisse vers la gauche (`Motion.fullScreenSlide`, 0,3 s, sans animation avec « Réduire les animations »), une fois la transition de macOS finie (pendant celle-ci macOS anime une image figée : un glissement plus tôt clignote) ; même chose au retour en fenêtre. Compilé (`make build`), **pas regardé à l'œil**. **À essayer** : ☐ entrer / sortir du plein écran (⌃⌘F, bouton vert) ☐ rouvrir un spectacle déjà en plein écran : pas de saut ☐ deux fenêtres : seule celle qui change bouge.

- **Volume de la sortie et icône du son (02/12/2026, demande de l'utilisateur)** ✅ code, compilé (`make build`), **pas regardé ni essayé**. L'icône « sortie audio » de la capsule est d'un bleu vif (`Surface.outputAccent`, #6FA8FF) ; la tuile « Sortie audio » du Centre de contrôle a un curseur horizontal (+ pourcentage) qui règle le **volume général de la sortie utilisée** (`AudioOutputDevices.outputVolume` / `setOutputVolume`, propriété CoreAudio `'vmvc'`, le même réglage que Réglages Système › Son ; ne touche ni les faders ni les sons). Masqué si la sortie n'a pas de volume réglable (certaines cartes USB, ex. MOTU M2 : volume sur l'appareil). Pas de test automatique (matériel). **À essayer** : ☐ curseur et touches volume du Mac restent d'accord (le curseur suit les touches volume en direct) ☐ changer de sortie : le curseur suit ☐ carte sans volume : pas de curseur ☐ contraste de l'icône.

### J19 — Banque de sons de Sergent Bob 🟡 rangement fait, branchement dans l'app à faire (docs : `docs/chantier-banque-de-sons.md`, `docs/banque-manques.md`, scripts : `tools/banque/`)
Chantier du 29/11 au 02/12/2026 : ranger, renommer et étiqueter les sons existants (`~/Music/Banque de sons Bob - Pad`, jamais modifiée) dans une nouvelle banque
`~/Music/Banque Sergent Bob`, avec un `catalogue.csv` pour référence.
- **Fait** : 191 sons copiés (12 écartés, dont 36 venus du dossier `New` le 02/12/2026), noms uniques sans préfixe, tags écrits (titre = pad, commentaire = sous-titre, genre = type, regroupement = thèmes),
  durées mp3 corrigées (beaucoup d'en-têtes annonçaient une durée fausse), WAV passés en AAC 256 kbit/s (384 → 51 Mo), colonnes ordonnées par intensité,
  teintes et intensités LED choisies par pad. Plan à 3 grilles : **Décor**, **Musique** (Sincère, Amour, Tension, Fête et rire, Aventure, Ailleurs),
  **Ponctuation** (Stingers, Transitions, Foule, Chanson improvisée, Rituels ou thèmes du soir). Spectacle généré : `plan_spectacle.py` + `generateur/` (Swift),
  `Sergent Bob - Cabaret de Noel.lalabob` (84 pads, 188 Mo), puis **v2** après l'ajout du dossier `New` (107 pads, 229 Mo). Pas encore ouverts dans l'app.
- **À faire (sons)** : jingles courts, nappes neutres, foule, bruitages du quotidien, ambiances de ville, sons de Noël libres de droits (voir `banque-manques.md`).
- **À faire (app)** : (1) l'import d'un son lit **titre et commentaire** des tags pour remplir titre et sous-titre du pad (`AudioImporter`), puis le gain conseillé ;
  (2) régler à l'oreille les niveaux, les raccords de boucle en AAC et les teintes sur les deux contrôleurs.
- **Piste à étudier : sons hors du paquet (mode hybride)** — constat : embarquer les sons garde un seul fichier à copier (sécurité en scène, aucun lien cassé) mais
  alourdit les spectacles (188 Mo aujourd'hui, davantage si on ajoute des musiques longues), recopie les sons à l'ouverture, réécrit un gros paquet à chaque sauvegarde et
  stocke deux fois un son partagé. Idée : le spectacle ne garde que le paramétrage des pads et référence chaque son par **nom de fichier + empreinte** ;
  Lalabob le cherche d'abord dans la **banque** (un seul dossier autorisé, un signet de bac à sable pour tout le dossier, ce qui lève l'objection du 01/11/2026 sur les
  liens par fichier) puis dans une copie embarquée ; commande « **Exporter avec ses sons** » pour fabriquer un paquet complet pour l'autre Mac ; sons manquants
  **signalés à l'ouverture**, jamais en scène. Coût : format v5, résolution des fichiers, synchro de la banque entre les deux Mac, tests, ADR. À déclencher si un
  spectacle dépasse environ 500 Mo ou si l'ouverture devient lente. Alternatives écartées : liens simples par fichier (cassés au moindre déplacement), mode double sans référence.
