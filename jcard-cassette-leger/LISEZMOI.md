# jcard-cassette-leger — jaquettes de cassettes, version légère

Version de `jcard-cassette` faite pour les **petits modèles locaux** (Qwen 3.5 4B, Gemma 4 E4B…) et les **API limitées**
en requêtes. `jcard-cassette` reste la version complète, plus coûteuse, pour les modèles frontières.

**Refait le 2026-12-17** après un essai réel avec Qwen 3.5 4B dans pi : quand le modèle écrivait lui-même le fichier JSON,
il se trompait (rabats incomplets, dates retirées, anglais dans le texte français) et faisait une trentaine d'appels
d'outils. Maintenant **les programmes écrivent tout** ; le modèle lance 2 commandes et transmet le compte rendu :
1. `preparer.sh` (artiste + titre de 4 albums) : pochettes (Cover Art Archive), label et numéro du vinyle d'origine (MusicBrainz),
   couleurs automatiques, et tous les textes en français d'après Wikipedia anglais : morceaux, durées, compositeurs,
   faces, rabat, musiciens, production, dates. Écrit le fichier JSON en entier ;
2. `jcard.sh` : contrôle du texte français, traduction anglaise, les deux PDF, contrôle d'impression, compte rendu.

`corriger.sh` fait une correction demandée par l'utilisateur, change la couleur de fond d'un album, ou ajoute la Source.

Ce que les programmes ne trouvent pas est absent de la jaquette et listé dans `À VÉRIFIER` : rien n'est inventé. Faces A et B :
Wikipedia, sinon le vinyle d'origine d'après MusicBrainz, sinon un partage à peu près à la moitié de la durée, signalé.

## Différences avec jcard-cassette

- `preparer`, `verifier`, `corriger` n'existent qu'ici.
- `traduire` : les phrases « Enregistré… / Sorti… / Durée » sont traduites par des règles, plus besoin de les ajouter au
  dictionnaire ; les noms propres accentués ne sont plus pris pour du français.
- `marges` : le fond crème n'est plus pris pour du papier blanc (des feuilles étaient refusées à tort).
- `jcard.sh` n'affiche que les problèmes et le compte rendu (`JCARD_DETAIL=1` pour tout voir).
- Générateur identique : un même JSON donne les mêmes jaquettes.

## Prérequis

Un Mac sous macOS 12 ou plus. C'est tout : les programmes de `bin/` sont déjà compilés (Apple Silicon + Intel).

## Installer (copier le dossier entier `jcard-cassette-leger`)

`~/.agents/skills/jcard-cassette-leger/` (pi et OpenCode) et, pour pi dans sandvault, le dossier des skills de pi du compte
du bac à sable. Après une modification du skill, recopier le dossier.

## Essais du 2026-12-17

- Textes rédigés comparés aux textes validés de 24 albums (Birth of the Blue n'a pas de page Wikipedia), puis relus sur
  11 albums que le programme n'avait jamais vus.
- Traduction des dates : les 26 phrases validées du dictionnaire sont retrouvées à l'identique par les règles.
- 2e essai réel de Qwen 3.5 4B dans pi : réussi en 4 commandes. Corrigé ensuite : les chemins (il cherchait un dossier `SKILL/`),
  l'avis sur les couleurs et la question sur la Source.
- Couleurs automatiques (essai du 2026-12-16, 13 albums classiques) : fond juste pour 11 ; accent juste pour 7, de la bonne teinte
  mais plus clair pour 2, faux pour 4 ('Round About Midnight, Thelonious Alone, Sunday at the Village Vanguard, Birth of the Blue).
- Hors Impulse!, le noir n'est pas de rigueur : une autre couleur de fond se demande avec `corriger.sh … --fond`. Le choix
  automatique sans fond noir essayé le 2026-12-17 a été retiré (couleurs jugées moches) : le programme choisit comme avant.

## Essai du 2026-12-18 (3e essai de Qwen 3.5 4B, 4 albums nouveaux)

Réussi, mais trois défauts, corrigés le même jour : Qwen mettait les titres entre apostrophes (imitées de 'Round About Midnight)
et elles arrivaient sur la jaquette → `preparer` retire les guillemets et apostrophes qui entourent un titre entier ; il s'arrêtait
après l'étape 1 → `preparer` n'affiche plus les points à vérifier quand tout est prêt (ils sont dans le compte rendu de l'étape 2)
et lui dit de lancer l'étape 2 lui-même ; titre de Maiden Voyage vert sur fond vert → un titre illisible sur le fond prend la
couleur du texte (aucune autre couleur ne change).

## Contenu

- `SKILL.md` : la marche à suivre (lu par l'agent). `REFERENCE.md` : chaque clé du JSON, les règles de contenu, un modèle d'album, les outils.
- `preparer.sh`, `jcard.sh`, `corriger.sh`, `assembler.sh` (plusieurs séries en un PDF).
- `bin/` : les programmes. `generateur/`, `outils/` : leurs sources. `construire.sh` : maintenance seulement (recompiler).
- `ressources/` : logos, pastille Impulse!, polices (licence OFL). `exemple/` : la série 6 complète.
