# Deuxième fenêtre d'un spectacle (J34)

Demande du 13/12/2026 : ouvrir une **deuxième fenêtre du spectacle déjà ouvert**, pour la poser sur un autre écran
(écran étendu, plus grand ou plus petit). Les deux fenêtres sont **synchrones** : elles réagissent aux pads, montrent
les mêmes états et se règlent l'une l'autre.

## Décisions (13/12/2026)

| Question | Décision |
| --- | --- |
| Grille affichée, sélection, cadenas | **Miroir strict** : changer de grille ou sélectionner un pad dans une fenêtre le fait dans l'autre |
| Contenu de la 2e fenêtre | **Copie complète** : en-tête, bibliothèque, grille, faders, panneau du bas. La bibliothèque s'ouvre et se ferme séparément dans chaque fenêtre |
| Relancement de l'app | **Pas de réouverture automatique** : on rouvre la 2e fenêtre à la main |

## Principe : une seule `ShowController`, deux vues

Aujourd'hui, une fenêtre de spectacle (`DocumentWindow`, `App/LalabobDocument.swift`) crée **sa** `ShowController`,
donc son moteur audio. La 2e fenêtre **n'en crée pas** : elle affiche la `ShowController` de la fenêtre du document.
Tout ce qui est dans la `ShowController` (spectacle, lecture, vumètres, grille affichée, sélection, cadenas, état des
lumières) est `@Observable` : les deux fenêtres le lisent et se mettent à jour seules. Un seul moteur audio, une seule
source de vérité : rien à synchroniser, et le son ne peut pas être joué deux fois.

Ce qui reste **propre à chaque fenêtre** (déjà dans des `@State` de `ContentView`) : bibliothèque ouverte ou non,
Centre de contrôle, feuille de conversion, saisie d'un titre en cours, taille et densité de la grille (chaque fenêtre
calcule la sienne d'après sa hauteur : c'est ce qui permet un grand et un petit écran).

## Ce qu'il faut faire

1. **Registre des spectacles ouverts** (`LalabobEngine`, testé) : `ShowWindowRegistry`, `@MainActor`, associe un
   identifiant de fenêtre de document à sa `ShowController` en **référence faible**. La fenêtre du document s'y inscrit
   à l'ouverture et s'en retire à la fermeture. Référence faible : une fenêtre miroir ne doit jamais garder un moteur
   audio en vie après la fermeture du spectacle.
2. **Scène miroir** (`App/`) : `WindowGroup("…", id: "showMirror", for: UUID.self)`. La vue cherche la `ShowController`
   dans le registre ; introuvable (spectacle fermé, relancement de l'app) → la fenêtre se ferme d'elle-même. Elle affiche
   `ContentView` avec la même `ShowController`, et les mêmes services d'environnement (`PreviewController`,
   `MusicLibraryController`…). Titre : « Nom du spectacle — 2 ».
3. **Commande** : menu Fenêtre › **Nouvelle fenêtre du spectacle** (⌥⌘N), active quand une fenêtre de spectacle a le
   focus (`focusedSceneValue`). **Une seule copie par spectacle** : rouvrir la commande ramène la fenêtre existante (comportement de `WindowGroup(for:)`).
4. **Fermeture** : fermer la fenêtre du document ferme ses miroirs (le registre prévient). Fermer un miroir ne touche à
   rien d'autre.
5. **Contrôleur MIDI et DMX** : `ControllerSession.attach` / `DMXSession.attach` sont déjà sans effet si la même
   `ShowController` est déjà rattachée. Le miroir rattache quand il devient actif (comme la fenêtre du document) mais
   **ne détache jamais** à sa fermeture : sinon fermer le miroir couperait le contrôleur de la fenêtre principale.
6. **Annulation (⌘Z)** : piège principal. `ContentView` donne à la `ShowController` l'`UndoManager` de sa fenêtre ; dans
   un miroir ce serait celui de la fenêtre miroir et non celui du document → les modifications ne marqueraient plus le
   document « modifié » et la sauvegarde automatique ne partirait pas. Le miroir **ne remplace pas** `undoManager`.
   Pour que ⌘Z marche aussi depuis le miroir, Édition › Annuler / Rétablir passent par la `ShowController` de la fenêtre
   active (`controller.undoManager?.undo()`), via un `CommandGroup(replacing: .undoRedo)`. À vérifier : la saisie de
   texte (titre en cours d'édition) doit garder son propre ⌘Z.
7. **Alertes** : celles de `ContentView` (conversion impossible, import impossible) dépendent de la `ShowController` ;
   sans précaution elles s'afficheraient dans les deux fenêtres. Elles ne s'affichent que dans la fenêtre active
   (`appearsActive`). Le bandeau « Spectacle verrouillé » reste dans les deux (il est discret et s'efface seul).
   Les alertes d'ouverture (sons manquants, lumières à relier) restent dans la fenêtre du document seulement.
8. **Ouverture** : le miroir n'appelle ni `Welcome.close()` ni `AppLifecycle.openWelcome` (réservés à `DocumentWindow`).
9. **Documentation** : aide intégrée (`App/HelpContent.swift`), `docs/GUIDE.md`, `docs/DESIGN.md`.

## Tests

- `ShowWindowRegistryTests` : inscription, retrait, référence faible (la `ShowController` libérée disparaît du
  registre), plusieurs spectacles ouverts.
- Pas de test automatique sur `App/` (scène, commandes) : essai à la main.

## Risques et points à surveiller

- **Charge** : deux grilles affichées = deux fois le dessin des vumètres et barres de progression (30 i/s). À mesurer
  avec beaucoup de sons qui jouent ; si besoin, vumètres moins fréquents dans la fenêtre inactive.
- **Glisser-déposer** entre les deux fenêtres (un son de la bibliothèque d'une fenêtre vers la grille de l'autre) :
  devrait marcher, à essayer.
- **Plein écran** sur le 2e écran : standard macOS, à essayer (marge de l'en-tête du J18).
- `Welcome` et la visite guidée ne sont pas concernés.

## Essai à faire (check-list)

- ☐ ⌥⌘N ouvre une 2e fenêtre, la poser sur l'écran étendu, la passer en plein écran
- ☐ Un appui sur l'APC / le Launchpad : les deux fenêtres montrent la lecture, les LED ne changent pas
- ☐ Double-clic sur un pad dans chaque fenêtre ; Échap depuis chaque fenêtre
- ☐ Fader et filtre bougés dans une fenêtre : l'autre suit
- ☐ Changer de grille dans une fenêtre : l'autre suit (et le contrôleur aussi)
- ☐ Cadenas depuis le miroir
- ☐ Modifier un pad depuis le miroir, ⌘Z depuis le miroir puis depuis la fenêtre principale ; le document est marqué modifié, ⌘S
- ☐ Fermer le miroir : le contrôleur répond toujours, aucun son ne s'arrête
- ☐ Fermer le spectacle : le miroir se ferme
- ☐ Deux spectacles ouverts, chacun avec son miroir : le contrôleur suit la fenêtre active
- ☐ Grande fenêtre et petite fenêtre : chacune ajuste la hauteur de ses pads
- ☐ Charge CPU avec 16 sons et les deux fenêtres visibles
