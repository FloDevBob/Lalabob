# Chantier : la banque de sons de Sergent Bob

Créé le 29/11/2026. Complète `docs/banque-manques.md` (ce qu'il faut trouver) : ici, **comment on range, renomme et étiquette ce qui existe déjà**.

## Principes

1. **L'original n'est jamais touché.** `~/Music/Banque de sons Bob - Pad` reste en lecture seule. On **copie** vers une nouvelle banque (nom proposé : `~/Music/Banque Sergent Bob`).
2. **Rien n'est supprimé.** Un son écarté (doublon, cache Ableton, hors sujet) est listé dans le catalogue avec le statut « écarté » ; il n'est simplement pas copié.
3. **Le catalogue (`catalogue.csv`) est la référence.** Il vit dans la nouvelle banque (pas dans le dépôt : il nomme des morceaux du commerce). Les tags des fichiers en sont une copie.
4. **Des lots courts, validés par vous**, avec écoute seulement là où le doute est réel.
5. **Les scripts sont rejouables** (même résultat si on les relance) et vivent dans `tools/banque/` (Python standard + `ffmpeg`, rien à installer).
6. **L'audio n'est jamais ré-encodé** : les tags s'écrivent avec `ffmpeg -c copy`, la durée et le son restent identiques (vérifié à la fin).

## Ce que l'inventaire a déjà révélé (29/11/2026)

- 163 fichiers audio (733 Mo) + 25 caches `.asd` d'Ableton à ignorer.
- 51 fichiers seulement ont un titre dans leurs tags (surtout les m4a du commerce et ceux de LaSonotheque).
- Durées : 32 sons de moins de 15 s, 70 entre 15 et 90 s, 61 de plus de 90 s.
- `ffmpeg` et `ffprobe` sont installés : aucun outil à ajouter.

## Structure de la nouvelle banque

```
Banque Sergent Bob/
  catalogue.csv
  Ambiances/            boucles
  Bruitages/            sons courts
  Musiques/
    1-Sincere/  2-Amour/  3-Tension/  4-Fete-et-rire/  5-Aventure/  6-Ailleurs/
  Ponctuation/          stingers, foule, transitions
  Voix/
  Rituels/              caucus, ouverture, noir, entracte
  Soirees/Noel/         le « thème du soir » du cabaret de Noël
  Chansons/             chansons avec paroles, isolées (hors grilles de jeu)
  A-trancher/           ce qui attend votre décision ou une écoute
```

Les **chansons avec paroles** (Queen, Stromae, Grease…) sont **gardées**, mais **isolées dans `Chansons/`** : elles sont copiées, renommées et étiquetées comme le reste, sans être placées dans les 3 grilles de jeu (les paroles entrent en collision avec les comédiens). Elles servent de réserve pour les chansons jouées entre les impros (grille Apple Music ou autre).

## Convention de nommage

**Pas de préfixe de type** : le dossier dit déjà ce que c'est, et le type est dans le catalogue et dans les tags (champ « genre »).

Nom = `Titre-court.ext` : sans accents ni espaces (accents et casse dans les tags uniquement), variantes `-2`, `-3`.
**Chaque nom est unique dans toute la banque**, car Lalabob copie les sons à plat dans le spectacle, sans leurs sous-dossiers.
Si un nom existe déjà, on précise : `Pluie.wav`, `Pluie-forte.wav`, `Porte-claque.mp3`, `Suspense-orgue.m4a`.

Exemples : `Ambiances/Pluie.wav` · `Bruitages/Sonnette.mp3` · `Musiques/3-Tension/Suspense.m4a` · `Musiques/6-Ailleurs/Western-1.mp3` · `Chansons/Queen-Jingle-1.mp3`.

## Colonnes du catalogue

`id` · `fichier_source` · `fichier_final` · `type` · `themes` · `titre_pad` (≤ 18 car.) · `sous_titre` (« Ton · Contexte », ≤ 24 car.) · `grille` · `colonne` · `rang` · `boucle` · `duree` · `titre_original` · `artiste` · `source` · `licence` · `statut` · `notes`

`grille`, `colonne` et `rang` placent le son dans le plan « 3 grilles » ; ils permettront plus tard de **générer le spectacle** `.lalabob` depuis le catalogue (comme le générateur du spectacle d'entraînement).

Statuts : `propose` → `valide` (ou `a_ecouter` → `valide`) → `copie` ; ou `ecarte`. Les chansons suivent le même parcours, avec `grille` / `colonne` / `rang` vides.

Tags écrits dans les fichiers : **titre** = titre du pad · **commentaire** = sous-titre · **genre** = type · **regroupement** = thèmes. Artiste et album d'origine ne sont pas modifiés.

## Ce que je peux et ne peux pas savoir

Je **ne peux pas écouter** un son. Je m'appuie sur : le nom du fichier, les tags existants (genre, commentaire, album), la durée, le dossier d'origine, et des mesures faites par `ffmpeg` (niveau, énergie, tempo, luminosité du son). Ça suffit pour la grande majorité (une « pluie », un « Suspense »). Pour l'émotion réelle d'un morceau, c'est vous qui tranchez.

**Protocole d'écoute** : les cas douteux d'un lot sont copiés dans `A-trancher/` sous des noms numérotés (`01`, `02`…). Vous les écoutez au Finder (Espace = aperçu) et vous me répondez par numéro : « 03 : Tension », « 05 : Amour, extase », « 07 : poubelle ». Je prévois au plus **10 écoutes par lot**.

## Étapes

**Étape 0 — Préparer** : créer la nouvelle banque vide et la structure ; `tools/banque/` ; valider la convention ci-dessus.

**Étape 1 — Inventaire (lecture seule)** : un script lit les 163 fichiers et écrit `inventaire.csv` : chemin, format, durée, tags existants, empreinte (pour repérer les **doublons exacts**), niveau sonore, tempo, boucle probable. Aucun fichier modifié.

**Étape 2 — Propositions par lots.** Pour chaque lot je remplis les lignes du catalogue (type, thèmes, titre, sous-titre, place dans la grille), je liste les doutes, vous validez ou corrigez, je mets à jour. Ordre :

| Lot | Contenu | Pourquoi dans cet ordre |
| --- | --- | --- |
| 0 | **Cabaret de Noël** : dossier `Noel`, feu de cheminée, sonnettes, trompettes, clochettes éventuelles | Servira la semaine prochaine |
| 1 | `Sons/` : ambiances et bruitages (≈ 33) + `Loops` + `Caucus` | Les noms sont courts, peu de doutes |
| 2 | `Condoléances` (≈ 15 : BOOM, Rewind, ambiances de batterie) | Série à part, souvent des stingers |
| 3 | Musiques : Tension, Angoisse, Suspense, Étrange | Nomenclature claire dans les noms |
| 4 | Musiques : Sincère, Douceur, Amour et sensuel | Beaucoup de variantes à départager |
| 5 | Musiques : Fête et rire, Aventure et action | |
| 6 | Musiques : Ailleurs et autrefois (Western, Moyen Âge, Versailles ×8…) | Le plus de doublons à trier |
| 7 | « Avec paroles » (≈ 35) : copiées dans `Chansons/`, renommées et étiquetées (artiste, titre d'origine conservés) | Sans place dans les grilles : rien à décider côté colonnes |

**Étape 3 — Appliquer** (par lot validé) : copier, renommer, écrire les tags (`ffmpeg -c copy`), passer les lignes en `copie`.

**Étape 4 — Contrôler** : un script vérifie que chaque fichier source est traité (copié ou écarté), que les noms sont uniques et valides, que les tags se relisent, et que **la durée de chaque copie est identique à l'original**. Rapport lisible.

**Étape 5 — Brancher Lalabob** (séparé, hors de ce chantier de rangement) : l'import lit titre et commentaire des tags pour remplir titre et sous-titre du pad (`AudioImporter`), puis, plus tard, génération du spectacle « Sergent Bob » à 3 grilles depuis le catalogue. Branche `jN/…`, tests d'abord, ADR.

**Étape 6 — Combler les manques** : recherche de sons libres (CC0, domaine public) selon `docs/banque-manques.md`, en commençant par ce qui sert au cabaret de Noël.

## Thème du soir : une ou deux colonnes (29/11/2026)

Un spectacle à thème prend **1 ou 2 colonnes** de la grille 3. Pour le cabaret de Noël : la colonne 6 « Noël, sons et musiques » et la colonne 5 « Noël, voix et répliques », qui **remplace Rituels** (Caucus, ouverture, entracte : propres à un match). La colonne `soiree` du catalogue marque ces sons (`noel`) ; leur `colonne` / `rang` valent pour ce spectacle seulement.

## Grille 3 révisée (30/11/2026)

Stingers · Transitions · Foule · **Chanson improvisée** (remplace Voix) · Rituels · Thème du soir. Les fonds de chanson (boucles guitare, latino…) sont dans `Musiques/Fonds-de-chanson/`, colonne 4.

## Règle d'ordre dans une colonne (01/12/2026)

**L'intensité monte de haut en bas.** Rang 1 : la nappe ou le fond le plus discret ; dernier rang : le plus fort. Colonnes du décor : les ambiances de la plus calme à la plus forte, puis les bruitages. Exception : « Ailleurs et autrefois » suit la chronologie (Antiquité, Moyen Âge, cour, Western, années 20, jazz), pas l'intensité. Les cases à trouver restent en fin de colonne (ou à leur rang d'intensité quand on le connaît).

## Couleurs des pads (01/12/2026, variante A)

Le catalogue a deux colonnes, `teinte` (une des 16 teintes de Lalabob) et `intensite_led` (`pastel`, `full`, `half`), qui correspondent au réglage « Intensité LED » déjà présent dans l'app.
- **Décor (grille 1)** : la couleur dit ce que le son évoque (mer lagon, pluie ciel, cheminée orange, forêt vert, nuit indigo, coups de feu rouge, épées graphite).
- **Musique (grille 2)** : une famille de teintes par colonne, qui se réchauffe avec l'intensité : Sincère = bleus, Amour = roses vers le rouge, Tension = graphite, violets puis rouge, Fête et rire = lime, ambre, orange, Aventure = verts. « Ailleurs » : une teinte par univers. Dans une colonne, un pad calme est `pastel` ou `half`, un pad intense `full`.
- Le rouge est réservé au danger, à l'angoisse et à l'extase ; l'ambre sert aussi aux colonnes lumière : à utiliser avec parcimonie sur un son.
- Sur l'APC mini mk2 (palette fixe), pastel et 50 % sont des approximations : à juger sur le matériel.

## Nouveaux fichiers : le dossier `New` (02/12/2026)

Les fichiers ajoutés dans `~/Music/Banque de sons Bob - Pad/New` (37) passent par la même chaîne : inventaire (`inventaire.py` vers `_travail/new/`), lignes `L8-xx` du catalogue
(source en chemin absolu), écoute des cas douteux (`A-trancher/lot8/`), `appliquer.py 8`. Détection de doublons par l'audio décodé : un seul (calèche). Choix : le nouveau feu
remplace Cheminée sur la grille (l'ancien reste en réserve) ; Western spaghetti est le Western de la colonne Ailleurs (Bang bang, Spaghetti, Tea for Two, Paris : la colonne n'a plus de case « jazz »
ni « Afrique ») ; Billard 1 et 2 vont ensemble (une partie) ; Train à vapeur passe en colonne Action. Le spectacle est régénéré dans un **nouveau fichier** (`… Cabaret de Noel v2.lalabob`,
107 pads, 229 Mo) pour ne pas écraser une version déjà ouverte dans l'app.

## Décisions encore ouvertes

- Nom de la nouvelle banque (`Banque Sergent Bob` ?).
- Fusion « Fête et rire » de la grille Musique (voir discussion du 29/11/2026) : à confirmer.
- Gain par pad : on pourrait stocker dans le catalogue un volume conseillé (niveau mesuré) pour égaliser les pads sans modifier les fichiers. À décider à l'étape 5.
