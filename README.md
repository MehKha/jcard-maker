# Jaquettes de cassettes (J-cards)

Deux skills pour agents IA qui fabriquent des jaquettes de cassettes audio à imprimer, surtout pour des albums de jazz.
Vous donnez quatre albums, vous obtenez deux PDF : un en français, un en anglais.

Chaque jaquette contient :

- **à l'extérieur** : la pochette, le titre, l'artiste et l'année ; la tranche avec le logo du label et le numéro du vinyle d'origine ; le rabat avec les morceaux des deux faces ;
- **à l'intérieur** : les morceaux avec durées et compositeurs, les musiciens, la production, les dates et le lieu d'enregistrement.

Il y a deux styles : noir et orange pour Impulse!, couleurs tirées de la pochette pour les autres labels.

## Quel skill choisir ?

| | `jcard-cassette` | `jcard-cassette-leger` |
|---|---|---|
| Pour | les grands modèles | les petits modèles locaux (essayé avec Qwen 3.5 4B) |
| Textes | l'agent les écrit d'après Wikipedia | les programmes les écrivent d'après Wikipedia |
| Pochettes | Wikipedia / Commons, iTunes, Deezer, Cover Art Archive : vous choisissez sur une planche numérotée | Cover Art Archive, choix automatique |
| Couleurs | l'agent les mesure sur la pochette | automatiques, à vérifier |
| Travail de l'agent | remplir un fichier JSON, puis lancer une commande | lancer deux commandes |

La mise en page est la même dans les deux.

## Prérequis

- un Mac sous macOS 12 ou plus (Apple Silicon ou Intel) ;
- une connexion internet pour chercher les informations et les pochettes ;
- un agent IA, quel qu'il soit, qui peut lire des fichiers et lancer des commandes sur le Mac.

Rien d'autre à installer : les programmes sont déjà compilés, et leurs sources Swift sont fournies.

## Installation

Ces skills marchent avec **n'importe quel agent** capable de lire des fichiers et de lancer des commandes sur votre Mac, quel que soit le modèle. Ils suivent le format ouvert « Agent Skills » : un dossier avec un fichier `SKILL.md`.

Ils marchent notamment avec :

- **les agents** OpenCode et pi ;
- **les modèles** Qwen 3.5 4B (en local, avec `jcard-cassette-leger`) et DeepSeek Flash.

**1. Téléchargez le dépôt** (bouton « Code », puis « Download ZIP », ou `git clone`).

**2. Rendez les programmes exécutables**, depuis le dossier du dépôt :

```
chmod +x jcard-cassette*/bin/*
```

**3. Donnez le skill à votre agent**, de l'une de ces deux façons :

- **Votre agent gère les skills** : copiez le dossier entier du skill dans son dossier de skills. L'emplacement dépend de l'agent, voyez sa documentation. Par exemple `~/.agents/skills/` pour pi et OpenCode, `~/.claude/skills/` pour Claude Code.
- **Votre agent ne gère pas les skills** : laissez le dossier où vous voulez et dites-lui de lire le fichier `SKILL.md` :

> Lis le fichier /chemin/vers/jcard-cassette/SKILL.md et suis ses instructions pour faire les jaquettes de ces 4 albums : …

## Utilisation

Demandez les jaquettes à l'agent, avec **quatre albums** :

> Fais les jaquettes de ces 4 albums, dans le dossier ma-serie : John Coltrane, Blue Train ; Miles Davis, 'Round About Midnight ; Thelonious Monk, Thelonious Monk Plays Duke Ellington ; Oliver Nelson, More Blues and the Abstract Truth

Une série terminée se trouve dans le dossier `exemple/` de chaque skill.

## Impression

- A4, recto verso, **retournement sur le bord long** ;
- taille réelle (100 %), sans ajustement à la page ;
- découpe au bord de la couleur : 98 × 102 mm (rabat 21 mm, tranche 13 mm, face 64 mm) ;
- des repères indiquent les plis.

Le programme contrôle les marges, la taille des jaquettes et l'absence de transparence dans les PDF.
**Imprimez quand même une feuille d'essai** et vérifiez qu'elle entre dans votre boîtier.

## Limites

- Mac seulement.
- Toujours quatre albums par feuille.
- Les informations viennent surtout de Wikipedia en anglais : relisez-les avant d'imprimer. Un album sans page Wikipedia peut bloquer la version légère.
- La version légère liste ce qu'elle n'a pas trouvé ou pas pu confirmer sous « À VÉRIFIER ».

## Droits

Les pochettes et les logos des labels appartiennent à leurs propriétaires. Ces skills sont prévus pour un usage personnel.
Les polices Libre Caslon Text et EB Garamond sont sous licence OFL (textes dans `ressources/polices/`).
