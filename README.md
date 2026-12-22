# ComputerCraftMiners

Projet de Noystequee. Quarry synchronisee avec cinq tortues et un ordinateur central sous CC: Tweaked (CraftOS 1.9).

## Installation

Sur chaque ordinateur et chaque tortue, depuis le terminal Minecraft :

```sh
wget run https://raw.githubusercontent.com/Noystequee/ComputerCraftMiners/main/install.lua
```

Si votre version de wget ne propose pas run :

```sh
wget https://raw.githubusercontent.com/Noystequee/ComputerCraftMiners/main/install.lua install
install
```

L'installateur reconnait le type d'appareil et telecharge uniquement les programmes necessaires. Il verifie la taille, l'integrite et la syntaxe des scripts avant de remplacer les fichiers. Les anciens fichiers sont sauvegardes avec l'extension .bak.

L'API HTTP doit etre activee et raw.githubusercontent.com autorise dans la configuration du serveur.

## Materiel et placement

- Un ordinateur avance, modem sans fil a gauche, moniteur avance au-dessus (3 x 2 blocs conseille).
- Cinq tortues mineuses, pioche a gauche et modem a droite.
- Modems Ender conseilles pour une communication jusqu'au fond.
- Coffre de depot en X 607, Y 71, Z 140, avec une evacuation automatique de son contenu.
- Trajet aerien libre a Y 72, au-dessus du chantier et jusqu'au coffre.

Toutes les tortues doivent regarder vers l'est (+X).

| Tortue | X | Y | Z |
|---|---:|---:|---:|
| 1 | 616 | 71 | 136 |
| 2 | 616 | 71 | 142 |
| 3 | 616 | 71 | 148 |
| 4 | 616 | 71 | 154 |
| 5 | 616 | 71 | 160 |

Zone complete : 32 x 30 x 130 blocs, du niveau Y 70 a Y -59. 124 800 blocs potentiels. La profondeur compte les blocs sous la position initiale.

## Demarrage

1. Sur le PC, executer `id` pour relever son ID.
2. Sur le PC, executer `quarry 10 30 6` pour le premier essai.
3. Sur chaque tortue, executer `worker 1 12`, `worker 2 12`, etc. jusqu'a `worker 5 12`. Remplacer 12 par l'ID reel du PC. Le numero et l'ID sont memorises pour les prochains lancements; utiliser `worker` sans arguments ensuite.
4. Mettre du charbon dans le slot 1 et precharger le carburant des tortues.
5. Quand les cinq sont connectees, toucher LANCER sur le moniteur.
6. Apres le retour complet, lancer `quarry` pour la grande zone et relancer les cinq workers.

L'interface propose trois onglets : vue generale, flotte et configuration. On peut consulter les fiches des tortues en les touchant, et choisir la zone de test ou la grande zone avant le lancement. Le retour final demande une confirmation.

Raccourcis PC : 1/2/3 (onglets), S (lancer), P (pause), R (reprise), H (retour), O/N (confirmer/annuler).

## Configuration et mise a jour

Modifier `/config.lua` sur l'ordinateur pour changer le point de depart, le coffre et les dimensions. Le coffre doit etre au meme niveau Y que le depart, en dehors de la quarry. Les cinq origines doivent correspondre a la configuration et a la largeur. On peut aussi passer les dimensions au lancement : `quarry 32 30 130`.

Pour mettre a jour une installation, apres avoir termine la mission et fait rentrer les cinq tortues :

```sh
update
```

La configuration du PC et les identifiants des tortues sont preserves. Mettre a jour les six appareils ensemble avant une nouvelle mission.

## Securite et limites

- Le PC repartit la zone en cinq bandes et synchronise la fin des couches.
- Une seule tortue a la fois peut utiliser le coffre.
- Les tortues suspendent les mouvements si le signal radio est perdu.
- Les chunks du chantier doivent rester charges.
- Le coffre doit etre vide en continu. Le programme attend s'il ne peut plus deposer.
- Il n'y a pas de reprise automatique apres un redemarrage brutal. Les journaux quarry.lock et quarry-worker.lock sont conserves pour permettre une recuperation manuelle des positions. Ne pas supprimer ces journaux tant que les tortues n'ont pas ete repositionnees avec certitude.
- Un changement de largeur modifie les positions initiales des tortues.
- Les libelles du jeu sont en francais ASCII pour la compatibilite CraftOS.

Copyright et nom du projet : Noystequee.
