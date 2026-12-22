---
name: jcard-cassette-leger
description: "Version légère de jcard-cassette, pour les petits modèles locaux (4B) et les API limitées : fabrique des jaquettes de cassettes audio (J-card) pour 4 albums (jazz surtout), PDF français et anglais avec contrôle d'impression automatique, en 2 commandes seulement. À utiliser quand on demande des jaquettes, des J-cards ou des pochettes de cassettes pour des disques."
---

# Jaquettes de cassettes (J-card) — version légère

Les programmes font tout : recherche, textes en français, couleurs, traduction anglaise, PDF, contrôle.
Toi, tu lances 2 commandes et tu donnes le compte rendu.

`preparer.sh`, `jcard.sh` et `corriger.sh` sont dans le même dossier que ce fichier SKILL.md, pas dans un sous-dossier :
les lancer avec le chemin complet de ce dossier.

## Marche à suivre

1. **Préparer** (4 albums exactement ; pour chacun : l'artiste, puis le titre tel quel, entre guillemets doubles,
   sans apostrophe ajoutée : celle de `'Round About Midnight` fait partie du titre) :

       zsh preparer.sh ma-serie "John Coltrane" "Blue Train" "Miles Davis" "'Round About Midnight" "Thelonious Monk" "Thelonious Monk Plays Duke Ellington" "Oliver Nelson" "More Blues and the Abstract Truth"

   Elle écrit le fichier `ma-serie/ma-serie.json` en entier. Elle dure environ une minute : attendre la fin.
   - Dernières lignes `PRÊT` : lancer toi-même l'étape 2 tout de suite, sans rien écrire à l'utilisateur avant.
   - `INCOMPLET` ou `ERREUR` : recopier ces lignes à l'utilisateur et s'arrêter.

2. **Fabriquer** : lancer toi-même la commande `zsh …/jcard.sh …` que l'étape 1 a affichée, sans rien y changer.
   - `TOUT EST OK` : recopier à l'utilisateur **tout** le compte rendu affiché, avec toutes les lignes `À VÉRIFIER`
     et la question de la fin.
   - `ÉCHEC` : recopier ce qui est affiché et s'arrêter.

C'est fini. Ne rien lancer d'autre.

## Couleurs

- Album **Impulse!** : noir et orange, toujours.
- **Autre label** : le programme choisit les couleurs d'après la pochette. Le noir n'est pas de rigueur :
  l'utilisateur peut demander une autre couleur de fond (voir plus bas).

## Interdit

- Écrire ou modifier le fichier JSON toi-même, avec un outil ou un script.
- Inventer un renseignement, ou dire que tout va bien quand un message dit `ÉCHEC`, `INCOMPLET` ou `À VÉRIFIER`.
- Modifier ou compiler les programmes du skill.

## Seulement si l'utilisateur le demande

- **Une autre couleur de fond**, ici du bleu pour l'album 2 (le texte devient clair ou foncé tout seul), puis l'étape 2 :

      zsh corriger.sh ma-serie/ma-serie.json --fond 2 "#1f4e79"

- **Une correction** (un texte, un nom) : donner l'ancien texte exact et le nouveau, puis relancer l'étape 2 :

      zsh corriger.sh ma-serie/ma-serie.json "ancien texte" "nouveau texte"

- **Ajouter la Source** (le CD, SACD ou fichier écouté) d'un album, ici l'album 1, en français puis en anglais :

      zsh corriger.sh ma-serie/ma-serie.json --source 1 "CD Impulse!" "Impulse! CD"

- **Une autre pochette** : `bin/pochette "BLP 1577" ma-serie/pochettes/blue-train.jpg` affiche les éditions ;
  relancer avec le numéro choisi à la fin, puis l'étape 2.
- **Deux albums du même titre** : ajouter l'année, par exemple `"John Coltrane" "Coltrane (1962)"`.
- Toute autre question : lire `REFERENCE.md`.
